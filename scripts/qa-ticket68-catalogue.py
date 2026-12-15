#!/usr/bin/env python3
"""Verify that the #68 matrices and the candidate data agree."""

import csv
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs/backend/equipment-load-2026-12-14"


def read_by_id(filename, delimiter=";"):
    with (DOCS / filename).open(encoding="utf-8-sig", newline="") as source:
        rows = list(csv.DictReader(source, delimiter=delimiter))
    by_id = {row["ID"]: row for row in rows}
    assert len(rows) == len(by_id), f"Duplicate IDs in {filename}"
    return by_id


def main():
    original_charge = read_by_id("matrice-audit-charges.csv", ",")
    original_other = read_by_id("matrice-hors-premier-lot.csv", ",")
    matrix = read_by_id("matrice-qualification-443.csv")
    assert len(matrix) == 443
    assert set(matrix) == set(original_charge) | set(original_other)

    historic = read_by_id("contrats-historiques-56.csv")
    missing_before = {
        identifier for identifier, row in original_charge.items()
        if row["Coach actif"] == "Oui"
        and "load" in row["Suivis actuels"].split(",")
        and row["Sémantique actuelle (EID:portée:nb:sym.)"] == "—"
    }
    assert set(historic) == missing_before and len(historic) == 56

    migration = (ROOT / "supabase/migrations/20261215084149_ticket68_qualify_historic_load_contracts.sql").read_text()
    declared = re.findall(
        r"\('([A-Z0-9]+)','(E[0-9]+)','([a-z_]+)',(\d),(false|true),'([a-z_]+)'\)",
        migration,
    )
    assert len(declared) == len({row[0] for row in declared}) == 26
    assert {row[0] for row in declared} == {
        identifier for identifier, row in historic.items() if row["Portée numérique"]
    }
    for identifier, equipment, scope, count, symmetry, basis in declared:
        row = historic[identifier]
        assert row["Équipement porteur candidat"] == equipment, identifier
        assert row["Portée numérique"] == scope, identifier
        assert row["Nombre d’objets"] == count, identifier
        assert row["Symétrie"] == symmetry, identifier
        assert row["Convention proposée"] == basis, identifier
        assert row["État"] == matrix[identifier]["État du lot candidat #68"], identifier

    v23 = read_by_id("contrats-v23-prepares.csv")
    catalogue = json.loads((ROOT / "supabase/qualification/catalogue-v23.json").read_text())
    sports = {item["id"]: item["sport"] for item in catalogue["items"] if item["kind"] == "sport"}
    assert set(v23) == set(sports) == {f"EX{i}" for i in range(601, 684)}
    for identifier, sport in sports.items():
        row = v23[identifier]
        role = "CARDIO" if identifier in {"EX644", "EX645", "EX646"} else ", ".join(sport["usable_for"])
        assert row["Rôles préparés"] == role, identifier
        assert row["Mode du dossier V23"] == sport["coach_mode"], identifier
        assert row["Échauffement"] == str(sport["warmup"]).lower(), identifier
        assert row["Sélection manuelle candidate"] == "Fermée" and row["Coach candidat"] == "Fermé", identifier
    print("PASS #68: 443 fiches, 56 historiques revus, 26 contrats en SQL et 83 V23 préparés avec les portes fermées")


if __name__ == "__main__":
    main()
