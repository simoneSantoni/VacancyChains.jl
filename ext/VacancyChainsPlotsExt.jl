"""
Plots.jl rendering for the `plot_*` functions. Data preparation is in
`src/visualization.jl`.
"""
module VacancyChainsPlotsExt

using Plots
using Printf
import VacancyChains: _render

const BLUE, ORANGE = "#257de0", "#f47230"
const INK, MUTED, GRID = "#191919", "#666666", "#e7e7e7"
const SEQUENTIAL = ["#cce3fd", "#84b9f3", "#338ced", "#2370cd", "#0e3d7e"]
const DIVERGING = ["#ec4647", "#efefef", "#257de0"]

_color(s) = parse(Plots.Colorant, s)

# Defaults shared by every plot. `kwargs` come last so callers can override.
function _canvas(; kwargs...)
    return plot(; legend=false, background_color=:white, foreground_color_text=_color(MUTED),
                foreground_color_axis=_color(GRID), foreground_color_border=_color(GRID),
                gridcolor=_color(GRID), gridalpha=1.0, gridlinewidth=1,
                titlefontsize=12, titlefontcolor=_color(INK), guidefontsize=9,
                guidefontcolor=_color(MUTED), tickfontsize=8, kwargs...)
end

_text(s, size, halign=:center, color=INK) = text(s, size, halign, _color(color))

# Left margin that fits the longest tick label.
_label_margin(labels) = (2 + 1.1 * maximum(length, labels)) * Plots.mm

function _render(::Val{:plot_chain_tree}, nodes, edges, termination, id; kwargs...)
    n = length(nodes)
    p = _canvas(; title="Chain $id: path of the vacancy", grid=false, axis=false, ticks=false,
                xlims=(0.4, n + 0.6), ylims=(-1.1, 1.1), size=(max(420, 150n), 220), kwargs...)
    for i in 1:(n - 1)
        plot!(p, [i + 0.12, i + 0.86], [0, 0]; color=_color(MUTED), linewidth=2, arrow=true)
        annotate!(p, i + 0.49, 0.5, _text(edges[i], 8, :center, MUTED))
    end
    external = termination === :external_hire
    inner = external ? (1:(n - 1)) : (1:n)
    scatter!(p, collect(inner), zeros(length(inner)); color=_color(BLUE), markersize=9,
             markerstrokecolor=:white, markerstrokewidth=2)
    external && scatter!(p, [n], [0]; color=:white, markersize=8,
                         markerstrokecolor=_color(BLUE), markerstrokewidth=2)
    for i in 1:n
        note = i == 1 ? "\nopening" :
               i < n ? "" :
               external ? "" : "\n" * replace(string(termination), "_" => " ")
        name = external && i == n ? "external hire" : nodes[i]
        annotate!(p, i, -0.55, _text(name * note, 9))
    end
    return p
end

function _bars(xs, heights; kwargs...)
    p = _canvas(; xgrid=false, ylims=(0, 1.12 * maximum(heights)), kwargs...)
    bar!(p, xs, heights; color=_color(BLUE), linecolor=:white, linewidth=0, bar_width=0.6, label="Observed")
    return p
end

function _render(::Val{:plot_length_distribution}, xs, counts; kwargs...)
    return _bars(xs, counts; title="Chain lengths", xlabel="Moves in chain", ylabel="Chains",
                 xticks=length(xs) <= 20 ? xs : :auto, xlims=(0.4, last(xs) + 0.6), kwargs...)
end

function _render(::Val{:plot_termination}, labels, shares; kwargs...)
    n = length(labels)
    p = _bars(1:n, shares; title="How chains end", ylabel="Share of chains",
              xticks=(1:n, labels), xlims=(0.3, n + 0.7), kwargs...)
    for i in 1:n
        annotate!(p, i, shares[i] + 0.05 * maximum(shares), _text(@sprintf("%.0f%%", 100shares[i]), 9))
    end
    return p
end

function _render(::Val{:heatmap}, labels, M, title; digits=0, diverging=false, kwargs...)
    n = length(labels)
    top = maximum(abs, M)
    top = top == 0 ? 1.0 : top
    colors = cgrad(_color.(diverging ? DIVERGING : SEQUENTIAL))
    side = clamp(150 + 70n, 360, 1000)
    p = _canvas(; title, xlabel="To", ylabel="From", grid=false, colorbar=true,
                xticks=(1:n, labels), yticks=(1:n, labels),
                xrotation=n > 4 ? 45 : 0, yflip=true, xlims=(0.5, n + 0.5), ylims=(0.5, n + 0.5),
                size=(side + 120, side), kwargs...)
    # Zero cells are left blank on the sequential scale.
    shown = diverging ? M : [v == 0 ? NaN : v for v in M]
    heatmap!(p, 1:n, 1:n, shown; color=colors, clims=diverging ? (-top, top) : (0, top))
    if n <= 12
        for i in 1:n, j in 1:n
            isnan(shown[i, j]) && continue
            share = abs(M[i, j]) / top
            label = digits == 0 ? string(round(Int, M[i, j])) : string(round(M[i, j]; digits))
            annotate!(p, j, i, _text(label, 8, :center, share > (diverging ? 0.75 : 0.5) ? "#ffffff" : INK))
        end
    end
    return p
end

function _render(::Val{:plot_mobility}, labels, M, title; kwargs...)
    total = sum(M)
    out, into = vec(sum(M, dims=2)), vec(sum(M, dims=1))
    gap = 0.04 * total
    # Top edge of each node, stacked downwards and centred on the taller side.
    function tops(sizes)
        edges = zeros(length(sizes))
        y = (total + gap * (count(>(0), sizes) - 1)) / 2
        for i in eachindex(sizes)
            sizes[i] == 0 && continue
            edges[i] = y
            y -= sizes[i] + gap
        end
        return edges
    end
    left, right = tops(out), tops(into)
    half = (total + gap * max(count(>(0), out), count(>(0), into))) / 2
    margin = 0.05 + 0.025 * maximum(length, labels)
    p = _canvas(; title, grid=false, axis=false, ticks=false,
                xlims=(-margin, 1 + margin), ylims=(-1.05half, 1.2half),
                size=(700, clamp(60 * length(labels) + 120, 320, 900)), kwargs...)

    xs = range(0.02, 0.98, length=60)
    ease = @. (xs - 0.02) / 0.96
    ease = @. ease^2 * (3 - 2ease)
    l, r = copy(left), copy(right)
    for i in eachindex(labels), j in eachindex(labels)
        w = M[i, j]
        w == 0 && continue
        upper = @. l[i] + (r[j] - l[i]) * ease
        plot!(p, Shape([xs; reverse(xs)], [upper; reverse(upper .- w)]);
              fillcolor=_color(BLUE), fillalpha=0.3, linecolor=:white, linewidth=1)
        l[i] -= w
        r[j] -= w
    end
    for (sizes, edges, x, tx, align) in ((out, left, 0.0, -0.015, :right), (into, right, 0.98, 1.015, :left))
        for i in eachindex(labels)
            sizes[i] == 0 && continue
            y = edges[i]
            plot!(p, Shape([x, x + 0.02, x + 0.02, x], [y, y, y - sizes[i], y - sizes[i]]);
                  fillcolor=_color(BLUE), linewidth=0, linecolor=_color(BLUE))
            annotate!(p, tx, y - sizes[i] / 2, _text("$(labels[i]) ($(round(Int, sizes[i])))", 9, align))
        end
    end
    annotate!(p, 0.0, 1.12half, _text("From", 9, :left, MUTED))
    annotate!(p, 1.0, 1.12half, _text("To", 9, :right, MUTED))
    return p
end

function _render(::Val{:plot_coefficients}, labels, est, lo, hi, xlabel, ref; kwargs...)
    n = length(labels)
    p = _canvas(; title="Estimates with 95% confidence intervals", xlabel, ygrid=false,
                yticks=(1:n, labels), ylims=(0.4, n + 0.6), yflip=true,
                size=(640, clamp(28n + 120, 240, 1400)), left_margin=_label_margin(labels) / 4, kwargs...)
    ref === nothing || vline!(p, [ref]; color=_color(MUTED), linestyle=:dash, linewidth=1.5)
    for i in 1:n
        plot!(p, [lo[i], hi[i]], [i, i]; color=_color(BLUE), linewidth=2)
    end
    scatter!(p, est, 1:n; color=_color(BLUE), markersize=5, markerstrokecolor=:white, markerstrokewidth=1)
    return p
end

function _render(::Val{:plot_fitted_lengths}, xs, observed, fitted; kwargs...)
    top = max(maximum(observed), maximum(fitted))
    p = _bars(xs, observed; title="Observed and fitted chain lengths", xlabel="Moves in chain",
              ylabel="Share of chains", legend=:topright, foreground_color_legend=nothing,
              xticks=length(xs) <= 20 ? xs : :auto, ylims=(0, 1.12top), xlims=(0.4, last(xs) + 0.6), kwargs...)
    plot!(p, xs, fitted; color=_color(ORANGE), linewidth=2, marker=:circle, markersize=5,
          markerstrokecolor=:white, markerstrokewidth=1, label="Fitted")
    return p
end

function _render(::Val{:plot_residuals}, fitted, residuals; kwargs...)
    lo, hi = extrema(fitted)
    pad = max(0.05 * (hi - lo), 0.1)
    p = _canvas(; title="Chain-length residuals", xlims=(lo - pad, hi + pad), xlabel="Expected chain length",
                ylabel="Pearson residual", kwargs...)
    hline!(p, [0]; color=_color(MUTED), linestyle=:dash, linewidth=1.5)
    scatter!(p, fitted, residuals; color=_color(BLUE), markeralpha=0.6, markersize=4,
             markerstrokecolor=:white, markerstrokewidth=0.5)
    return p
end

end # module
