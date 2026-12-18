"""
Covariate models fitted by maximum likelihood: chain-length regression and
the multinomial mobility model.
"""

# Maximise a concave log-likelihood by Newton / Fisher scoring with
# step-halving. `f(b)` returns (loglik, gradient, information).
# The information matrix is compared with its value at the start on a common
# scale: a singular start means the parameters are not identified, and a
# collapse along the way means the maximum is at infinity (separation).
function _maximize(f, b0::Vector{Float64}; maxiter::Int=200, tol::Float64=1e-10)
    b = copy(b0)
    ll, g, H = f(b)
    isempty(b) && return (b=b, ll=ll, vcov=zeros(0, 0), converged=true, separated=false)
    d = sqrt.(diag(H))
    scaled_min(H) = all(d .> 0) ? eigmin(Symmetric(H ./ (d * d'))) : 0.0
    start_min = scaled_min(H)
    start_min > 1e-10 || throw(ArgumentError(
        "the covariates do not identify the model: look for constant or collinear columns in X"))
    converged = false
    for _ in 1:maxiter
        step = Symmetric(H) \ g
        if dot(g, step) < tol   # close enough that one full step lands on the maximum
            b += step
            ll, g, H = f(b)
            converged = true
            break
        end
        t = 1.0
        ll_new, g_new, H_new = f(b + step)
        while !(ll_new >= ll) && t > 1e-8
            t /= 2
            ll_new, g_new, H_new = f(b + t * step)
        end
        ll_new >= ll || break
        b += t * step
        ll, g, H = ll_new, g_new, H_new
        scaled_min(H) < 1e-8 * start_min && break
    end
    separated = scaled_min(H) < 1e-6 * start_min
    V = separated ? fill(NaN, length(b), length(b)) : inv(Symmetric(H))
    return (b=b, ll=ll, vcov=Matrix(V), converged=converged && !separated, separated=separated)
end

function _warn_fit(name, fit)
    if fit.separated
        @warn "$name: some estimates are infinite because a covariate perfectly separates the outcomes; standard errors are NaN"
    elseif !fit.converged
        @warn "$name did not converge"
    end
end

function _covariate_names(names, p)
    names === nothing && return ["x$i" for i in 1:p]
    length(names) == p ||
        throw(DimensionMismatch("got $(length(names)) names for $p columns of X"))
    return String.(string.(names))
end

function _design(X::AbstractMatrix, n::Int, unit::String)
    size(X, 1) == n ||
        throw(DimensionMismatch("X has $(size(X, 1)) rows but the ChainSet has $n $unit"))
    M = Matrix{Float64}(X)
    all(isfinite, M) || throw(ArgumentError("X must hold finite numbers"))
    return M
end

function _wald_table(est, se)
    z = est ./ se
    p = [isfinite(v) ? 2 * ccdf(Normal(), abs(v)) : NaN for v in z]
    return z, p
end

# Chain length ---------------------------------------------------------------

"""
    ChainLengthResult

Result of [`fit_chain_length`](@ref).

# Fields
- `coefficients::Vector{Float64}`: Regression coefficients (log scale).
- `std_errors::Vector{Float64}`: Standard errors.
- `covariate_names::Vector{String}`: Names of the columns of `X`.
- `family::Symbol`: `:nbinom` or `:poisson`.
- `dispersion::Float64`: Negative Binomial size `θ`; the variance of the
  extra moves is `μ + μ²/θ`. `Inf` means no overdispersion (Poisson).
- `observed::Vector{Int}`: Observed chain lengths.
- `fitted::Vector{Float64}`: Expected chain lengths.
- `log_likelihood::Float64`: Maximised log-likelihood.
- `converged::Bool`: Whether the estimates are finite and converged.
"""
struct ChainLengthResult
    coefficients::Vector{Float64}
    std_errors::Vector{Float64}
    covariate_names::Vector{String}
    family::Symbol
    dispersion::Float64
    observed::Vector{Int}
    fitted::Vector{Float64}
    log_likelihood::Float64
    converged::Bool
end

function Base.show(io::IO, r::ChainLengthResult)
    println(io, "ChainLengthResult")
    println(io, "  family     : ", r.family)
    println(io, "  n_chains   : ", length(r.observed))
    println(io, "  dispersion : ", @sprintf("%.4f", r.dispersion))
    println(io, "  loglik     : ", @sprintf("%.4f", r.log_likelihood))
    print(io, "  converged  : ", r.converged)
    for (n, b, s) in zip(r.covariate_names, r.coefficients, r.std_errors)
        print(io, "\n    ", n, ": ", @sprintf("%.4f (%.4f)", b, s))
    end
end

# Distribution of the extra moves (length - 1) with mean μ.
_extra_moves(μ, θ) = isinf(θ) ? Poisson(μ) : NegativeBinomial(θ, θ / (θ + μ))

function _length_objective(X, y, θ)
    return function (b)
        μ = exp.(clamp.(X * b, -30.0, 30.0))
        shrink = isinf(θ) ? ones(length(μ)) : θ ./ (θ .+ μ)
        ll = sum(logpdf(_extra_moves(m, θ), k) for (m, k) in zip(μ, y))
        g = X' * ((y .- μ) .* shrink)
        H = X' * ((μ .* shrink) .* X)
        return ll, g, H
    end
end

"""
    fit_chain_length(cs::ChainSet, X::AbstractMatrix; family::Symbol=:nbinom,
                     names=nothing) -> ChainLengthResult

Regress chain length on chain-level covariates. `X` has one row per chain, in
the order of `cs`, and is used as given: include a column of ones for an
intercept. `names` optionally labels its columns.

Every chain has at least one move, so the model is for the *extra* moves:
`length - 1` follows a Negative Binomial (`family=:nbinom`) or Poisson
(`family=:poisson`) distribution with mean `exp(X * β)`, and the expected
length is `1 + exp(X * β)`. A chain that stops with the same probability at
every step is the special case `θ = 1`.

Coefficients and the dispersion `θ` are estimated by maximum likelihood. If
the data are not overdispersed, `θ` is `Inf` and the fit is the Poisson one.
"""
function fit_chain_length(cs::ChainSet, X::AbstractMatrix; family::Symbol=:nbinom,
                          names=nothing)
    family in (:nbinom, :poisson) ||
        throw(ArgumentError("family must be :nbinom or :poisson, got :$family"))
    n = n_chains(cs)
    n == 0 && throw(ArgumentError("cannot fit a model to an empty ChainSet"))
    M = _design(X, n, "chains")
    nms = _covariate_names(names, size(M, 2))
    lengths = chain_lengths(cs)
    y = lengths .- 1
    all(iszero, y) && throw(ArgumentError("every chain has length 1, so there is no variation to model"))

    start = M \ log.(y .+ 0.5)
    θ = Inf
    fit = _maximize(_length_objective(M, y, θ), start)
    if family === :nbinom && !fit.separated
        # Profile likelihood in log(θ): coarse grid, then golden-section search.
        b = fit.b
        profile(lt) = _maximize(_length_objective(M, y, exp(lt)), b).ll
        grid = -6.0:1.0:12.0
        best = grid[argmax(profile.(grid))]
        lo, hi = best - 1, best + 1
        ratio = (sqrt(5) - 1) / 2
        while hi - lo > 1e-6
            x1, x2 = hi - ratio * (hi - lo), lo + ratio * (hi - lo)
            profile(x1) < profile(x2) ? (lo = x1) : (hi = x2)
        end
        nb = _maximize(_length_objective(M, y, exp((lo + hi) / 2)), b)
        if nb.ll > fit.ll + 1e-6
            θ, fit = exp((lo + hi) / 2), nb
        end
    end
    _warn_fit("fit_chain_length", fit)
    return ChainLengthResult(fit.b, sqrt.(diag(fit.vcov)), nms, family, θ, lengths,
                             1 .+ exp.(M * fit.b), fit.ll, fit.converged)
end

"""
    coef(r::ChainLengthResult) -> Vector{Float64}

Regression coefficients, one per column of `X`.
"""
coef(r::ChainLengthResult) = r.coefficients

"""
    stderror(r::ChainLengthResult) -> Vector{Float64}

Standard errors of the regression coefficients.
"""
stderror(r::ChainLengthResult) = r.std_errors

"""
    coeftable(r::ChainLengthResult) -> DataFrame

Columns `covariate`, `estimate`, `std_error`, `z`, `p_value`.
"""
function coeftable(r::ChainLengthResult)
    z, p = _wald_table(r.coefficients, r.std_errors)
    return DataFrame(covariate=r.covariate_names, estimate=r.coefficients,
                     std_error=r.std_errors, z=z, p_value=p)
end

# Mobility -------------------------------------------------------------------

"""
    MobilityResult

Result of [`fit_mobility`](@ref).

# Fields
- `coefficients::Matrix{Float64}`: Covariate effects, one row per column of
  `X` and one column per destination. The reference column is zero.
- `std_errors::Matrix{Float64}`: Standard errors (zero for the reference).
- `intercepts::Matrix{Float64}`: Origins × destinations. `-Inf` marks a
  destination never observed from that origin; each row has one zero, its
  baseline.
- `covariate_names`, `origins`, `destinations::Vector{String}`: Labels.
- `reference::String`: Reference destination.
- `probabilities::Matrix{Float64}`: Moves × destinations fitted probabilities.
- `n_moves::Int`: Number of moves.
- `log_likelihood::Float64`: Maximised log-likelihood.
- `converged::Bool`: Whether the estimates are finite and converged.
"""
struct MobilityResult
    coefficients::Matrix{Float64}
    std_errors::Matrix{Float64}
    intercepts::Matrix{Float64}
    covariate_names::Vector{String}
    origins::Vector{String}
    destinations::Vector{String}
    reference::String
    probabilities::Matrix{Float64}
    n_moves::Int
    log_likelihood::Float64
    converged::Bool
end

function Base.show(io::IO, r::MobilityResult)
    println(io, "MobilityResult")
    println(io, "  reference  : ", r.reference)
    println(io, "  n_moves    : ", r.n_moves)
    println(io, "  loglik     : ", @sprintf("%.4f", r.log_likelihood))
    print(io, "  converged  : ", r.converged)
    for row in eachrow(coeftable(r))
        print(io, "\n    ", row.destination, ", ", row.covariate, ": ",
              @sprintf("%.4f (%.4f)", row.estimate, row.std_error))
    end
end

"""
    fit_mobility(cs::ChainSet, X::AbstractMatrix; model::Symbol=:multinomial,
                 by=nothing, reference=nothing, names=nothing) -> MobilityResult

Multinomial logit for the destination of each move, given its origin and
covariates. `X` has one row per move, in the order of
`[m for c in cs for m in moves(c)]`. Leave out the intercept: every origin
has its own. `by` projects positions onto strata, as in [`fit_markov`](@ref).

For a move from `s` with covariates `x`,

    P(t | s, x) ∝ exp(α_st + x'β_t)

over the destinations observed from `s`. The effects `β_t` are shared by all
origins and are relative to `reference`, by default the most frequent
destination. Without covariates the model reproduces `fit_markov`, so twice
the difference in log-likelihood is a likelihood-ratio statistic for `X`.

Only moves from origins with at least two observed destinations carry
information about `β`. An error is thrown if the effects are not identified.
"""
function fit_mobility(cs::ChainSet, X::AbstractMatrix; model::Symbol=:multinomial,
                      by::Union{PositionAttribute, Nothing}=nothing,
                      reference::Union{AbstractString, Nothing}=nothing,
                      names=nothing)
    model === :multinomial ||
        throw(ArgumentError("only model=:multinomial is implemented, got :$model"))
    n = n_moves(cs)
    n == 0 && throw(ArgumentError("cannot fit a model to an empty ChainSet"))
    M = _design(X, n, "moves")
    p = size(M, 2)
    nms = _covariate_names(names, p)

    from = [_label(m.from, by) for c in cs for m in c.moves]
    to   = [_label(m.to, by) for c in cs for m in c.moves]
    origins, dests = sort!(unique(from)), sort!(unique(to))
    S, K = length(origins), length(dests)
    oi = Dict(s => i for (i, s) in enumerate(origins))
    di = Dict(t => i for (i, t) in enumerate(dests))
    o, d = [oi[s] for s in from], [di[t] for t in to]
    N = zeros(Int, S, K)
    for i in 1:n
        N[o[i], d[i]] += 1
    end
    ref = if reference === nothing
        argmax(vec(sum(N, dims=1)))
    else
        haskey(di, reference) ||
            throw(ArgumentError("reference \"$reference\" is not an observed destination: $dests"))
        di[String(reference)]
    end

    # Parameter positions: intercepts first, then p effects per destination.
    ai = zeros(Int, S, K)
    q = 0
    for s in 1:S
        base = N[s, ref] > 0 ? ref : argmax(N[s, :])
        for t in 1:K
            N[s, t] > 0 && t != base && (ai[s, t] = (q += 1))
        end
    end
    n_alpha = q
    bi = zeros(Int, K)
    for t in 1:K
        t == ref || (bi[t] = q; q += p)
    end
    choices = [findall(>(0), N[s, :]) for s in 1:S]

    # Non-zero entries of the design vector for destination t of move i.
    function entries(i, t)
        e = Tuple{Int, Float64}[]
        ai[o[i], t] > 0 && push!(e, (ai[o[i], t], 1.0))
        t != ref && append!(e, ((bi[t] + k, M[i, k]) for k in 1:p))
        return e
    end
    design = [[entries(i, t) for t in choices[o[i]]] for i in 1:n]

    function probs(i, b)
        η = [sum((b[k] * v for (k, v) in e); init=0.0) for e in design[i]]
        w = exp.(η .- maximum(η))
        return w ./ sum(w)
    end
    function objective(b)
        ll, g, H = 0.0, zeros(q), zeros(q, q)
        for i in 1:n
            length(design[i]) == 1 && continue
            π = probs(i, b)
            mean_i = zeros(q)
            for (j, t) in enumerate(choices[o[i]])
                e = design[i][j]
                t == d[i] && (ll += log(π[j]))
                for (k, v) in e
                    mean_i[k] += π[j] * v
                    t == d[i] && (g[k] += v)
                    for (l, u) in e
                        H[k, l] += π[j] * v * u
                    end
                end
            end
            g .-= mean_i
            H .-= mean_i * mean_i'
        end
        return ll, g, H
    end

    fit = _maximize(objective, zeros(q))
    _warn_fit("fit_mobility", fit)
    se = sqrt.(diag(fit.vcov))

    B, SE = zeros(p, K), zeros(p, K)
    for t in 1:K, k in 1:p
        t == ref && continue
        B[k, t], SE[k, t] = fit.b[bi[t] + k], se[bi[t] + k]
    end
    A = fill(-Inf, S, K)
    for s in 1:S, t in choices[s]
        A[s, t] = ai[s, t] == 0 ? 0.0 : fit.b[ai[s, t]]
    end
    P = zeros(n, K)
    for i in 1:n
        P[i, choices[o[i]]] = probs(i, fit.b)
    end
    return MobilityResult(B, SE, A, nms, origins, dests, dests[ref], P, n, fit.ll, fit.converged)
end

"""
    coeftable(r::MobilityResult) -> DataFrame

One row per covariate and non-reference destination: `destination`,
`covariate`, `estimate`, `std_error`, `z`, `p_value`. Estimates are log-odds
relative to `r.reference`.
"""
function coeftable(r::MobilityResult)
    js = findall(!=(r.reference), r.destinations)
    est, se = vec(r.coefficients[:, js]), vec(r.std_errors[:, js])
    z, p = _wald_table(est, se)
    return DataFrame(destination=repeat(r.destinations[js], inner=length(r.covariate_names)),
                     covariate=repeat(r.covariate_names, outer=length(js)),
                     estimate=est, std_error=se, z=z, p_value=p)
end

"""
    coef(r::MobilityResult) -> Vector{Float64}

Covariate effects, in the row order of `coeftable(r)`.
"""
coef(r::MobilityResult) = coeftable(r).estimate

"""
    stderror(r::MobilityResult) -> Vector{Float64}

Standard errors, in the row order of `coeftable(r)`.
"""
stderror(r::MobilityResult) = coeftable(r).std_error
