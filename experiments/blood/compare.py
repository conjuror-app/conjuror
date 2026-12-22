"""Compile both CLIs in isolation and compare the same argv batch."""
import os
from pathlib import Path
import subprocess
import tempfile

here = Path(__file__).resolve().parent
feature = here.parents[1] / "Conjuror/Features/Calculator"
blood = Path.home() / ".blood/bin/blood"
os.chdir(here)

with tempfile.TemporaryDirectory() as tmp:
    swift = Path(tmp) / "swift-calc"
    port = Path(tmp) / "blood-calc"
    subprocess.run(["swiftc", "-swift-version", "6", "main.swift", *sorted((feature / "Models").glob("*.swift")),
                    *sorted((feature / "Services").glob("Calculator*.swift")), "-o", swift], check=True)
    subprocess.run([blood, "build", "-o", port], check=True)
    baseline = Path("cases.txt").read_text().splitlines()
    probes = Path("gaps.txt").read_text().splitlines()
    cases = baseline + probes

    def run(binary):
        rows = subprocess.check_output([binary, *cases], text=True).splitlines()
        if len(rows) != len(cases):
            raise SystemExit(f"{binary} returned {len(rows)} rows for {len(cases)} cases")
        return rows

    expected, actual = run(swift), run(port)
    failures = 0
    for case, a, b in zip(baseline, expected, actual):
        if a != b:
            print(f"{case!r}  Swift {a!r}  Blood {b!r}")
            failures += 1
    size = len(baseline)
    rejected = expected[:size].count("nil")
    print(f"{size-failures}/{size} baseline matches ({rejected} Swift rejections)")
    print("Exploratory probes (informational only)")
    for case, a, b in zip(probes, expected[size:], actual[size:]):
        print(f"{case!r}  Swift {a!r}  Blood {b!r}")
    raise SystemExit(bool(failures))
