"""Compare every CalculatorResult field and nil across shared context snapshots."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

here = Path(__file__).resolve().parent
feature = here.parents[1] / "Conjuror/Features/Calculator"
blood = Path.home() / ".blood/bin/blood"
os.chdir(here)

baseline = json.loads(Path("context.json").read_text())
contexts = {
    "leap": baseline,
    "summer": dict(baseline, now="2026-08-12T12:00:00Z", zone="Europe/London",
                   currency="USD", base="EUR", rates={"USD": 1.25, "GBP": 0.75,
                   "JPY": 125, "BHD": 0.47, "INR": 110, "CAD": 0}),
    "winter": dict(baseline, now="2026-10-26T12:00:00Z", zone="Europe/London",
                   rates={"GBP": 0.75, "EUR": 1, "IDR": 18054, "CAD": -1}),
    "no-rates": dict(baseline, now="2026-10-15T23:30:00Z", zone="Asia/Kolkata",
                     currency="", base="", rates={}),
}
cases = Path("cases.txt").read_text().splitlines()
fields = {"expression", "copyText", "display", "sourceDisplay", "targetBadge"}


def run(*command):
    rows = subprocess.check_output([*command, *cases], text=True).splitlines()
    if len(rows) != len(cases):
        raise SystemExit(f"{command[0]} returned {len(rows)} rows for {len(cases)} cases")
    results = [json.loads(row) for row in rows]
    for result in results:
        if result is not None and set(result) != fields:
            raise SystemExit(f"Invalid result from {command[0]}: {result}")
    return results


with tempfile.TemporaryDirectory() as tmp:
    swift = Path(tmp) / "swift-calc"
    port = Path(tmp) / "blood-calc"
    source = Path(tmp) / "input.json"
    resolved = Path(tmp) / "resolved.json"
    subprocess.run(["swiftc", "-swift-version", "6", "main.swift",
                    *sorted((feature / "Models").glob("*.swift")),
                    *sorted((feature / "Services").glob("Calculator*.swift")),
                    "-o", swift], check=True)
    subprocess.run([blood, "build", "-o", port], check=True)
    failures = 0
    for name, context in contexts.items():
        source.write_text(json.dumps(context))
        expected = run(swift, source, resolved)
        actual = run(port, "--context", resolved, "--json")
        mismatches = 0
        for case, a, b in zip(cases, expected, actual):
            if a == b:
                continue
            mismatches += 1
            if a is None or b is None:
                print(f"{case!r} Swift {a!r} Blood {b!r}")
            else:
                for key in sorted(fields):
                    if a[key] != b[key]:
                        print(f"{case!r} {key} Swift {a[key]!r} Blood {b[key]!r}")
        failures += mismatches
        print(f"{name} {len(cases)-mismatches}/{len(cases)} matched ({expected.count(None)} Swift rejections)")
    raise SystemExit(bool(failures))
