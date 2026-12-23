"""Compare every CalculatorResult field and nil across shared context snapshots."""
import argparse
import json
import os
from pathlib import Path
from statistics import median
import struct
import subprocess
from time import perf_counter_ns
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


# Each focused set is a subset of the verified leap-day corpus.
focused = {
    "arithmetic": ["2 + 3 * 4", "2^3^2", "123 + (25% + 10%)", "sqrt 9 + abs(-5)", "2pi", "2 / 3"],
    "quantities": ["10 km to miles", "30 °C to °F", "1 tib", "10kg + 500g", "5ft 3in to cm", "1hr30min"],
    "radix": ["255 to hex", "0o377 to hex", "0xFF to oct", "42 to bin", "-42 to hex", "0b101010"],
    "currency": ["100 USD to EUR", "$50 in GBP", "20 EUR → ¥", "500*21 in gbp in usd", "1 CAD", "£(2 + 3) * 10 → $"],
    "zones": ["10:00 BST in EST", "10:00 EAT in IST", "10:00 NST in GMT", "12:00 PST", "1:00 pm in PDT", "9am GMT -> PDT"],
    "dates": ["1 day from now", "2 weeks ago", "1 month from now", "1 jan 2026 - 2025-01-01", "2024-02-28 + 1 day", "now - 1 aug 2025"],
    "rejections": ["123", "notes", "2 +", "1 / 0", "1 kg + 1 m", "10:00 XYZ in GMT"],
}


def benchmark(label, inputs, results, commands, reverse):
    # Verify each timed batch against the UTF-8 lengths from the parity run.
    checksum = sum(1 if results[s] is None else
                   sum(len((v or "").encode()) for v in results[s].values()) for s in inputs)
    mode = "--benchmark"
    if label == "parser":
        mode = "--arithmetic-only"
        # The top 16 bits survive decimal rounding on these six inputs.
        checksum = sum(int.from_bytes(struct.pack(">d", float(results[s]["copyText"]))[:2], "big")
                       for s in inputs)
    stats = {}
    for engine in sorted(commands, reverse=reverse):
        start = perf_counter_ns()
        rows = subprocess.check_output([*commands[engine], mode, *inputs], text=True)
        wall_ns = perf_counter_ns() - start
        timed_ns = 0
        samples = []
        for row in rows.splitlines():
            elapsed, passes, total = map(int, row.split())
            if passes < 1 or elapsed < 1 or total != checksum * passes:
                raise SystemExit(f"Invalid sample for {label} {engine}: {row}")
            timed_ns += elapsed
            samples.append(elapsed / (passes * len(inputs) * 1000))
        if timed_ns > wall_ns:
            raise SystemExit(f"Timed samples exceed process wall time for {engine}")
        if len(samples) != 9:
            raise SystemExit(f"Missing samples for {label} {engine}")
        stats[engine] = median(samples)
        print(f"  {label:12} {engine:5} {median(samples):9.3f} µs/input "
              f"[{min(samples):.3f}, {max(samples):.3f}]  {passes} passes/sample")
    print(f"  {label:12} Swift/Blood {stats['Swift'] / stats['Blood']:.2f}x", flush=True)
    return stats


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--benchmark", action="store_true", help="time optimized engines after parity checks")
args = parser.parse_args()

with tempfile.TemporaryDirectory() as tmp:
    swift = Path(tmp) / "swift-calc"
    port = Path(tmp) / "blood-calc"
    subprocess.run(["swiftc", "-swift-version", "6", "-O", "-whole-module-optimization", "main.swift",
                    *sorted((feature / "Models").glob("*.swift")),
                    *sorted((feature / "Services").glob("Calculator*.swift")),
                    "-o", swift], check=True)
    subprocess.run([blood, "build", "--release", "-o", port], check=True)
    failures = 0
    workloads = []
    for name, context in contexts.items():
        source = Path(tmp) / f"{name}.json"
        resolved = Path(tmp) / f"{name}-resolved.json"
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
        commands = {"Swift": [swift, source, resolved], "Blood": [port, "--context", resolved]}
        workloads.append((name, cases, dict(zip(cases, expected)), commands))
    if failures:
        raise SystemExit(1)
    if args.benchmark:
        print("Median of nine batch means [min, max]", flush=True)
        mixed = [benchmark(*work, i % 2) for i, work in enumerate(workloads)]
        for engine in ("Swift", "Blood"):
            print(f"{engine} mean of context medians: {sum(m[engine] for m in mixed)/len(mixed):.3f} µs/input")
        _, _, results, commands = workloads[0]
        for i, (name, inputs) in enumerate(focused.items()):
            benchmark(name, inputs, results, commands, i % 2)
        benchmark("parser", focused["arithmetic"], results, commands, True)
