# From the repository root, run julia --project=joss joss/baseball.jl
module BaseballCase

using CSV, DataFrames, VacancyChains

function endpoints(stints, min_games)
    eligible = sort(stints[stints.G .>= min_games, :], [:yearID, :franchID, :inseason])
    return combine(groupby(eligible, [:yearID, :franchID, :lgID]),
                   :playerID => first => :opening, :playerID => last => :closing)
end

function boundary(closing, opening)
    @assert Set(closing.franchID) == Set(opening.franchID)
    @assert allunique(closing.closing) && allunique(opening.opening)
    previous = Dict(zip(closing.closing, closing.franchID))
    following = Dict(zip(opening.opening, opening.franchID))
    ledger = DataFrame(actor=String[], from=Union{String, Missing}[],
                       to=Union{String, Missing}[], phase=Int[])
    for actor in sort!(collect(union(keys(previous), keys(following))))
        old = get(previous, actor, missing)
        new = get(following, actor, missing)
        isequal(old, new) && continue
        # Ranks describe vacancy propagation within this roster comparison.
        # They carry no information about calendar dates of contract changes.
        phase = ismissing(new) ? 1 : ismissing(old) ? 3 : 2
        push!(ledger, (actor, old, new, phase))
    end
    transfers = ledger[ledger.phase .== 2, :]
    # Check before assigning equal rank to transfers. Shared posts would
    # require explicit handling of longer paths or closed exchanges.
    @assert isdisjoint(Set(transfers.from), Set(transfers.to))
    seq = load_moves(ledger; time_col=:phase, time_type=Int, actor_names=true)
    chains = build_chains(seq)
    @assert all(c -> termination(c) == :external_hire, chains)
    @assert n_moves(chains) == length(seq) - count(is_exit, seq)
    @assert n_chains(chains) == count(is_exit, seq) == count(is_entry, seq)
    league = PositionAttribute(:league, Dict(zip(opening.franchID, opening.lgID)), "unknown")
    return chains, ledger, stratum_flows(chains, league)
end

function analyze(stints, min_games)
    roster = endpoints(stints, min_games)
    @assert nrow(roster) == 840 && all(==(30), combine(groupby(roster, :yearID), nrow).nrow)
    paths = DataFrame(closing_year=Int[], origin=String[], fills=Int[])
    transfers = DataFrame(closing_year=Int[], actor=String[], from=String[], to=String[])
    flow_tables = DataFrame[]
    audit = DataFrame()
    for year in 1998:2024
        closing = roster[roster.yearID .== year, :]
        opening = roster[roster.yearID .== year + 1, :]
        chains, ledger, flows = boundary(closing, opening)
        push!(flow_tables, flows)
        for chain in chains
            push!(paths, (year, origin(chain), length(chain)))
        end
        for row in eachrow(ledger[ledger.phase .== 2, :])
            push!(transfers, (year, row.actor, row.from, row.to))
        end
        if year == 2023
            audit = ledger[[coalesce(row.from, "") in ("CHC", "MIL") ||
                            coalesce(row.to, "") in ("CHC", "MIL") for row in eachrow(ledger)], :]
            sort!(audit, :phase)
        end
    end
    comparisons = count(<(maximum(roster.yearID)), roster.yearID)
    off_seasons = length(unique(roster.yearID)) - 1
    flows = combine(groupby(vcat(flow_tables...), [:from_stratum, :to_stratum]), :count => sum => :count)
    sort!(flows, [:from_stratum, :to_stratum])
    @assert sum(flows.count) == sum(paths.fills)
    return (; paths, transfers, flows, audit, comparisons, off_seasons)
end

function main()
    stints = CSV.read(joinpath(@__DIR__, "data", "baseball_stints.csv"), DataFrame; stringtype=String)
    @assert nrow(stints) == 1028
    for group in groupby(stints, [:yearID, :franchID])
        @assert sort(group.inseason) == 1:nrow(group)
    end

    baseline = analyze(stints, 0)
    longer = analyze(stints, 10)
    println("\nLahman franchise manager posts, 1998-2025")
    println("stints,franchise_seasons,off_seasons,post_comparisons")
    println(join((nrow(stints), nrow(unique(stints, [:yearID, :franchID])),
                  baseline.off_seasons, baseline.comparisons), ","))
    println("minimum_stint_games,unchanged,changed,paths,one_fill,two_fills,mean_fills")
    for (threshold, result) in [(0, baseline), (10, longer)]
        fills = result.paths.fills
        @assert maximum(fills) == 2
        println(join((threshold, result.comparisons - sum(fills), sum(fills), length(fills),
                      count(==(1), fills), count(==(2), fills), sum(fills) / length(fills)), ","))
    end
    annual(result, label) = combine(groupby(result.paths, :closing_year), :fills => sum => label)
    turnover = innerjoin(annual(baseline, :all_stints), annual(longer, :ten_games); on=:closing_year)
    sort!(turnover, :closing_year)
    @assert turnover.closing_year == collect(1998:2024)
    gap = turnover.all_stints - turnover.ten_games
    @assert turnover.closing_year[findall(==(maximum(gap)), gap)] == [2008]
    println("\nChanges of incumbent by off-season")
    CSV.write(stdout, turnover)
    CSV.write(joinpath(@__DIR__, "baseball-turnover.csv"), turnover)
    println("\nBaseline actor flows by incoming season league")
    CSV.write(stdout, baseline.flows)
    println("\nChicago and Milwaukee, 2023 closing to 2024 opening")
    CSV.write(stdout, baseline.audit)
    println("\nBaseline transfers absent with the ten-game threshold")
    CSV.write(stdout, antijoin(baseline.transfers, longer.transfers; on=names(baseline.transfers)))
    println("\nTransfers added with the ten-game threshold")
    CSV.write(stdout, antijoin(longer.transfers, baseline.transfers; on=names(baseline.transfers)))
    @assert (sum(baseline.paths.fills), nrow(baseline.paths)) == (217, 197)
    @assert (sum(longer.paths.fills), nrow(longer.paths)) == (150, 130)
    @assert baseline.audit.actor == ["rossda01", "counscr01", "murphpa99"]
end

end # module

BaseballCase.main()
