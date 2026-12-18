# Journal of Statistical Software submission draft

[Read the manuscript](article.pdf) · [Edit the LaTeX source](article.tex) · [Download the software and replication archive](VacancyChains-0.1.0-replication.zip)

- [x] Review Journal of Statistical Software (JSS) standards, published examples, and submission guidelines.
- [x] Assess the implemented behavior of VacancyChains.jl against its source and tests.
- [x] Draft a JSS article illustrating VacancyChains.jl and reproduce its results.

## What the panel found

| Review area | Consequence for the paper |
| --- | --- |
| Computational social science, sociology, and mobility data | A post identifies a vacancy across different people's records. Adding Michigan’s Fifth District turns Ford’s December appointment into an internal transfer. The baseball panel defines the market as 30 franchise manager posts. A coach promoted within his own club can enter that market from outside. |
| Markov models and statistics | The fitted rows describe where movers went, conditional on their grade of origin. Junior-to-middle worker transfers carried vacancies in the opposite direction. A grade with no retained departures has an unidentified destination distribution. |
| Julia implementation | Strict matching compares ordered record indices, so the two events of August 9 require a documented order. Every non-exit record appears once. A filled opening with an unobserved seed can start a chain, while an exit with no fill produces none. |
| Reproducibility and replicability | One command replays the historical reconstructions and the roster and shell analyses. Contemporary appointment records, pinned source files, an extraction script, and checks against individual-level counts make the empirical coding auditable. |

The distinction between two denominators is visible in the personnel example. Six fills across three reconstructed chains give a multiplier of 2. Following the three observed exits instead gives five fills, including zero at the last exit. The historical case checks a separate interpretation. Ending the record in August labels the outstanding vice-presidential vacancy `:abolished`. December's appointment shows that this was an observation-window effect. [Senate officeholder history](https://www.senate.gov/about/officers-staff/vice-president/vice-presidents.htm) · [Ford Presidential Library chronology](https://www.fordlibrarymuseum.gov/digital-research-room/topic-guides/establishment-and-first-uses-25th-amendment)

## Empirical applications

| Application | What the observations identify | Replication materials |
| --- | --- | --- |
| US executive and House succession, 1973–1974 | Dated fills give waits of 57, 77, 0, and 132 days across three offices. Choosing the special election or the oath as the House fill changes when the first chain appears complete. | [Boundary and window analysis](succession.jl) · [Vacancy intervals for Figure 1](office-intervals.csv) |
| Major League Baseball managers, 1998–2025 | The closing and opening rosters give 217 changes of incumbent across 810 comparisons. Filtering out stints shorter than ten games gives 150. The paper checks the Chicago–Milwaukee path against reporting on the appointments. | [Roster analysis](baseball.jl) · [Data, extraction, and license](data/baseball_sources.md) · [Annual counts for Figure 2](baseball-turnover.csv) |
| Hermit-crab shell exchange | A field observer recorded three successive acquisitions. In a separate experiment, 39 groups with paired occupancies show how the vacancy can stay at the same rank while individual crabs change shells. | [Field and checkpoint analyses](shells.jl) · [Experimental data provenance and license](data/shell-sources.md) |

## Reproduce the article

Use Julia 1.13.3 for the reference run. From the repository root or the top-level directory of the extracted archive, run the following commands. The first command installs the dependencies in the article's pinned environment. The personnel and office ledgers are embedded in the scripts. The baseball and shell inputs are included in the archive and read locally. Running the analysis also regenerates the two CSV files used by the manuscript figures.

```sh
julia --project=joss -e 'using Pkg; Pkg.instantiate()'
julia --project=joss joss/replication.jl > reproduced.txt
diff -u joss/replication-output.txt reproduced.txt
julia --project=joss test/runtests.jl
```

The reference platform was x86-64 Linux. The environment loads VacancyChains.jl 0.1.0 from the surrounding package directory. The archive includes the MIT license, package documentation, tests, and source from revision `47cd7fc216677370eb8a92ee29c66bfeeb54bf9f`. For JSS's ASCII source convention, the archived Julia files use Unicode escapes in strings and comments and spell two test expressions with `isapprox`. [Replication script](replication.jl) · [Reference output](replication-output.txt) · [Dependency manifest](Manifest.toml) · [Upstream source revision](https://github.com/simoneSantoni/VacancyChains.jl/tree/47cd7fc216677370eb8a92ee29c66bfeeb54bf9f)

To rebuild the manuscript, run `latexmk -pdf article.tex` in this directory with pdfLaTeX, BibTeX, the JSS class and bibliography style, TikZ, PGFPlots, and csvsimple installed. The two figure CSVs in this directory allow an immediate rebuild. The journal's plain-LaTeX template supplies the style files. The draft uses the class's `nojss` option to suppress space reserved for an assigned volume, issue, and DOI. [Bibliography](references.bib) · [JSS style guide and template](https://www.jstatsoft.org/style)

## Journal standards and role models

JSS reviews the article and software together. A research article should explain the method and implementation, compare related open-source tools, and demonstrate the workflow in a substantive application. An initial submission requires a JSS-style PDF, GPL-compatible software source, and materials that reproduce every reported result on at least one platform. The journal encourages a standalone script and saved reference output. The paper compares the package with tools for career sequences, Markov analysis, and vacancy simulation. [Journal mission](https://www.jstatsoft.org/mission) · [Instructions for authors](https://www.jstatsoft.org/authors) · [Submission guide](https://www.jstatsoft.org/guides/submission)

- Gabadinho and colleagues organize their article around the state-sequence object. The draft follows that example by showing what a chain retains and why its successive records can belong to different people. [Analyzing and Visualizing State Sequences in R with TraMineR](https://www.jstatsoft.org/article/view/v040i04)
- Bouchet-Valat and Kamiński connect design choices in a Julia package to an executable tabular workflow. The draft uses that approach to connect the position index and chain objects to tables an analyst can inspect. [DataFrames.jl: Flexible and Fast Tabular Data in Julia](https://www.jstatsoft.org/article/view/v107i04)

## Before submission

Confirm the proposed byline, affiliation, and correspondence details. The draft uses the package author listed in the project metadata and the affiliation on the author's institutional profile. [Package metadata](../Project.toml) · [Institutional profile](https://www.bayes.citystgeorges.ac.uk/faculties-and-research/experts/simone-santoni)

The main editorial decision is whether version 0.1.0 supports a full research article. It implements one matching rule and one closed-form estimator. The political case checks dated appointments across three offices. The baseball panel covers 27 off-seasons, and the shell comparison includes 39 groups. Neither panel observes intervening events continuously, so validation of the matching algorithm against a larger, event-by-event replacement history remains open. JSS also describes a code-snippet track for narrower contributions. Before packaging a final release, reconcile the package README's feature list and the introductory chain docstring with the tested behavior, particularly unseeded chains and the plotting and regression stubs. [Journal scope](https://www.jstatsoft.org/mission) · [Package README](../README.md) · [Reconstruction source](../src/chain.jl)
