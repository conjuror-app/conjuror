"""Run the native calculator experiment against the current Swift checkout."""
import json
import os
from pathlib import Path
import runpy
import shutil
import statistics
import subprocess
import tempfile

here = Path(__file__).resolve().parent
root = here.parents[2]
feature = root / "Conjuror/Features/Calculator"
blood = Path.home() / ".blood/bin/blood"



def run(*args, **options):
    return subprocess.run(args, check=True, **options)


with tempfile.TemporaryDirectory() as tmp:
    for pattern in ("*.blood", "main.swift", "compare.py", "context.json", "cases.txt"):
        for path in here.parent.glob(pattern):
            if path.is_file():
                shutil.copy(path, tmp)
    os.chdir(tmp)
    run(blood, "lint")
    run(blood, "build", "calculator", "--release", "--emit", "staticlib",
        "--emit-header", "calc.h", "-o", "libcalc.a")

    # Reuse the local harness's inputs and Foundation metadata setup only.
    fixtures, marker, _ = Path("compare.py").read_text().partition("parser = argparse")
    assert marker
    Path("fixtures.py").write_text(fixtures)
    suite = runpy.run_path("fixtures.py")
    setup, marker, _ = Path("main.swift").read_text().partition("@inline(never)")
    assert marker
    Path("main.swift").write_text(setup + (here / "Benchmark.swift").read_text())
    run("swiftc", "-O", "-swift-version", "6", "-whole-module-optimization",
        "-import-objc-header", "calc.h", "main.swift", "-DBLOOD_BENCHMARK", feature / "Services/BloodBridge.swift",
        *sorted((feature / "Models").glob("*.swift")),
        *sorted((feature / "Services").glob("Calculator*.swift")), "libcalc.a", "-o", "bench")
    print("µs per call       cases     Swift      JSON    Binary   Open+close      Tick", flush=True)
    rows = []
    for name, context in suite["contexts"].items():
        Path("input.json").write_text(json.dumps(context))
        result = run("./bench", "input.json", "resolved.json", *suite["cases"],
                     stdout=subprocess.PIPE, text=True)
        count, *times = result.stdout.split()
        assert int(count) == len(suite["cases"]) and len(times) == 5
        rows.append(list(map(float, times)))
        print(f"{name:16} {count:>6} " + "".join(f"{t:10.3f}" for t in rows[-1]), flush=True)
    print("Mean                    " + "".join(f"{statistics.mean(col):10.3f}" for col in zip(*rows)))
