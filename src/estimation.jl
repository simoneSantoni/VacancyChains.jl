"""
Estimation routines for vacancy chains.

This file contains the closed-form Markov mobility estimator and the
opportunity (vacancy demand / fill) model. The iterative regression
estimators are in `regression.jl`.
"""

"""
    MarkovResult

Result of [`fit_markov`](@ref).

# Fields
- `transition_matrix::Matrix{Float64}`: Row-stochastic estimated transition
  probabilities between strata. Rows correspond to origin strata, columns
  to destination strata, in the order given by `stratum_names`.
- `std_errors::Matrix{Float64}`: Asymptotic SEs of the transition
  probabilities (multinomial-row variance).
- `transition_counts::Matrix{Int}`: Raw counts used to form the estimate.
- `stratum_names::Vector{String}`: Stratum labels in row/column order.
- `n_chains::Int`: Number of chains entering the estimate.
- `n_moves::Int`: Number of moves entering the estimate.
- `log_likelihood::Float64`: Log-likelihood of the data under the
  estimated transition matrix.
- `converged::Bool`: Always `true` for the closed-form estimator; kept for
  parity with iterative estimators.
"""
struct MarkovResult
    transition_matrix::Matrix{Float64}
    std_errors::Matrix{Float64}
    transition_counts::Matrix{Int}
    stratum_names::Vector{String}
    n_chains::Int
    n_moves::Int
    log_likelihood::Float64
    converged::Bool
end

function Base.show(io::IO, r::MarkovResult)
    println(io, "MarkovResult")
    println(io, "  strata     : ", join(r.stratum_names, ", "))
    println(io, "  n_chains   : ", r.n_chains)
    println(io, "  n_moves    : ", r.n_moves)
    println(io, "  loglik     : ", @sprintf("%.4f", r.log_likelihood))
    println(io, "  converged  : ", r.converged)
    println(io, "  transition probabilities:")
    show(IOContext(io, :compact => true), MIME"text/plain"(), r.transition_matrix)
end

"""
    coef(r::MarkovResult) -> Matrix{Float64}

Return the estimated transition probability matrix.
"""
coef(r::MarkovResult) = r.transition_matrix

"""
    stderror(r::MarkovResult) -> Matrix{Float64}

Return asymptotic standard errors of the transition probabilities.
"""
stderror(r::MarkovResult) = r.std_errors

"""
    coeftable(r::MarkovResult) -> DataFrame

Return a long-form table with one row per (origin, destination) cell:
columns `from_stratum`, `to_stratum`, `probability`, `std_error`, `count`.
"""
function coeftable(r::MarkovResult)
    rows = NamedTuple[]
    for (i, fs) in enumerate(r.stratum_names)
        for (j, ts) in enumerate(r.stratum_names)
            push!(rows, (
                from_stratum = fs,
                to_stratum   = ts,
                probability  = r.transition_matrix[i, j],
                std_error    = r.std_errors[i, j],
                count        = r.transition_counts[i, j],
            ))
        end
    end
    return DataFrame(rows)
end

"""
    fit_markov(cs::ChainSet; by::Union{PositionAttribute, Nothing}=nothing) -> MarkovResult

Fit a first-order Markov mobility model on stratum transitions.

If `by` is supplied, positions are projected through the attribute and
transitions are counted at the stratum level. Otherwise transitions are
counted between raw position labels.

Each chain is treated as an independent realisation of the Markov process.
For each move with origin and destination strata `s` and `t`, the
transition `s → t` is incremented. The estimator is the row-normalised
maximum-likelihood estimate. Standard errors come from the standard
multinomial-row formula `√(p̂(1−p̂)/n_s)` where `n_s` is the number of
moves originating in `s`.

Entry moves (`from === nothing`) and exit moves (`to === nothing`) are
counted under the synthetic stratum `"<external>"`, so the matrix is
square and includes external entry/exit columns.
"""
function fit_markov(cs::ChainSet; by::Union{PositionAttribute, Nothing}=nothing)
    counts = Dict{Tuple{String, String}, Int}()
    n_moves_total = 0
    for c in cs
        for m in c.moves
            o = _label(m.from, by)
            d = _label(m.to, by)
            counts[(o, d)] = get(counts, (o, d), 0) + 1
            n_moves_total += 1
        end
    end

    strata = sort!(unique(vcat([k[1] for k in keys(counts)],
                               [k[2] for k in keys(counts)])))
    k = length(strata)
    idx = Dict(s => i for (i, s) in enumerate(strata))

    C = zeros(Int, k, k)
    for ((o, d), v) in counts
        C[idx[o], idx[d]] = v
    end

    P  = zeros(Float64, k, k)
    SE = zeros(Float64, k, k)
    loglik = 0.0
    for i in 1:k
        rowsum = sum(@view C[i, :])
        rowsum == 0 && continue
        for j in 1:k
            p = C[i, j] / rowsum
            P[i, j]  = p
            SE[i, j] = sqrt(max(p * (1 - p) / rowsum, 0.0))
            C[i, j] > 0 && (loglik += C[i, j] * log(p))
        end
    end

    return MarkovResult(P, SE, C, strata, n_chains(cs), n_moves_total, loglik, true)
end

"""
    OpportunityResult

Result of [`fit_opportunity`](@ref). `K` is the number of strata.

# Fields
- `strata::Vector{String}`: Stratum labels, in row/column order.
- `demand_rates::Vector{Float64}`: Openings per position per period in each
  stratum (the demand component). `NaN` for a stratum with no positions in `X`.
- `demand_std_errors::Vector{Float64}`: Poisson standard errors of the rates.
- `openings::Vector{Int}`: Number of chains starting in each stratum.
- `fill_probabilities::Matrix{Float64}`: `K × (K + 2)` matrix (the supply
  component). Entry `(s, t)` is the probability that a vacancy in `s` is
  filled from `t`; the last two columns are the probabilities that it is
  filled by an external hire and that it is never filled.
- `fill_std_errors::Matrix{Float64}`: Multinomial-row standard errors.
- `fill_counts::Matrix{Int}`: Counts behind `fill_probabilities`.
- `multipliers::Vector{Float64}`: Expected number of moves set off by one
  opening in each stratum.
- `expected_vacancies::Matrix{Float64}`: Periods × strata matrix of expected
  vacancies, including those created further down the chains.
- `n_chains::Int`, `n_moves::Int`: Size of the data.
- `log_likelihood::Float64`: Poisson (demand) plus multinomial (supply)
  log-likelihood, omitting terms that do not involve the parameters.
- `converged::Bool`: Always `true`; the estimator is closed-form.
"""
struct OpportunityResult
    strata::Vector{String}
    demand_rates::Vector{Float64}
    demand_std_errors::Vector{Float64}
    openings::Vector{Int}
    fill_probabilities::Matrix{Float64}
    fill_std_errors::Matrix{Float64}
    fill_counts::Matrix{Int}
    multipliers::Vector{Float64}
    expected_vacancies::Matrix{Float64}
    n_chains::Int
    n_moves::Int
    log_likelihood::Float64
    converged::Bool
end

function Base.show(io::IO, r::OpportunityResult)
    println(io, "OpportunityResult")
    println(io, "  n_chains   : ", r.n_chains)
    println(io, "  n_moves    : ", r.n_moves)
    println(io, "  loglik     : ", @sprintf("%.4f", r.log_likelihood))
    print(io, "  stratum: openings per position-period, moves per opening")
    for (i, s) in enumerate(r.strata)
        print(io, "\n    ", s, ": ", @sprintf("%.4f, %.4f", r.demand_rates[i], r.multipliers[i]))
    end
end

"""
    fit_opportunity(cs::ChainSet, X::AbstractMatrix;
                    by=nothing, strata=nothing) -> OpportunityResult

Fit an opportunity / labor-demand model in the spirit of Konda & Stewman
(1980), adapted to reconstructed chains.

`X[p, s]` is the number of positions in stratum `s` in period `p`, with
periods covering the window in which the chains were observed. Columns
follow `strata`, which defaults to the sorted stratum labels that appear in
`cs` (excluding `"<external>"`). `by` projects positions onto strata, as in
[`fit_markov`](@ref).

The model has two separately estimated parts:

- *Demand*: chains start in stratum `s` at rate `δ_s` per position per
  period, estimated by openings divided by `sum(X[:, s])`. An opening is the
  `origin` of a chain, whether it came from an exit or a new position.
- *Supply*: a vacancy in `s` is filled from `t` with probability `q_st`, is
  filled by an external hire, or is never filled. These are row-normalised
  counts over vacancies.

Expected vacancies in period `p` solve `v = δ .* X[p, :] + Qᵀ v`, the
multi-stratum form of the paper's chain reaction of vacancies (eq. 13).

The paper's seniority-based selection rules, promotion-conditional exits and
separate growth term are not modelled: they need personnel records that a
`ChainSet` does not hold. Openings that were never filled produce no chain in
[`build_chains`](@ref), so they are missing from the demand rates.
"""
function fit_opportunity(cs::ChainSet, X::AbstractMatrix;
                         by::Union{PositionAttribute, Nothing}=nothing,
                         strata::Union{AbstractVector{<:AbstractString}, Nothing}=nothing)
    n_chains(cs) == 0 && throw(ArgumentError("cannot fit a model to an empty ChainSet"))
    all(x -> isfinite(x) && x >= 0, X) ||
        throw(ArgumentError("X must hold finite, non-negative position counts"))
    seen = sort!(unique(_label(p, by) for p in cs.positions))
    labels = strata === nothing ? seen : String.(strata)
    allunique(labels) || throw(ArgumentError("strata must be unique"))
    issubset(seen, labels) ||
        throw(ArgumentError("strata is missing labels found in the chains: $(setdiff(seen, labels))"))
    K = length(labels)
    size(X, 2) == K ||
        throw(DimensionMismatch("X has $(size(X, 2)) columns but there are $K strata: $labels"))

    idx = Dict(s => i for (i, s) in enumerate(labels))
    openings = zeros(Int, K)
    C = zeros(Int, K, K + 2)
    for c in cs
        openings[idx[_label(first(c.moves).to, by)]] += 1
        for m in c.moves
            C[idx[_label(m.to, by)], is_entry(m) ? K + 1 : idx[_label(m.from, by)]] += 1
        end
        last_move = last(c.moves)
        is_entry(last_move) || (C[idx[_label(last_move.from, by)], K + 2] += 1)
    end

    exposure = Float64.(vec(sum(X, dims=1)))
    for i in 1:K
        openings[i] > 0 && exposure[i] == 0 &&
            throw(ArgumentError("stratum \"$(labels[i])\" has openings but no positions in X"))
    end
    rates = openings ./ exposure
    rate_se = sqrt.(openings) ./ exposure

    P = zeros(K, K + 2)
    SE = zeros(K, K + 2)
    loglik = 0.0
    for i in 1:K
        openings[i] > 0 && (loglik += openings[i] * (log(rates[i]) - 1))
        total = sum(@view C[i, :])
        total == 0 && continue
        for j in 1:(K + 2)
            p = C[i, j] / total
            P[i, j] = p
            SE[i, j] = sqrt(p * (1 - p) / total)
            C[i, j] > 0 && (loglik += C[i, j] * log(p))
        end
    end

    # Every observed chain ends, so every visited stratum leads to an
    # absorbing state and I - Q is invertible.
    A = I - P[:, 1:K]
    filled = [sum(@view P[i, 1:(K + 1)]) for i in 1:K]
    multipliers = A \ filled
    demand = X .* transpose([isnan(r) ? 0.0 : r for r in rates])
    expected = Matrix(transpose(transpose(A) \ Matrix(transpose(demand))))

    return OpportunityResult(labels, rates, rate_se, openings, P, SE, C, multipliers,
                             expected, n_chains(cs), n_moves(cs), loglik, true)
end

"""
    coeftable(r::OpportunityResult) -> DataFrame

One row per parameter: `component` (`:demand` or `:supply`), `stratum` (where
the vacancy is), `source` (who fills it: a stratum, `"<external>"`, or
`"<unfilled>"`; `missing` for demand rates), `estimate`, `std_error`, `count`.
"""
function coeftable(r::OpportunityResult)
    sources = [r.strata; "<external>"; "<unfilled>"]
    df = DataFrame(component=Symbol[], stratum=String[], source=Union{String, Missing}[],
                   estimate=Float64[], std_error=Float64[], count=Int[])
    for (i, s) in enumerate(r.strata)
        push!(df, (:demand, s, missing, r.demand_rates[i], r.demand_std_errors[i], r.openings[i]))
    end
    for (i, s) in enumerate(r.strata), (j, t) in enumerate(sources)
        push!(df, (:supply, s, t, r.fill_probabilities[i, j], r.fill_std_errors[i, j], r.fill_counts[i, j]))
    end
    return df
end

"""
    coef(r::OpportunityResult) -> Vector{Float64}

Demand rates followed by fill probabilities, in the row order of `coeftable(r)`.
"""
coef(r::OpportunityResult) = coeftable(r).estimate

"""
    stderror(r::OpportunityResult) -> Vector{Float64}

Standard errors, in the row order of `coeftable(r)`.
"""
stderror(r::OpportunityResult) = coeftable(r).std_error
