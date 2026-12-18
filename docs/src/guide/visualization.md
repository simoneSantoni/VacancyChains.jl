# Visualization

Load [Plots.jl](https://docs.juliaplots.org) next to VacancyChains to use the
`plot_*` functions. The examples use simulated data: openings in a
three-grade firm, filled from the same grade, the grade below, or outside.

```@example viz
using VacancyChains, Plots, Random

function simulate(rng, n)
    grades = ["junior", "senior", "partner"]
    all_moves, grade_of = Move{Float64}[], Dict{String, String}()
    actor = 0
    function position(g)
        label = "post $(length(grade_of) + 1)"
        grade_of[label] = grades[g]
        return label
    end
    for _ in 1:n
        g = rand(rng, 2:3)
        vacant = position(g)
        push!(all_moves, Move(actor=(actor += 1), from=vacant, time=Float64(actor)))
        while rand(rng) > 0.1                     # otherwise never filled
            actor += 1
            if rand(rng) < (g == 1 ? 0.7 : 0.2)   # external hire
                push!(all_moves, Move(actor=actor, to=vacant, time=Float64(actor)))
                break
            end
            g = max(g - (rand(rng) < 0.7), 1)
            next = position(g)
            push!(all_moves, Move(actor=actor, from=next, to=vacant, time=Float64(actor)))
            vacant = next
        end
    end
    return MoveSequence(all_moves), PositionAttribute(:grade, grade_of, "unknown")
end

seq, grade = simulate(MersenneTwister(1), 200)
chains = build_chains(seq)
nothing # hide
```

## Chains

```@example viz
plot_chain_tree(first(c for c in chains if length(c) == 4))
```

```@example viz
plot_length_distribution(chains)
```

```@example viz
plot_termination(chains)
```

## Mobility

```@example viz
plot_mobility(chains; by=grade)
```

```@example viz
plot_stratum_flows(chains, grade)
```

## Fitted models

```@example viz
markov = fit_markov(chains; by=grade)
plot_transition_matrix(markov)
```

```@example viz
plot_residuals(markov)
```

```@example viz
from_partner = [grade[origin(c)] == "partner" for c in chains]
X = [ones(n_chains(chains)) from_partner]
lengths = fit_chain_length(chains, X; names=["intercept", "starts at partner"])
plot_coefficients(lengths)
```

```@example viz
plot_fitted_lengths(lengths)
```

```@example viz
plot_residuals(lengths)
```

Extra keywords go to Plots, and `savefig` works as usual:

```julia
plot_length_distribution(chains; title="Chains, 2010-2020")
savefig("lengths.png")
```

API reference: [Visualization API](../api/visualization.md).
