# Hermit-crab observations

## Field observation

Ivan Chase describes introducing an empty shell into a Long Island tide pool in June 1986. The opening paragraphs identify the first, second, and third animals and the shell each left and acquired. The transcription in `shells.jl` assigns these animals ordinal IDs, uses each animal's ordinal ID to label its original shell, and assigns the offered shell its own identifier. The third animal leaves a shell with a large hole. The account ends without reporting a fourth acquisition. Its elapsed times are approximate. The script uses sequence order as its time variable. This coding of three reported events reproduces no article text, illustrations, or video. [Chase (2012), “Life is a Shell Game,” *Scientific American*](https://doi.org/10.1038/scientificamerican0612-76)

## Marked-crab experiments

Svenja Tidau and Mark Briffa deposited `linearity.csv` with their study of shell acquisition under ambient sound and ship noise. The copy here, `shell-linearity.csv`, retains the original file bytes, including line endings, with a different filename. The other tables in the deposit address different outcomes. The replication uses the individually identified animals in this one table. [Versioned Figshare dataset](https://doi.org/10.6084/m9.figshare.24711306.v1) · [Study methods and results](https://doi.org/10.1016/j.scitotenv.2024.171309)

The DataCite record for this version specifies Creative Commons Attribution 4.0 International. The attribution for this data file is Svenja Tidau and Mark Briffa (2024), “Tidau and Briffa 2023 Anthropogenic noise limits resource distribution without changing social hierarchies,” Figshare, version 1. [License](https://creativecommons.org/licenses/by/4.0/) · [DataCite rights metadata](https://api.datacite.org/dois/10.6084/m9.figshare.24711306.v1)

To check the deposited bytes from the repository root, run the following commands. The replication itself uses the included file offline.

```sh
curl -fL https://ndownloader.figshare.com/files/43417479 -o /tmp/vacancychains-linearity.csv
cmp /tmp/vacancychains-linearity.csv joss/data/shell-linearity.csv
sha256sum joss/data/shell-linearity.csv
```

The original Figshare MD5 is `df2262ee27d6b17c68cc0cc4d052f9ec`. The SHA-256 checked by the script is `26056732ec79048d12e0a5a5f0a9b01afa41dfb0252acd262bd5cffb84d9aa74`. [Figshare file metadata](https://api.figshare.com/v2/articles/24711306/versions/1)

Each `chain` identifies an experimental group of five marked crabs and its own set of six shells. The experimenters added one empty shell at the start. Rank 1 identifies this largest shell and rank 6 the smallest. A physical shell is identified here by group and rank together. `crab` identifies the individual and `sh.rank` records the occupied shell at `1h` or `24h`. The lone unoccupied rank at a checkpoint can be recovered by taking the set difference between ranks 1–6 and the five occupied ranks. The study's methods and Figure 1 describe six shells, and the archived table contains the sixth rank. The archive's separate coding protocol describes the smallest shell rank as 5. [Experimental protocol and Figure 1](https://doi.org/10.1016/j.scitotenv.2024.171309) · [Deposited variable descriptions](https://ndownloader.figshare.com/files/43417572)

The archive has 435 animal records, comprising 46 group observations at one hour and 41 at 24 hours. One animal in group C46 (`ID237`) has recorded rank 0 at one hour, leaving ranks 3 and 4 both unassigned. The script drops this ambiguous group-checkpoint and keeps groups with complete measurements at both times. It applies the same checks to both sound treatments. It compares each animal with itself, pools the two treatments, and reports the number of net rank changes and the destinations of those changes. The authors' treatment comparisons instead involve shell quality, group-level benefit and hierarchy. An animal could switch several times between checkpoints or return to its original shell.
