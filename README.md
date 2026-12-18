# VacancyChains.jl

[![Mobility Analysis](https://img.shields.io/badge/Mobility-Analysis-orange.svg)](https://github.com/simoneSantoni/VacancyChains.jl)
[![Build Status](https://github.com/simoneSantoni/VacancyChains.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/simoneSantoni/VacancyChains.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![Documentation](https://img.shields.io/badge/docs-stable-blue.svg)](https://simoneSantoni.github.io/VacancyChains.jl/stable/)
[![Documentation](https://img.shields.io/badge/docs-dev-blue.svg)](https://simoneSantoni.github.io/VacancyChains.jl/dev/)
[![Julia](https://img.shields.io/badge/Julia-1.10+-purple.svg)](https://julialang.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

<p align="center">
  <img src="docs/src/assets/logo.svg" alt="VacancyChains.jl icon" width="160">
</p>

A Julia package for **vacancy chain analysis**: modeling temporally ordered sequences of moves in which an entity vacating a position triggers another entity to fill it.

A vacancy chain begins when a position becomes open (e.g., a worker retires, a hermit crab abandons a shell) and propagates as the resulting opening is filled by another entity, who in turn vacates their own position, and so on until the chain terminates. VacancyChains.jl reconstructs such chains from move records, summarizes them (chain lengths, vacancy multiplier, mobility tables, termination patterns), models them (Markov mobility, opportunity/demand, chain-length and mobility regressions), and plots the results.

## Installation

```julia
using Pkg
Pkg.add(url="https://github.com/simoneSantoni/VacancyChains.jl")
```

## Basic Example

```julia
using VacancyChains

# Define a sequence of moves
moves = [
    Move(actor=1, from="position_A", to="position_B", time=1.0),
    Move(actor=2, from="position_C", to="position_A", time=2.0),
    Move(actor=3, from=nothing,      to="position_C", time=3.0),
]
seq = MoveSequence(moves)

# Reconstruct vacancy chains
chains = build_chains(seq)

# Descriptive summaries
println(chain_lengths(chains))
println(chain_multiplier(chains))

# Fit a stratum-level Markov mobility model
result = fit_markov(chains)

# View results
println(result)
```

## Documentation

See the [documentation](https://simoneSantoni.github.io/VacancyChains.jl/stable/) for the user guide, the API reference, and the literature the package builds on.

## License

MIT License — see [LICENSE](LICENSE) for details.
