"""
Plotting functions.

Each `plot_*` function prepares plain data here and hands it to `_render`,
whose methods live in the `VacancyChainsPlotsExt` package extension. The
extension loads with [Plots.jl](https://docs.juliaplots.org), so the package
itself does not depend on a plotting backend. Extra keyword arguments are
passed on to Plots and override the defaults.
"""

_render(::Val{name}, args...; kwargs...) where name =
    throw(ErrorException("$name needs Plots.jl: install it and run `using Plots` first"))

_require_chains(cs::ChainSet) =
    n_chains(cs) == 0 && throw(ArgumentError("cannot plot an empty ChainSet"))

# Square matrix over the union of labels, from (from, to, value) triples.
function _square(from, to, values)
    labels = sort!(unique(vcat(from, to)))
    idx = Dict(s => i for (i, s) in enumerate(labels))
    M = zeros(length(labels), length(labels))
    for (f, t, v) in zip(from, to, values)
        M[idx[f], idx[t]] += v
    end
    return labels, M
end

# Descriptive plots ----------------------------------------------------------

"""
    plot_chain_tree(chain::Chain; kwargs...)

Cascade diagram of a single chain. The vacancy starts at the origin on the
left and moves right; each arrow is a move, labelled with the actor who fills
the vacancy and the time. The last node shows how the chain ended.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_chain_tree(chain::Chain; kwargs...)
    isempty(chain.moves) && throw(ArgumentError("cannot plot an empty chain"))
    nodes = [_label(first(chain.moves).to, nothing)]
    append!(nodes, _label(m.from, nothing) for m in chain.moves)
    edges = ["actor $(m.actor)\nt = $(m.time)" for m in chain.moves]
    return _render(Val(:plot_chain_tree), nodes, edges, chain.termination, chain.id; kwargs...)
end

"""
    plot_length_distribution(cs::ChainSet; kwargs...)

Bar chart of the number of chains of each length.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_length_distribution(cs::ChainSet; kwargs...)
    _require_chains(cs)
    lengths = chain_lengths(cs)
    xs = 1:maximum(lengths)
    return _render(Val(:plot_length_distribution), xs, [count(==(x), lengths) for x in xs]; kwargs...)
end

"""
    plot_mobility(cs::ChainSet; layout::Symbol=:sankey, by=nothing, kwargs...)

Mobility between positions, or between strata if `by` is a
[`PositionAttribute`](@ref). `layout=:sankey` draws origins on the left,
destinations on the right, and ribbons whose width is the number of moves.
`layout=:matrix` draws the same counts as a heatmap, which reads better with
many categories.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_mobility(cs::ChainSet; layout::Symbol=:sankey, by=nothing, kwargs...)
    layout in (:sankey, :matrix) ||
        throw(ArgumentError("layout must be :sankey or :matrix, got :$layout"))
    _require_chains(cs)
    from = [_label(m.from, by) for c in cs for m in c.moves]
    to   = [_label(m.to, by) for c in cs for m in c.moves]
    labels, M = _square(from, to, ones(length(from)))
    title = by === nothing ? "Moves between positions" : "Moves between strata"
    layout === :matrix && return _render(Val(:heatmap), labels, M, title; kwargs...)
    return _render(Val(:plot_mobility), labels, M, title; kwargs...)
end

"""
    plot_stratum_flows(cs::ChainSet, attr::PositionAttribute; kwargs...)

Heatmap of the number of moves between strata, with origins in rows and
destinations in columns. Empty cells are zero.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_stratum_flows(cs::ChainSet, attr::PositionAttribute; kwargs...)
    _require_chains(cs)
    f = stratum_flows(cs, attr)
    labels, M = _square(f.from_stratum, f.to_stratum, f.count)
    return _render(Val(:heatmap), labels, M, "Moves between strata"; kwargs...)
end

"""
    plot_termination(cs::ChainSet; kwargs...)

Bar chart of the share of chains ending in each way that occurs in the data.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_termination(cs::ChainSet; kwargs...)
    _require_chains(cs)
    t = termination_summary(cs)
    t = t[t.count .> 0, :]
    labels = replace.(string.(t.termination), "_" => " ")
    return _render(Val(:plot_termination), labels, t.proportion; kwargs...)
end

# Estimation-output plots ----------------------------------------------------

# (labels, estimates, standard errors, axis label, lower bound, upper bound,
#  reference line or nothing)
function _coefficient_data(r::MarkovResult)
    t = coeftable(r)
    t = t[t.count .> 0, :]
    return (t.from_stratum .* " → " .* t.to_stratum, t.probability, t.std_error,
            "Transition probability", 0.0, 1.0, nothing)
end
function _coefficient_data(r::OpportunityResult)
    t = coeftable(r)
    t = t[(t.component .=== :supply) .& (t.count .> 0), :]
    fate(s) = s == "<external>" ? "external hire" : s == "<unfilled>" ? "never filled" : "from $s"
    return (t.stratum .* ": " .* fate.(t.source), t.estimate, t.std_error,
            "Fill probability", 0.0, 1.0, nothing)
end
_coefficient_data(r::ChainLengthResult) =
    (r.covariate_names, r.coefficients, r.std_errors, "Coefficient (log scale)", -Inf, Inf, 0.0)
function _coefficient_data(r::MobilityResult)
    t = coeftable(r)
    return (t.destination .* ", " .* t.covariate, t.estimate, t.std_error,
            "Log-odds relative to $(r.reference)", -Inf, Inf, 0.0)
end
_coefficient_data(r) =
    throw(ArgumentError("plot_coefficients does not support a $(typeof(r))"))

"""
    plot_coefficients(result; kwargs...)

Estimates with 95% Wald confidence intervals, for any `fit_*` result.
Intervals for probabilities are cut off at 0 and 1. For a
[`MarkovResult`](@ref) or [`OpportunityResult`](@ref) only transitions that
occur in the data are shown, and for the latter only the fill probabilities.
Estimates without a finite standard error are drawn without an interval.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_coefficients(result; kwargs...)
    labels, est, se, xlabel, lo, hi, ref = _coefficient_data(result)
    isempty(labels) && throw(ArgumentError("the result has no coefficients to plot"))
    half = quantile(Normal(), 0.975) .* [isfinite(s) ? s : 0.0 for s in se]
    return _render(Val(:plot_coefficients), labels, est, max.(est .- half, lo),
                   min.(est .+ half, hi), xlabel, ref; kwargs...)
end

"""
    plot_transition_matrix(result::MarkovResult; kwargs...)

Heatmap of estimated transition probabilities, with origins in rows and
destinations in columns. Empty cells are zero.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
plot_transition_matrix(r::MarkovResult; kwargs...) =
    _render(Val(:heatmap), r.stratum_names, r.transition_matrix,
            "Transition probabilities"; digits=2, kwargs...)

"""
    plot_fitted_lengths(result::ChainLengthResult; kwargs...)

Observed chain-length distribution (bars) against the distribution implied by
the fitted model, averaged over chains (points).

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_fitted_lengths(r::ChainLengthResult; kwargs...)
    xs = 1:(maximum(r.observed) + 1)
    n = length(r.observed)
    observed = [count(==(x), r.observed) / n for x in xs]
    fitted = [sum(pdf(_extra_moves(f - 1, r.dispersion), x - 1) for f in r.fitted) / n for x in xs]
    return _render(Val(:plot_fitted_lengths), xs, observed, fitted; kwargs...)
end
plot_fitted_lengths(r; kwargs...) =
    throw(ArgumentError("plot_fitted_lengths needs a ChainLengthResult, got a $(typeof(r))"))

"""
    plot_residuals(result; kwargs...)

Diagnostic residual plot.

- For a [`ChainLengthResult`](@ref): Pearson residuals against expected chain
  length.
- For a [`MarkovResult`](@ref): heatmap of Pearson residuals of the cell
  counts from *perfect mobility*, where destination does not depend on origin.
  (The Markov model itself fits its own counts exactly.) Positive cells are
  flows more frequent than expected.

Requires `using Plots`. Other keyword arguments are passed to Plots.
"""
function plot_residuals(r::ChainLengthResult; kwargs...)
    μ = r.fitted .- 1
    residuals = (r.observed .- r.fitted) ./ sqrt.(μ .+ μ .^ 2 ./ r.dispersion)
    return _render(Val(:plot_residuals), r.fitted, residuals; kwargs...)
end
function plot_residuals(r::MarkovResult; kwargs...)
    C = r.transition_counts
    sum(C) == 0 && throw(ArgumentError("the result has no moves to plot"))
    E = sum(C, dims=2) * sum(C, dims=1) ./ sum(C)
    R = [e > 0 ? (c - e) / sqrt(e) : 0.0 for (c, e) in zip(C, E)]
    return _render(Val(:heatmap), r.stratum_names, R,
                   "Pearson residuals from perfect mobility"; digits=1, diverging=true, kwargs...)
end
plot_residuals(r; kwargs...) =
    throw(ArgumentError("plot_residuals does not support a $(typeof(r))"))
