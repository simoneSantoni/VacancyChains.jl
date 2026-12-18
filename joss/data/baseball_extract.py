"""Reproduce the included CSV from the pinned SABR Lahman source files."""

import csv
import hashlib
import sys
from pathlib import Path


def verified_rows(directory, filename, digest):
    source = directory / filename
    if hashlib.sha256(source.read_bytes()).hexdigest() != digest:
        raise ValueError(f"{filename} differs from the documented snapshot")
    with source.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def team_key(row):
    return row["yearID"], row["lgID"], row["teamID"]


def in_panel(row):
    return row["lgID"] in ("AL", "NL") and 1998 <= int(row["yearID"]) <= 2025


def main(directory):
    teams = verified_rows(directory, "Teams.csv",
        "0e7afdd8b837d0edaca770a28817eec6613bd8255979c1be6e3f5827f4b88fd6")
    managers = verified_rows(directory, "Managers.csv",
        "a21ec5da44dcb978b75cfd04f3167b00abd9f5e0f9b3143176833dd3dc1d9da9")
    clubs = {team_key(row): row["franchID"] for row in teams if in_panel(row)}
    assert len(clubs) == sum(in_panel(row) for row in teams) == 840
    fields = ("yearID", "lgID", "teamID", "franchID", "inseason", "playerID", "G")
    out = csv.DictWriter(sys.stdout, fields, extrasaction="ignore", lineterminator="\n")
    out.writeheader()
    for row in managers:
        if in_panel(row):
            out.writerow({**row, "franchID": clubs[team_key(row)]})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
