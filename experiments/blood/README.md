# Calculator in Blood

## Try it in the launcher

Use Apple Silicon macOS, Xcode and Blood 0.0.20 at `~/.blood/bin/blood`.
From the repository root, quit any running copy of Conjuror (Dev) and run
`make blood-run`. The experimental build shares settings and hotkeys with the
ordinary development app. Currency requests still use Conjuror’s existing
opt-in rate store. No query is sent to another process or service by the bridge.

- `make blood-build` builds a separate Debug app in `.derivedData/blood`.
- `make blood-run` launches that app with `--blood-calculator`. Launching the
  same app without the flag selects Swift. No preference is saved.
- `make blood-test` runs the app suite with native integration tests.
- `make build`, `make test` and normal archives have no Blood dependency.
  A missing compiler prevents rebuilding the experimental app only.

Try `5ft 3in to cm`, `255 to hex` or `9am GMT -> PDT`. The launcher uses
the same selection and copy behaviour with both engines. The experimental
backend accepts English locales with Latin digits, a decimal point and
comma grouping. Other locales use Swift. Calendar results use Swift outside
en_US_POSIX, as do clock conversions near local offset changes. Queries over
4,096 UTF-8 bytes and Blood rejections go to Swift. A reported native error or
invalid snapshot disables Blood for that launcher instance. Native code runs
in-process, so this cannot recover from a process crash. A successful result
is not double-checked against Swift at runtime.

The main actor owns the session. The launcher refreshes the clock on the next
query after a second changes. It rebuilds the snapshot when rates, local zone,
offset, abbreviation or UTC hour change. System abbreviation offsets in other
zones can therefore lag by up to an hour. Restart after changing locale.
See [native bridge verification](native/README.md) for the standalone benchmark.

## Run from the repository root

```sh
cd experiments/blood
export PATH="$HOME/.blood/bin:$PATH"
blood run -- '123 + (25% + 10%)' '5ft 3in to cm' '255 to hex' '1/0'
blood run -- --context context.json --json '10:00 EAT in IST' '2024-02-28 + 1 day'
blood test
blood test --release
blood lint
python3 compare.py
```

The first example prints `166.05`, `160.02 cm`, `0xFF` and `nil` on separate
lines. With `--json`, each argument produces a complete result object or JSON
`null`. Pass `--context PATH` before `--json`. A missing or invalid context
file exits with status 2.

## Injecting data

The CLI reads `context.json` in its working directory by default. Copy that
file to try another snapshot. The Blood evaluator accepts a Context per call.
It does no file or network I/O during evaluation.

- `now` is an RFC 3339 instant. `offset` is the local offset in minutes east
  of UTC at that instant. `badge` labels the default destination.
- `zones` maps uppercase abbreviations to offsets in minutes. The fixed offsets
  in `zones.blood` take precedence, as in Swift. The example includes EAT,
  IST, SGT and WAT.
- `transitions` is an ascending list of local zone changes. Each entry gives
  `at` in Unix seconds and `before` and `after` in minutes east of UTC. Use
  an empty list for fixed offsets. Keep the offset and badge consistent with
  the instant when changing a snapshot.
- `currency` is the default destination. An empty string disables implicit
  currency conversion. `base` has a rate of one. Each entry in `rates` is
  the number of currency units per unit of the base. An empty base simulates
  unavailable rates. Use uppercase codes. `precision` gives the number of
  fractional digits for each currency, defaulting to two.

## Comparison with Swift

The runner needs Python 3, macOS Swift 6 with Foundation and Blood at
`~/.blood/bin/blood`. It builds both CLIs in a temporary directory. The Swift
CLI compiles the production calculator models and evaluators directly.
It also exports platform data for Blood once per batch, independently of the
expressions. Foundation resolves the optional IANA zone name, abbreviations,
local clock transitions from 1900 through 2199 and currency precision.
Parsing, evaluation and formatting run independently in each engine.

`cases.txt` contains 287 expressions including an intentional empty line.
The runner checks exact equality of `expression`, `display`, `copyText`,
`sourceDisplay` and `targetBadge`, including null values and rejection of the
whole input. A difference, missing field, wrong row count or failed process
makes the run fail. The former date and abbreviation probes are regression
cases. The local run matched all 1,148 combinations.

| Context | Local setting | Currency data | Swift rejections |
| --- | --- | --- | ---: |
| leap | Leap day 2024, GMT | USD base, GBP default | 72 |
| summer | August 2026, London | EUR base, USD default, zero CAD rate | 69 |
| winter | October 2026, London after the clock change | USD base, negative CAD rate | 76 |
| no-rates | October 2026, Kolkata across local midnight | No rates or default | 86 |

`calculator_tests.blood` pins representative results independently of Swift,
including a spring clock change, changing contexts and recursion limits.

## Remaining limits

- Formatting targets en_US_POSIX. Other locales, rounding boundaries and math
  library differences remain unverified. The lexer handles fewer Unicode
  whitespace and spelling variants than Swift. Recursion stops at depth 128.
- Date parsing covers English month names, ISO dates and relative operands.
  The Swift difference parser splits at the first hyphen, so use a named month
  on the left of a date difference. Offsets are bounded at seven billion
  seconds or 1,000 calendar units. Ambiguous or nonexistent local times and
  historical zone changes outside the supplied data may differ.
- The standalone CLI needs supplied zone and currency metadata. It has no live
  rate fetching, caching or system time-zone lookup. Keep the 42-unit registry
  and fixed zone table synchronized with production changes.
- The comparison covers the engine result contract. It does not exercise the
  application UI, internal error causes, a Swift/Blood bridge or UI latency.

## Benchmark

Run `python3 compare.py --benchmark` from this directory. It compiles Swift
with `-O -whole-module-optimization` and Blood with `--release`, then checks
all 1,148 results before timing the same binaries. Each process loads one
context, warms up with one pass and doubles the batch size until the first
sample takes at least 20 ms. The next eight samples use that batch size.
The report gives the median and range of those nine batch means in µs/input.
Engine order alternates between workloads.

The native monotonic timers cover the evaluation loop and a checksum of the
UTF-8 lengths of all five fields (one for rejection). The runner checks each
batch against the parity output. Startup, metadata preparation, argument
loading, JSON serialization and printing are outside the timers. The parser
test uses the same six arithmetic inputs as the full arithmetic test. It
only normalizes, tokenizes, parses and evaluates, consuming the high 16 bits
of each double. The focused sets in `compare.py` use the leap-day context.

Historical baseline before the Swift optimisations on Apple M5, macOS 27.2.1, Apple Swift 6.4.4 and Blood 0.0.19.
The mixed row averages four equally sized context medians. Each other row
uses six selected inputs.

| Workload | Swift µs/input | Blood µs/input |
| --- | ---: | ---: |
| Mixed | 436.150 | 0.595 |
| Arithmetic through full engine | 403.663 | 0.718 |
| Arithmetic parser and evaluator | 2.014 | 0.178 |
| Quantities | 379.196 | 0.657 |
| Radix | 289.730 | 0.368 |
| Currency | 487.951 | 0.626 |
| Time zones | 648.543 | 0.256 |
| Dates | 881.516 | 0.281 |
| Rejections | 292.889 | 0.485 |

These numbers compare two implementations on repeated test inputs. Swift
uses general Foundation services during evaluation. Blood uses narrower
parsing and formatting rules and precomputed context metadata. The measured
difference includes those design choices. The focused measurements do not
attribute time to individual Swift services. No UI, bridge, cold-start or
live rate update costs are measured.
