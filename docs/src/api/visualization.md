# Visualization API

The plotting functions are a package extension for
[Plots.jl](https://docs.juliaplots.org): they become available after
`using Plots`, and raise an error that says so otherwise. Each returns a
`Plots.Plot`, and passes extra keyword arguments on to Plots. See the
[Visualization guide](../guide/visualization.md) for rendered examples.

## Descriptive plots

```@docs
plot_chain_tree
plot_length_distribution
plot_mobility
plot_stratum_flows
plot_termination
```

## Estimation-output plots

```@docs
plot_coefficients
plot_transition_matrix
plot_fitted_lengths
plot_residuals
```
