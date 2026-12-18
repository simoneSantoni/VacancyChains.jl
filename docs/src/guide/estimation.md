# Estimation

The simplest estimator is [`fit_markov`](@ref), a closed-form Markov
mobility model on stratum (or position) transitions.

```julia
using VacancyChains

# (build chains as before)

result = fit_markov(chains)

result.transition_matrix    # row-stochastic Matrix{Float64}
result.std_errors           # multinomial-row SEs
result.log_likelihood
result.converged

coef(result)                # = result.transition_matrix
stderror(result)            # = result.std_errors
coeftable(result)           # long-form DataFrame, one row per (from, to)
```

For stratum-level estimation, pass a `PositionAttribute`:

```julia
result_strat = fit_markov(chains; by=attr)
```

## Openings and fills

[`fit_opportunity`](@ref) separates the rate at which vacancies open from
who fills them. It needs the number of positions in each stratum and period:

```julia
# rows: periods; columns: strata, in the order given by `strata`
headcount = [40 20
             42 21]
opp = fit_opportunity(chains, headcount; by=attr, strata=["junior", "senior"])

opp.demand_rates         # openings per position per period
opp.fill_probabilities   # who fills a vacancy in each stratum
opp.multipliers          # moves set off by one opening
```

## Covariates

[`fit_chain_length`](@ref) takes one row of covariates per chain, and
[`fit_mobility`](@ref) one row per move:

```julia
X = [ones(n_chains(chains)) [attr[origin(c)] == "senior" for c in chains]]
fit_chain_length(chains, X; names=["intercept", "senior origin"])

all_moves = [m for c in chains for m in moves(c)]
Z = reshape([m.time for m in all_moves], :, 1)
fit_mobility(chains, Z; by=attr, names=["time"])
```

`fit_chain_length` needs an explicit intercept column; `fit_mobility` has an
intercept for every origin and must not be given one. Both warn if an
estimate is infinite, which happens when a covariate perfectly predicts the
outcome.

API reference: [Estimation API](../api/estimation.md).
