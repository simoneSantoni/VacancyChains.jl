using VacancyChains
using Test
using DataFrames
using Dates
using Distributions
using Random
using StatsBase

@testset "VacancyChains.jl" begin

    @testset "Move and MoveSequence" begin
        m1 = Move(actor=1, from="A", to="B", time=1.0)
        @test m1.actor == 1
        @test m1.from == "A"
        @test m1.to == "B"
        @test m1.time == 1.0
        @test m1.movetype == :move
        @test is_internal(m1)
        @test !is_entry(m1)
        @test !is_exit(m1)

        # Entry and exit moves
        entry = Move(actor=2, to="C", time=2.0)
        exit_m = Move(actor=3, from="D", time=3.0)
        @test is_entry(entry)
        @test is_exit(exit_m)

        # A move with neither end is rejected
        @test_throws ArgumentError Move(actor=4, time=4.0)

        # Sequence sorts by time and tracks actors/positions
        ms = MoveSequence([
            Move(actor=1, from="A", to="B", time=2.0),
            Move(actor=2, from="C", to="A", time=1.0),
            Move(actor=3, to="C",          time=3.0),
        ])
        @test length(ms) == 3
        @test [m.time for m in ms] == [1.0, 2.0, 3.0]
        @test ms.n_actors == 3
        @test ms.n_positions == 3
        @test "A" in ms.positions

        # push! preserves time order
        push!(ms, Move(actor=4, from="B", to="D", time=2.5))
        @test [m.time for m in ms] == [1.0, 2.0, 2.5, 3.0]
    end

    @testset "Data Loading" begin
        df = DataFrame(
            actor = [1, 2, 3],
            from  = ["A", "C", missing],
            to    = ["B", "A", "C"],
            time  = [2.0, 1.0, 3.0],
        )
        ms = load_moves(df)
        @test length(ms) == 3
        @test [m.time for m in ms] == [1.0, 2.0, 3.0]
        @test ms[3].from === nothing  # missing → nothing (entry)

        # Actor names → integer IDs
        df2 = DataFrame(
            actor = ["alice", "bob", "alice"],
            from  = ["A", "B", "C"],
            to    = ["B", "C", "D"],
            time  = [1.0, 2.0, 3.0],
        )
        ms2 = load_moves(df2; actor_names=true)
        @test length(ms2) == 3
        @test ms2[1].actor == ms2[3].actor   # alice mapped to same ID twice
        @test ms2[1].actor != ms2[2].actor
    end

    @testset "build_chains: simple two-link chain" begin
        # Seed: actor 1 retires from A. Then actor 2 moves B→A.
        # Then actor 3 enters and fills B (external hire).
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),  # exit (seed)
            Move(actor=2, from="B", to="A", time=2.0),  # fills A, vacates B
            Move(actor=3,            to="B", time=3.0), # external hire fills B
        ])
        cs = build_chains(ms)
        @test n_chains(cs) == 1
        c = cs[1]
        @test length(c) == 2
        @test origin(c) == "A"
        @test termination(c) == :external_hire
        @test [m.time for m in c.moves] == [2.0, 3.0]
    end

    @testset "build_chains: abolished termination" begin
        # Seed exits A. Actor 2 fills A from B. Vacancy at B is never filled.
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),
            Move(actor=2, from="B", to="A", time=2.0),
        ])
        cs = build_chains(ms)
        @test n_chains(cs) == 1
        @test termination(cs[1]) == :abolished
    end

    @testset "build_chains: orphan vacancy is silent" begin
        # Seed exits A but no later move ever fills A.
        ms = MoveSequence([
            Move(actor=1, from="A", time=1.0),
        ])
        cs = build_chains(ms)
        @test n_chains(cs) == 0
    end

    @testset "build_chains: rejects unknown rule" begin
        ms = MoveSequence([Move(actor=1, from="A", time=1.0)])
        @test_throws ArgumentError build_chains(ms; rule=:nonsense)
    end

    @testset "EDA: lengths, multiplier, terminations" begin
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),
            Move(actor=2, from="B", to="A", time=2.0),
            Move(actor=3,            to="B", time=3.0),
            Move(actor=4, from="C",         time=4.0),
            Move(actor=5, from="D", to="C", time=5.0),
        ])
        cs = build_chains(ms)
        @test n_chains(cs) == 2
        @test sort(chain_lengths(cs)) == [1, 2]
        @test chain_multiplier(cs) ≈ 1.5

        ts = termination_summary(cs)
        @test sum(ts.count) == n_chains(cs)
        # Exactly one external_hire and one abolished
        @test ts[ts.termination .== :external_hire, :count][1] == 1
        @test ts[ts.termination .== :abolished,     :count][1] == 1
    end

    @testset "EDA: mobility_table covers all moves" begin
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),
            Move(actor=2, from="B", to="A", time=2.0),
            Move(actor=3,            to="B", time=3.0),
        ])
        cs = build_chains(ms)
        df = mobility_table(cs)
        # Total cell sum = number of moves in chains
        n = sum([sum(df[!, c]) for c in names(df) if c != "origin"])
        @test n == n_moves(cs)
    end

    @testset "EDA: stratum_flows respects PositionAttribute" begin
        attr = PositionAttribute(:level,
            Dict("A" => "senior", "B" => "junior"),
            "unknown",
        )
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),
            Move(actor=2, from="B", to="A", time=2.0),
            Move(actor=3,            to="B", time=3.0),
        ])
        cs = build_chains(ms)
        flows = stratum_flows(cs, attr)
        @test "junior" in flows.from_stratum
        @test "senior" in flows.to_stratum
        @test sum(flows.count) == n_moves(cs)
    end

    @testset "EDA: residence_times" begin
        # Actor 1 enters A, then moves A→B
        ms = MoveSequence([
            Move(actor=1,            to="A", time=1.0),
            Move(actor=1, from="A", to="B",  time=4.0),
        ])
        rt = residence_times(ms)
        @test nrow(rt) == 1
        @test rt[1, :position] == "A"
        @test rt[1, :duration] == 3.0
    end

    @testset "EDA: compute_chain_statistics" begin
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),
            Move(actor=2, from="B", to="A", time=2.0),
            Move(actor=3,            to="B", time=3.0),
        ])
        cs = build_chains(ms)
        df = compute_chain_statistics(cs)
        @test nrow(df) == 1
        @test df[1, :length] == 2
        @test df[1, :duration] == 1.0
        @test df[1, :termination] == :external_hire
    end

    @testset "Estimation: fit_markov" begin
        # Two parallel chains so the Markov estimate is non-degenerate
        ms = MoveSequence([
            Move(actor=1, from="A",         time=1.0),
            Move(actor=2, from="B", to="A", time=2.0),
            Move(actor=3,            to="B", time=3.0),
            Move(actor=4, from="A",         time=4.0),
            Move(actor=5, from="B", to="A", time=5.0),
            Move(actor=6,            to="B", time=6.0),
        ])
        cs = build_chains(ms)
        result = fit_markov(cs)

        @test result.converged
        @test result.n_chains == n_chains(cs)
        @test result.n_moves  == n_moves(cs)

        # Each non-zero row of the transition matrix sums to 1
        for i in 1:size(result.transition_matrix, 1)
            row = result.transition_matrix[i, :]
            s = sum(row)
            @test s ≈ 0.0 || s ≈ 1.0
        end

        # Accessors extend the StatsBase functions, so loading both packages
        # leaves no ambiguous names
        @test VacancyChains.coef === StatsBase.coef
        @test VacancyChains.stderror === StatsBase.stderror
        @test VacancyChains.coeftable === StatsBase.coeftable
        @test coef(result) == result.transition_matrix
        @test stderror(result) == result.std_errors

        # coeftable round-trip
        ct = coeftable(result)
        @test "from_stratum" in names(ct)
        @test "probability"  in names(ct)
        @test sum(ct.count) == n_moves(cs)
    end

    # A chain of `len` moves down a ladder, ending in an external hire
    ladder(id, len) = Chain(id,
        [Move(actor=k, from=(k == len ? nothing : "p$k"), to="p$(k - 1)", time=Float64(k))
         for k in 1:len], "p0", :external_hire)

    @testset "Estimation: fit_chain_length" begin
        # Two groups: the MLE of each group mean is the sample mean
        lengths = [1, 2, 2, 3, 7, 1, 1, 1, 2, 2]
        cs = ChainSet([ladder(i, l) for (i, l) in enumerate(lengths)])
        g = [i <= 5 for i in 1:10]
        X = [ones(10) g]
        for family in (:nbinom, :poisson)
            r = fit_chain_length(cs, X; family, names=["intercept", "group"])
            @test r.converged
            @test r.fitted[1] ≈ 3.0 atol=1e-5
            @test r.fitted[10] ≈ 1.4 atol=1e-5
            @test coef(r) ≈ [log(0.4), log(2.0) - log(0.4)] atol=1e-5
            @test coeftable(r).covariate == ["intercept", "group"]
            @test all(stderror(r) .> 0)
        end
        pois = fit_chain_length(cs, X; family=:poisson)
        @test stderror(pois)[1] ≈ sqrt(1 / 2) atol=1e-5   # 1 / √(total extra moves)

        # Recovers known parameters, including the dispersion
        rng = MersenneTwister(1)
        x = randn(rng, 3000)
        sim = [1 + rand(rng, NegativeBinomial(1.5, 1.5 / (1.5 + exp(0.4 + 0.5xi)))) for xi in x]
        r = fit_chain_length(ChainSet([ladder(i, l) for (i, l) in enumerate(sim)]), [ones(3000) x])
        @test coef(r) ≈ [0.4, 0.5] atol=0.1
        @test r.dispersion ≈ 1.5 atol=0.25

        # No overdispersion: the Negative Binomial reduces to the Poisson
        even = ChainSet([ladder(i, 1 + i % 2) for i in 1:10])
        @test fit_chain_length(even, ones(10, 1)).dispersion == Inf

        # A group with only length-1 chains has no finite estimate
        sep = ChainSet([ladder(i, i <= 5 ? 1 : 1 + i % 3) for i in 1:10])
        r = @test_logs (:warn, r"infinite") fit_chain_length(sep, X)
        @test !r.converged
        @test all(isnan, stderror(r))

        @test_throws ArgumentError fit_chain_length(cs, X; family=:gamma)
        @test_throws DimensionMismatch fit_chain_length(cs, ones(3, 1))
        @test_throws ArgumentError fit_chain_length(cs, [ones(10) 2 .* ones(10)])
        @test_throws ArgumentError fit_chain_length(ChainSet([ladder(1, 1)]), ones(1, 1))
    end

    @testset "Estimation: fit_mobility" begin
        rng = MersenneTwister(2)
        α = Dict("A" => [0.0, 0.5, -0.5], "B" => [0.0, -0.3, 0.2])
        β = [0.0, 0.8, -0.6]
        dests = ["A", "B", "C"]
        x = randn(rng, 4000)
        cs = ChainSet(map(1:4000) do i
            s = rand(rng, ["A", "B"])
            w = exp.(α[s] .+ β .* x[i])
            t = dests[rand(rng, Categorical(w ./ sum(w)))]
            Chain(i, [Move(actor=i, from=s, to=t, time=1.0)], t, :abolished)
        end)
        r = fit_mobility(cs, reshape(x, :, 1); reference="A", names=["tenure"])
        @test r.converged
        @test coef(r) ≈ [0.8, -0.6] atol=0.15
        @test coeftable(r).destination == ["B", "C"]
        @test all(sum(r.probabilities, dims=2) .≈ 1)

        # Without covariates it is the Markov model
        null = fit_mobility(cs, zeros(4000, 0))
        markov = fit_markov(cs)
        @test null.log_likelihood ≈ markov.log_likelihood
        row = findfirst(==("A"), [only(moves(c)).from for c in cs])
        @test null.probabilities[row, :] ≈ markov.transition_matrix[1, :]
        @test r.log_likelihood > null.log_likelihood

        # Fits do not depend on the choice of reference
        @test fit_mobility(cs, reshape(x, :, 1); reference="C").log_likelihood ≈ r.log_likelihood

        @test_throws ArgumentError fit_mobility(cs, ones(4000, 1))   # constant column
        @test_throws ArgumentError fit_mobility(cs, zeros(4000, 0); reference="Z")
        @test_throws ArgumentError fit_mobility(cs, zeros(4000, 0); model=:probit)
        @test_throws DimensionMismatch fit_mobility(cs, ones(3, 1))
    end

    @testset "Estimation: fit_opportunity" begin
        # Chain 1: A filled from B, B filled externally.
        # Chain 2: A filled from B, B never filled.
        cs = build_chains(MoveSequence([
            Move(actor=1, from="A1",          time=1.0),
            Move(actor=2, from="B1", to="A1", time=2.0),
            Move(actor=3,            to="B1", time=3.0),
            Move(actor=4, from="A2",          time=4.0),
            Move(actor=5, from="B2", to="A2", time=5.0),
        ]))
        grade = PositionAttribute(:grade,
            Dict("A1" => "A", "A2" => "A", "B1" => "B", "B2" => "B"), "unknown")
        X = [4 10; 6 10]
        r = fit_opportunity(cs, X; by=grade)
        @test r.strata == ["A", "B"]
        @test r.openings == [2, 0]
        @test r.demand_rates ≈ [2 / 10, 0.0]
        @test r.demand_std_errors[1] ≈ sqrt(2) / 10
        @test r.fill_probabilities ≈ [0 1 0 0; 0 0 0.5 0.5]
        @test r.multipliers ≈ [1.5, 0.5]
        @test r.expected_vacancies ≈ [0.8 0.8; 1.2 1.2]
        # Expected vacancies and moves add up to the observed ones
        @test vec(sum(r.expected_vacancies, dims=1)) ≈ vec(sum(r.fill_counts, dims=2))
        @test sum(r.multipliers .* r.openings) ≈ n_moves(cs)
        @test length(coef(r)) == length(stderror(r)) == nrow(coeftable(r)) == 10

        # Strata can be reordered and can include ones without moves
        r2 = fit_opportunity(cs, [1 10 4; 1 10 6]; by=grade, strata=["C", "B", "A"])
        @test r2.demand_rates ≈ [0.0, 0.0, 0.2]

        @test_throws DimensionMismatch fit_opportunity(cs, ones(2, 3); by=grade)
        @test_throws ArgumentError fit_opportunity(cs, [0 1; 0 1]; by=grade)
        @test_throws ArgumentError fit_opportunity(cs, X; by=grade, strata=["A", "C"])
    end

    @testset "Visualization" begin
        cs = ChainSet([ladder(i, l) for (i, l) in enumerate([1, 2, 2, 3, 7, 1, 1, 1, 2, 2])])
        attr = PositionAttribute(:level, Dict("p0" => "senior"), "junior")
        markov = fit_markov(cs; by=attr)
        len = fit_chain_length(cs, ones(10, 1))
        opp = fit_opportunity(cs, [10 10]; by=attr)

        # Without Plots, the error says what to load
        @test_throws ErrorException plot_length_distribution(cs)
        @test occursin("using Plots", try plot_chain_tree(cs[1]); "" catch e; e.msg end)

        ENV["GKSwstype"] = "100"
        @eval using Plots
        abolished = Chain(1, [Move(actor=1, from="B", to="A", time=1.0)], "A", :abolished)
        mob = fit_mobility(ChainSet([
            Chain(i, [Move(actor=i, from="S", to=(i % 3 == 0 ? "A" : "B"), time=1.0)], "A", :abolished)
            for i in 1:12]), reshape(Float64.(1:12), :, 1))
        calls = [
            () -> plot_chain_tree(cs[5]),
            () -> plot_chain_tree(abolished),
            () -> plot_length_distribution(cs),
            () -> plot_mobility(cs),
            () -> plot_mobility(cs; by=attr),
            () -> plot_mobility(cs; by=attr, layout=:matrix),
            () -> plot_stratum_flows(cs, attr),
            () -> plot_termination(cs),
            () -> plot_coefficients(markov),
            () -> plot_coefficients(len),
            () -> plot_coefficients(opp),
            () -> plot_coefficients(mob),
            () -> plot_transition_matrix(markov),
            () -> plot_fitted_lengths(len),
            () -> plot_residuals(len),
            () -> plot_residuals(markov),
        ]
        for call in calls
            p = Base.invokelatest(call)
            @test p isa Plots.Plot
            file = tempname() * ".png"
            Base.invokelatest(Plots.savefig, p, file)   # renders, not just builds
            @test filesize(file) > 0
        end

        # Caller keywords override the defaults
        p = Base.invokelatest(plot_length_distribution, cs; title="Custom")
        @test p[1][:title] == "Custom"

        @test_throws ArgumentError plot_mobility(cs; layout=:chord)
        @test_throws ArgumentError plot_coefficients(nothing)
        @test_throws ArgumentError plot_fitted_lengths(markov)
        @test_throws ArgumentError plot_residuals(nothing)
        @test_throws ArgumentError plot_length_distribution(ChainSet(Chain{Float64}[]))
    end
end
