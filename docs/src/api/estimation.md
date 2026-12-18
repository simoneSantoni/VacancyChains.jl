# Estimation API

VacancyChains.jl provides four estimators:

| Function | Question | Unit of `X` |
|----------|----------|-------------|
| [`fit_markov`](@ref) | Where do moves go, given where they start? | none |
| [`fit_opportunity`](@ref) | Where do vacancies open, and who fills them? | positions per period and stratum |
| [`fit_chain_length`](@ref) | Which chains run longer? | one row per chain |
| [`fit_mobility`](@ref) | How do covariates shift destinations? | one row per move |

All of them support `coef`, `stderror`, and `coeftable`.

## `fit_markov`: first-order Markov mobility

### Statistical model

Let ``S`` be the (finite) set of strata or position labels and let
``N_{st}`` be the number of moves in the data whose origin label is
``s \in S`` and destination is ``t \in S``. The first-order Markov
model assumes that, conditional on origin ``s``, the destination is
drawn from a multinomial distribution

```math
P(\text{destination} = t \mid \text{origin} = s) = p_{st},
\qquad \sum_{t \in S} p_{st} = 1.
```

Treating each chain as an independent realisation of the Markov
process, the row-conditional log-likelihood is

```math
\ell(P) = \sum_{s \in S} \sum_{t \in S} N_{st} \log p_{st}.
```

The maximum-likelihood estimator is the row-normalised count matrix,

```math
\widehat{p}_{st} = \frac{N_{st}}{\sum_{u \in S} N_{su}},
```

which is what [`fit_markov`](@ref VacancyChains.fit_markov) returns in
`MarkovResult.transition_matrix`. Asymptotic standard errors come from
the standard multinomial-row formula,

```math
\widehat{\mathrm{SE}}(\widehat{p}_{st})
= \sqrt{\frac{\widehat{p}_{st}(1 - \widehat{p}_{st})}{N_{s\bullet}}},
\qquad N_{s\bullet} = \sum_{u \in S} N_{su},
```

returned in `MarkovResult.std_errors`. Rows whose origin never appears
have all-zero rows (`p̂` is undefined there); the field
`MarkovResult.transition_counts` exposes the underlying ``N_{st}`` for
inspection.

### Theoretical context

The Markov view of mobility predates vacancy-chain modelling. The
canonical statement is [McFarland (1970)](../references.md), who showed
that intragenerational mobility tables are well-approximated by
time-stationary Markov chains under fairly broad conditions. White's
[*Chains of Opportunity*](../references.md) builds on this by
*reversing* the direction of analysis — he models the trajectory of
*vacancies* rather than persons, and shows that under regularity
conditions the vacancy process is itself Markovian and is the dual of
the person mobility process.

`fit_markov` therefore admits two interpretations of the same
estimate:

- *Person mobility view*: ``\widehat{p}_{st}`` is the probability that
  a person in stratum ``s`` who moves next moves to ``t``.
- *Vacancy mobility view*: ``\widehat{p}_{st}`` is the probability
  that a vacancy in ``t`` (yes, ``t``) is filled from ``s`` — the rows
  of the transposed matrix carry vacancy-flow probabilities.

Both interpretations are first-order: history beyond the immediate
predecessor is ignored. [Stewman (1986)](../references.md) is the
standard reference for higher-order and demographically-stratified
extensions; those motivate the estimators below.

### Treating entries and exits

Entry moves (`from === nothing`) and exit moves (`to === nothing`) are
collapsed into a synthetic stratum `"<external>"` so that the matrix
is square and includes external entry/exit columns. This convention
follows [Stewman (1986)](../references.md) and matches the
data-organisation choice made by
[Smith & Abbott (1983)](../references.md) for the college-football
coaching market, where retirements and external hires are treated as
boundary moves of the same process.

```@docs
fit_markov
```

## `MarkovResult` and accessors

`MarkovResult` implements methods of the
[`StatsAPI`](https://github.com/JuliaStats/StatsAPI.jl) functions
`coef`, `stderror`, and `coeftable`. VacancyChains re-exports them, so
they work with or without loading StatsBase alongside it. The triple gives consistent access to
the estimate regardless of which estimator produced it. `coeftable`
returns a long-form `DataFrame` (one row per origin–destination cell)
suitable for joining against position-level covariates or for direct
plotting.

```@docs
MarkovResult
coef(::MarkovResult)
stderror(::MarkovResult)
coeftable(::MarkovResult)
```

## `fit_opportunity`: demand and supply of vacancies

An adaptation of the opportunity model of
[Konda & Stewman (1980)](../references.md) to reconstructed chains. It
separates two things that a mobility table mixes together:

- *Demand.* Chains start in stratum ``s`` at rate ``\delta_s`` per position
  per period. With ``O_s`` openings and ``X_{ps}`` positions in period
  ``p``, ``\widehat{\delta}_s = O_s / \sum_p X_{ps}``.
- *Supply.* A vacancy in ``s`` is filled from ``t`` with probability
  ``q_{st}``, by an external hire, or not at all. This extends the paper's
  probability of filling a vacancy internally (its equation 10) to any
  number of source strata.

Filling a vacancy from inside opens another one, so expected vacancies in
period ``p`` solve the chain reaction of the paper's equation 13,

```math
v_p = \delta \circ X_p + Q^\top v_p
\quad\Longrightarrow\quad
v_p = (I - Q^\top)^{-1} (\delta \circ X_p).
```

A change in mobility can then be traced to changes in openings
(``\delta``, ``X``) or in how vacancies are filled (``Q``).

The paper also models selection by seniority, exits that depend on
promotion, and growth as a separate source of openings. Those need
personnel records that chains do not contain, and are not included.
Openings that were never filled leave no chain, so ``\delta`` counts only
openings that set off at least one move.

```@docs
fit_opportunity
OpportunityResult
coef(::OpportunityResult)
stderror(::OpportunityResult)
coeftable(::OpportunityResult)
```

## `fit_chain_length`: chain-length regression

Every reconstructed chain has at least one move, so the regression is for
the extra moves:

```math
\ell_c - 1 \sim \mathrm{NegBin}(\mu_c, \theta), \qquad
\log \mu_c = x_c^\top \beta, \qquad
\mathrm{Var}(\ell_c) = \mu_c + \mu_c^2 / \theta.
```

The Negative Binomial is the default because chain lengths are typically
overdispersed. If a vacancy ends with the same probability at every step,
``\ell_c - 1`` is geometric, which is the case ``\theta = 1``.
`family=:poisson` drops the overdispersion.

```@docs
fit_chain_length
ChainLengthResult
coef(::ChainLengthResult)
stderror(::ChainLengthResult)
coeftable(::ChainLengthResult)
```

## `fit_mobility`: destinations with covariates

A multinomial logit that generalises [`fit_markov`](@ref) by letting
covariates of the move (cohort, tenure, grade of entry) shift the
destination probabilities:

```math
p_{st}(x) = \frac{\exp(\alpha_{st} + x^\top \beta_t)}
                 {\sum_{u \in D_s} \exp(\alpha_{su} + x^\top \beta_u)},
```

where ``D_s`` is the set of destinations observed from ``s``. With no
covariates this is the Markov model, so the two can be compared with a
likelihood-ratio test.

```@docs
fit_mobility
MobilityResult
coef(::MobilityResult)
stderror(::MobilityResult)
coeftable(::MobilityResult)
```

## References

The estimator design and naming follow the canonical mobility-modelling
literature: McFarland (1970) and Stewman (1986) for the Markov and
demographic-Markov views, White (1970) and Chase (1991) for the
vacancy-process duality, Konda & Stewman (1980) for the
opportunity / labor-demand decomposition, Tuma (1976) for continuous-time
extensions, and Cheng & Park (2020) for network reframings of mobility
tables. Full citations are on the [References](../references.md) page.
