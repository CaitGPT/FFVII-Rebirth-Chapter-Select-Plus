"""Record a chapter batch's results: steps whose checks all passed go into data/vetted.tsv; the rest are listed.

    python tools/record_vetting.py <vet-chN.tsv> [--held <row>=<reason> ...] [--evidence <name>]

<vet-chN.tsv> is the jump-check output (vet_chapter.py). A step can also be held back by hand (--held), for example
when its play-on failed. Re-recording a step replaces its line. Then run tools/build_steps.py to refresh steps.tsv.
"""
import argparse
import csv
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VETTED = ROOT / "data" / "vetted.tsv"
HELD = ROOT / "data" / "held.tsv"
HEADERS = {VETTED: "# Steps that passed their checks in the game. Columns: row, date, evidence.\n",
           HELD: "# Steps held back from release, with the reason. Columns: row, date, reason.\n"}


def read(path: Path) -> dict:
    out = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            if line and not line.startswith("#"):
                out[line.split("\t")[0]] = line
    return out


def write(path: Path, lines: dict) -> None:
    path.write_text(HEADERS[path] + "".join(lines[k] + "\n" for k in sorted(lines)), encoding="utf-8")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("results", type=Path)
    p.add_argument("--held", nargs="*", default=[])
    p.add_argument("--evidence", default="")
    a = p.parse_args()
    today = date.today().isoformat()
    evidence = a.evidence or a.results.parent.name
    held_by_hand = dict(h.split("=", 1) for h in a.held)
    vetted, held = read(VETTED), read(HELD)
    rows = [r for r in csv.reader(a.results.read_text(encoding="utf-8").splitlines(), delimiter="\t")]
    passed, failed = [], []
    for r in rows:
        if not r or r[0] in ("row", "final_load", "crash_before") or len(r) < 2:
            continue
        row, verdict = r[0], r[1]
        if verdict == "pass" and row not in held_by_hand:
            vetted[row] = f"{row}\t{today}\t{evidence}"
            held.pop(row, None)
            passed.append(row)
        else:
            reason = held_by_hand.get(row) or (verdict if len(r) < 12 else
                f"{verdict}: landed={r[2]} setup={r[3]} items={r[4]} menu={r[5]}({r[9]}) objective={r[6]}({r[11]})")
            held[row] = f"{row}\t{today}\t{reason}"
            vetted.pop(row, None)
            failed.append(row)
    write(VETTED, vetted)
    write(HELD, held)
    print(f"vetted {len(passed)}: {' '.join(passed)}")
    print(f"held {len(failed)}: {' '.join(failed)}")


if __name__ == "__main__":
    main()
