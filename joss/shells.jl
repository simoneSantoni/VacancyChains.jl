# From the repository root, run julia --project=joss joss/shells.jl.
# Sources, rank coding, and reuse terms are in data/shell-sources.md.
using CSV
using DataFrames
using VacancyChains
using SHA

function field_shells()
    # Chase describes the acquisition order in his June 1986 observation.
    # The integers encode order of acquisition. The offered shell starts empty.
    field = MoveSequence([
        Move(actor=1, from="original-1", to="offered",    time=1),
        Move(actor=2, from="original-2", to="original-1", time=2),
        Move(actor=3, from="original-3", to="original-2", time=3),
    ])
    chains = build_chains(field)
    chain = only(chains)
    @assert origin(chain) == "offered" && [m.actor for m in chain] == [1, 2, 3]
    @assert chain[end].from == "original-3" && termination(chain) == :abolished
    println("\nChase field observation, acquisition order")
    for m in chain
        println(m.actor, ",", m.from, ",", m.to)
    end
    println("Observed fills = ", length(chain), ", unmatched shell = ", chain[end].from)
end

function experimental_shells()
    path = joinpath(@__DIR__, "data", "shell-linearity.csv")
    @assert bytes2hex(open(sha256, path)) ==
        "26056732ec79048d12e0a5a5f0a9b01afa41dfb0252acd262bd5cffb84d9aa74"
    data = CSV.read(path, DataFrame)
    rename!(data, "sh.rank" => :rank)

    # A group contained five marked animals and six ranked physical shells.
    # Retain both measurements of a trial only when each identifies one vacancy.
    paired = DataFrame(chain=String[], crab=String[], early=Int[], late=Int[])
    vacancies = DataFrame(chain=String[], early=Int[], late=Int[])
    incomplete = Tuple{String,String}[]
    for trial in groupby(data, :chain)
        name = String(only(unique(trial.chain)))
        vacant = Dict{String,Int}()
        for obs in groupby(trial, :time)
            time = String(only(unique(obs.time)))
            @assert nrow(obs) == length(unique(obs.crab)) == 5
            if length(unique(obs.rank)) != 5 || !all(in(1:6), obs.rank)
                push!(incomplete, (name, time))
                continue
            end
            vacant[time] = only(setdiff(1:6, obs.rank))
        end
        length(vacant) == 2 || continue
        push!(vacancies, (name, vacant["1h"], vacant["24h"]))
        for animal in groupby(trial, :crab)
            early = only(animal.rank[animal.time .== "1h"])
            late = only(animal.rank[animal.time .== "24h"])
            push!(paired, (name, only(unique(animal.crab)), early, late))
        end
    end
    @assert nrow(data) == 435 && length(unique(data.chain)) == 47
    @assert incomplete == [("C46", "1h")]
    @assert nrow(vacancies) == 39 && nrow(paired) == 195
    same = count(vacancies.early .== vacancies.late)
    smaller = count(vacancies.early .< vacancies.late)
    larger = count(vacancies.early .> vacancies.late)
    @assert (same, smaller, larger) == (24, 10, 5)
    println("\nPaired shell observations, 1 h to 24 h")
    println("Trials = ", nrow(vacancies), ", crabs = ", nrow(paired))
    println("Vacant shell of same rank = ", same, ", smaller = ", smaller, ", larger = ", larger)
    smallest_at_one = vacancies.late[vacancies.early .== 6]
    @assert length(smallest_at_one) == 12 && count(==(5), smallest_at_one) == 3
    println("Vacant rank 6 at 1 h and rank 5 at 24 h = ",
            count(==(5), smallest_at_one), "/", length(smallest_at_one))
    println("Trial C19, individual occupied ranks")
    CSV.write(stdout, paired[paired.chain .== "C19", :])
    @assert only(vacancies.early[vacancies.chain .== "C19"]) ==
            only(vacancies.late[vacancies.chain .== "C19"]) == 2

    # Tally the destinations of observed net rank changes. Every move carries
    # the time of re-observation. Within-checkpoint order is unknown. Physical
    # shell IDs include the trial to keep distinct sets of six shells separate.
    net = Move{Int}[]
    ranks = PositionAttribute(:shell_rank, "unknown")
    paired_counts = zeros(Int, 6, 6)
    for r in eachrow(paired)
        paired_counts[r.early, r.late] += 1
        r.early == r.late && continue
        from = string(r.chain, "/", r.early)
        to = string(r.chain, "/", r.late)
        ranks[from] = string(r.early)
        ranks[to] = string(r.late)
        push!(net, Move(actor=parse(Int, r.crab[3:end]), from=from, to=to,
                        time=24, movetype=:checkpoint_change))
    end
    # Use only the pooled fit. Linked histories of these net changes would
    # depend on arbitrary row order. Reversing all ties tests that distinction.
    model = fit_markov(build_chains(MoveSequence(net)); by=ranks)
    reversed = fit_markov(build_chains(MoveSequence(reverse(net))); by=ranks)
    @assert model.stratum_names == string.(1:6)
    changed_counts = copy(paired_counts)
    for rank in 1:6
        changed_counts[rank, rank] = 0
    end
    @assert model.transition_counts == changed_counts == reversed.transition_counts
    @assert sum(changed_counts) == 67 && coef(model)[6, 5] == 6/10
    @assert sum(paired_counts[6, :]) == 27 && paired_counts[6, 6] == 17
    println("Crabs with a different occupied rank = ", model.n_moves)
    println("Paired counts for all crabs (rows = rank at 1 h, columns = rank at 24 h)")
    for row in eachrow(paired_counts)
        println(join(row, ","))
    end
    println("Rank 6 to rank 5 among observed changes = ", coef(model)[6, 5])
end

field_shells()
experimental_shells()
