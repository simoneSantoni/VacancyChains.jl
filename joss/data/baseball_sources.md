# Baseball manager data

`baseball_stints.csv` is an adaptation of the 1871–2025 Lahman Baseball Database, copyright 1996–2025 by the Society for American Baseball Research (SABR), donated by Sean Lahman. The extract is distributed under the same Creative Commons Attribution-ShareAlike 3.0 Unported license. [SABR release](https://sabr.org/lahman-database/) · [Data license](https://creativecommons.org/licenses/by-sa/3.0/) · [Source documentation, including attribution and field definitions](https://github.com/cbwinslow/lahman-database-csv/blob/0377e0b8d3f1b8f6710cc4faee7d842d0e81f344/data/readme2025.txt)

The extract contains all American League and National League manager stints for 1998 through 2025, when both leagues together fielded 30 franchises. It has 1,028 rows covering 840 franchise-seasons. `baseball_extract.py` selected six fields from `Managers.csv`, joined `franchID` from `Teams.csv` by year, league and team, and wrote the selected rows in source order. The franchise identifier follows a club through a relocation or change of name. `inseason` gives the order of manager appearances for a team-season. `G` gives games managed during the stint. A one-game appearance qualifies for either roster endpoint in the baseline analysis.

The replication script reads the included extract offline. To rebuild it from the pinned source mirror, run the following from the repository root with Git and Python 3 installed.

```sh
git clone https://github.com/cbwinslow/lahman-database-csv.git /tmp/lahman-2025
git -C /tmp/lahman-2025 checkout --detach 0377e0b8d3f1b8f6710cc4faee7d842d0e81f344
python3 joss/data/baseball_extract.py /tmp/lahman-2025/data > /tmp/baseball_stints.csv
cmp /tmp/baseball_stints.csv joss/data/baseball_stints.csv
```

The extraction script checks both input hashes before applying transformations. The SHA-256 digest of the resulting extract is `26590fc1a8c6db62ac5882b81db940833ab983f926effd3c39925dbd74db78a5`. [Pinned Managers file](https://github.com/cbwinslow/lahman-database-csv/blob/0377e0b8d3f1b8f6710cc4faee7d842d0e81f344/data/Managers.csv) · [Pinned Teams file](https://github.com/cbwinslow/lahman-database-csv/blob/0377e0b8d3f1b8f6710cc4faee7d842d0e81f344/data/Teams.csv)

Each of the 27 off-season comparisons uses the last recorded manager at each franchise in the closing season and the first recorded manager at each franchise in the next season. The sensitivity analysis takes the same endpoints after filtering out stints shorter than ten games. The observed one-to-one assignments identify transfers and replacements. Calendar appointment dates, interim off-season appointments and managers' employment outside these 30 posts are unobserved. The ordinal phases in `baseball.jl` encode vacancy direction within each comparison. League flows use franchises' incoming-season league for both ends of a move, including the 2012–13 boundary when Houston changed leagues.
