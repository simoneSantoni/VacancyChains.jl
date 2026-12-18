# From the repository root, run julia --project=joss joss/replication.jl
using CSV
using DataFrames
using Dates
using VacancyChains

# Constructed personnel ledger. Each code identifies one post. An empty
# endpoint denotes a known boundary crossing. Time is measured in days.
ledger = CSV.read(IOBuffer("""actor,from,to,time
1,S1,,1
2,M2,,2
3,M1,S1,3
4,J2,M2,4
5,J1,M1,5
6,,J1,6
7,J3,J2,7
8,S2,,8
9,,M3,9
"""), DataFrame)

grade = PositionAttribute(:grade, Dict(
    "S1" => "senior", "S2" => "senior",
    "M1" => "middle", "M2" => "middle", "M3" => "middle",
    "J1" => "junior", "J2" => "junior", "J3" => "junior",
), "unknown")

println("Julia ", VERSION, ", VacancyChains ", pkgversion(VacancyChains),
        ", CSV ", pkgversion(CSV), ", DataFrames ", pkgversion(DataFrames))
println("\nPersonnel ledger")
CSV.write(stdout, ledger)

seq = load_moves(ledger)
chains = build_chains(seq; rule=:strict)
summary_table = compute_chain_statistics(chains)
days = [[Int(m.time) for m in chain] for chain in chains]
summary_table.fill_days = [join(d, " ") for d in days]
println("\nReconstructed chains")
CSV.write(stdout, summary_table)
println("Mean moves per reconstructed chain = ", chain_multiplier(chains))
println("\nTermination frequencies")
CSV.write(stdout, termination_summary(chains))

# Check membership against the original ledger, including the unseeded
# single hire on day 9 and the absence of a chain for the day 8 exit.
@assert days == [[3, 5, 6], [4, 7], [9]]
@assert summary_table.origin == ["S1", "M2", "M3"]
@assert summary_table.termination == [:external_hire, :abolished, :external_hire]
@assert chain_lengths(chains) == [3, 2, 1]
@assert n_moves(chains) == 6 && chain_multiplier(chains) == 2.0

# Table 1 also permits a hand audit per observed exit. Each exiting post
# occurs just once in this ledger, so the origin identifies its seeded chain.
exits = [m.from for m in seq if is_exit(m)]
fills_per_exit = [sum(length(c) for c in chains if origin(c) == post; init=0)
                  for post in exits]
@assert fills_per_exit == [3, 2, 0]
println("Observed exit posts = ", join(exits, ", "))
println("Fills following each exit = ", join(fills_per_exit, ", "))
println("Mean fills per observed exit = ", sum(fills_per_exit) / length(exits))

result = fit_markov(chains; by=grade)
println("\nActor moves by origin grade and destination grade")
CSV.write(stdout, coeftable(result))
println("Log-likelihood = ", result.log_likelihood)
@assert result.stratum_names == ["<external>", "junior", "middle", "senior"]
@assert result.transition_counts == [0 1 1 0; 0 1 2 0; 0 0 0 1; 0 0 0 0]
@assert isapprox(coef(result)[2, 3], 2/3)
@assert isapprox(stderror(result)[2, 3], sqrt(2/27))
@assert isapprox(result.log_likelihood, 2 * log(1/2) + log(1/3) + 2 * log(2/3))

# Audit the native move predicates and the two tabular representations of flows.
@assert (seq.n_actors, seq.n_positions) == (9, 8)
@assert (count(is_exit, seq), count(is_internal, seq), count(is_entry, seq)) == (3, 4, 2)
wide = mobility_table(chains; by=grade)
flows = sort(stratum_flows(chains, grade), [:from_stratum, :to_stratum])
observed_cells = filter(row -> row.count > 0, coeftable(result))
@assert select(observed_cells, :from_stratum, :to_stratum, :count) == flows
for row in eachrow(flows)
    @assert only(wide[wide.origin .== row.from_stratum, row.to_stratum]) == row.count
end
println("\nWide mobility table and observed grade flows")
CSV.write(stdout, wide)
CSV.write(stdout, flows)

# A deliberate loss of identifying information: collapse post labels before
# reconstruction. Compare chain membership, then check the pooled cell counts.
coarse = copy(ledger)
for col in [:from, :to]
    coarse[!, col] = [ismissing(post) ? missing : grade[post] for post in ledger[!, col]]
end
coarse_chains = build_chains(load_moves(coarse))
coarse_days = [[Int(m.time) for m in c] for c in coarse_chains]
println("\nReconstructing from grade-only records")
for (c, fill_days) in zip(coarse_chains, coarse_days)
    println(origin(c), ": ", join(fill_days, " "), ", ", termination(c))
end
@assert coarse_days == [[3, 5, 7], [4, 6], [9]]
@assert chain_lengths(coarse_chains) == chain_lengths(chains)
coarse_fit = fit_markov(coarse_chains)
@assert coarse_fit.stratum_names == result.stratum_names
@assert coarse_fit.transition_counts == result.transition_counts

# Reconstruct from only those events visible on day 5.
early = build_chains(load_moves(ledger[ledger.time .<= 5, :]))
println("\nReconstructed chains through day 5")
CSV.write(stdout, compute_chain_statistics(early))
println("Mean moves per reconstructed chain = ", chain_multiplier(early))
@assert chain_lengths(early) == [2, 1]
@assert all(c -> termination(c) == :abolished, early)
@assert chain_multiplier(early) == 1.5

# U.S. succession, 1973-74. System membership is restricted to the
# presidency (P) and vice presidency (VP). On August 9, Nixon's
# resignation precedes Ford's succession; this within-day order is
# encoded by the order of the input rows. Sources (dates transcribed by hand):
# https://www.fordlibrarymuseum.gov/digital-research-room/topic-guides/establishment-and-first-uses-25th-amendment
# https://www.senate.gov/about/officers-staff/vice-president/vice-presidents.htm
offices = CSV.read(IOBuffer("""actor,from,to,time
Spiro Agnew,VP,,1973-10-10
Gerald Ford,,VP,1973-12-06
Richard Nixon,P,,1974-08-09
Gerald Ford,VP,P,1974-08-09
Nelson Rockefeller,,VP,1974-12-19
"""), DataFrame; types=Dict(:time => Date))
println("\nU.S. presidential succession ledger")
CSV.write(stdout, offices)
office_seq = load_moves(offices; actor_names=true, time_type=Date)
office_chains = build_chains(office_seq)
office_stats = compute_chain_statistics(office_chains)
println("\nOffice chains")
CSV.write(stdout, office_stats)
println("Mean moves per reconstructed chain = ", chain_multiplier(office_chains))
@assert office_stats.origin == ["VP", "P"]
@assert chain_lengths(office_chains) == [1, 2]
@assert all(==(:external_hire), office_stats.termination)
@assert office_stats.duration == [Day(0), Day(132)]
@assert chain_multiplier(office_chains) == 1.5

spells = residence_times(office_seq)
# load_moves assigns numeric actor IDs in order of first appearance.
spells.name = unique(offices.actor)[spells.actor]
println("\nCompleted spells in the two offices")
CSV.write(stdout, spells)
@assert only(spells.name) == "Gerald Ford" && only(spells.position) == "VP"
@assert only(spells.duration) == Day(246)

# End observation immediately after Ford succeeds Nixon. Rockefeller's
# subsequent entry will be invisible to the reconstruction.
august_ledger = offices[offices.time .<= Date(1974, 8, 9), :]
august_chains = build_chains(load_moves(august_ledger; actor_names=true, time_type=Date))
august_stats = compute_chain_statistics(august_chains)
println("\nOffice chains through August 9, 1974")
CSV.write(stdout, august_stats)
@assert august_stats.origin == ["VP", "P"]
@assert chain_lengths(august_chains) == [1, 1]
@assert august_stats.termination == [:external_hire, :abolished]

include("succession.jl")
seq3 = load_moves(three_offices; actor_names=true, time_type=Date)
agnew = only(c for c in build_chains(seq3) if origin(c) == "VP")
opened = only(m.time for m in seq3 if is_exit(m) && m.from == "VP")
waits = diff([opened; [m.time for m in moves(agnew)]])
@assert waits == Day.([57, 77])
println("Elapsed days from Agnew's exit to last fill: ", Dates.value(sum(waits)))

include("baseball.jl")
include("shells.jl")
