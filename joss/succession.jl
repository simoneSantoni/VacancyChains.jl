# This section extends the two-office ledger called offices in replication.jl.
# H. Doc. 108-222, 93rd Congress roster, notes 31-32, distinguishes Ford's
# House resignation (Dec 6), the special election (Feb 18) and admission
# of the new member (Feb 21). The House records the oath on Feb 21.
# https://www.govinfo.gov/content/pkg/GPO-CDOC-108hdoc222/pdf/GPO-CDOC-108hdoc222-3-93.pdf#page=3
# https://www.govinfo.gov/content/pkg/GPO-CRECB-1974-pt3/pdf/GPO-CRECB-1974-pt3-7-2.pdf#page=2
three_offices = let
    designation = "MI-5"
    first_fill = Date(1973, 12, 6)
    election = Date(1974, 2, 18)
    oath = Date(1974, 2, 21)
    succession = Date(1974, 8, 9)
    last_fill = Date(1974, 12, 19)

    expanded = DataFrame(actor=String.(offices.actor),
                         from=Vector{Union{Missing,String}}(offices.from),
                         to=Vector{Union{Missing,String}}(offices.to),
                         time=copy(offices.time))
    ford_row = only(findall((expanded.actor .== "Gerald Ford") .& (expanded.time .== first_fill)))
    expanded[ford_row, :from] = designation
    push!(expanded, (actor="Richard Vander Veen", from=missing, to=designation, time=oath))
    sort!(expanded, :time)
    println("\nHistorical ledger including Michigan's Fifth District")
    CSV.write(stdout, expanded)

    # Keep the observation start fixed. Each origin names a unique seed exit
    # in this ledger, so we can follow the same opening across specifications.
    cases = [("Executive", offices), ("Executive and MI-5", expanded)]
    rows = NamedTuple[]
    for (boundary, ledger) in cases, cutoff in (election, oath, succession, last_fill)
        observed = ledger[ledger.time .<= cutoff, :]
        chains = build_chains(load_moves(observed; actor_names=true, time_type=Date))
        names = unique(observed.actor)
        for chain in chains
            people = [names[move.actor] for move in chain]
            push!(rows, (boundary=boundary, through=cutoff, origin=origin(chain),
                         fills=length(chain), termination=termination(chain),
                         first_to_last_fill_days=Dates.value(last(chain).time - first(chain).time),
                         people=join(people, " -> "), mean_fills=chain_multiplier(chains)))
        end
    end
    comparison = DataFrame(rows)
    println("\nBoundary and observation window by originating office")
    CSV.write(stdout, comparison)

    agnew = comparison[comparison.origin .== "VP", :]
    executive = agnew[agnew.boundary .== "Executive", :]
    with_house = agnew[agnew.boundary .== "Executive and MI-5", :]
    @assert all(==("Gerald Ford"), executive.people)
    @assert all(==(:external_hire), executive.termination)
    @assert with_house.people == ["Gerald Ford"; fill("Gerald Ford -> Richard Vander Veen", 3)]
    @assert with_house.termination == [:abolished; fill(:external_hire, 3)]
    @assert with_house.first_to_last_fill_days == [0, 77, 77, 77]
    @assert executive.mean_fills == [1, 1, 1, 1.5]
    @assert with_house.mean_fills == [1, 2, 1.5, 2]
    nixon = comparison[comparison.origin .== "P", :]
    @assert nixon.people == repeat(["Gerald Ford", "Gerald Ford -> Nelson Rockefeller"], 2)
    @assert nixon.termination == repeat([:abolished, :external_hire], 2)

    # Each seeded chain exposes another office until an outside entrant fills it.
    # Recover the original exit from the ledger to include the first waiting time.
    moves = load_moves(expanded; actor_names=true, time_type=Date)
    waiting = NamedTuple[]
    for chain in build_chains(moves)
        opening = only(m.time for m in moves if is_exit(m) && m.from == origin(chain))
        for move in chain
            push!(waiting, (seed=origin(chain), post=move.to, opened=opening, filled=move.time,
                            wait_days=Dates.value(move.time - opening)))
            opening = move.time
        end
    end
    intervals = DataFrame(waiting)
    @assert intervals.post == ["VP", "MI-5", "P", "VP"]
    @assert intervals.wait_days == [57, 77, 0, 132]
    println("\nVacancy intervals in the three-office ledger")
    CSV.write(stdout, intervals)
    CSV.write(joinpath(@__DIR__, "office-intervals.csv"), intervals)

    # If an analyst codes winning the election as the fill, the same House
    # link becomes observable three days earlier. Refit at that exact cutoff.
    by_election = copy(expanded)
    successor = only(findall(==("Richard Vander Veen"), by_election.actor))
    by_election[successor, :time] = election
    through_election = by_election[by_election.time .<= election, :]
    early_chain = only(build_chains(load_moves(through_election; actor_names=true, time_type=Date)))
    @assert termination(early_chain) == :external_hire && length(early_chain) == 2
    elapsed = Dates.value(last(early_chain).time - first(early_chain).time)
    @assert elapsed == 74
    println("Using election day as the House fill: ", length(early_chain),
            " fills through ", election, ", termination ", termination(early_chain),
            ", first-to-last fill interval ", elapsed, " days.")
    expanded
end
