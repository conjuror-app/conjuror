# Calculator in Blood

Local experiment with Blood 0.0.19. The CLI evaluates each argument independently
and prints one line of copy text or `nil` when the calculator should stay silent.
The app and its build do not depend on this directory.

## Run from the repository root

```sh
cd experiments/blood
export PATH="$HOME/.blood/bin:$PATH"
blood run -- '123 + (25% + 10%)' '5ft 3in to cm' '255 to hex' '1/0'
blood test
blood test --release
blood lint
python3 compare.py
```

The example prints `166.05`, `160.02 cm`, `0xFF` and `nil` on separate lines.
The comparison needs Python 3, macOS Swift 6 with Foundation and the Blood
executable at `~/.blood/bin/blood`. It builds temporary binaries using the
production Calculator services and models directly for Swift. No app target,
network request, or currency store is involved.

## What the comparison measures

The runner passes identical arguments to both executables. It compares exact
`CalculatorResult.copyText` and absence of a result. It exits nonzero on a
baseline difference, row count mismatch or process failure. It does not test
grouped display, source display, badges, UI integration or internal error causes.

- `cases.txt` contains one expression per line, including an intentional empty
  input. The corpus adapts the calculator service tests and adds boundary cases.
  The local run matched 223 of 223, including 47 Swift rejections.
- `gaps.txt` contains additional exploratory inputs. The runner prints both
  outputs for each without counting them as passing tests. Swift returned
  `365 days` for a date difference, `Feb 29, 2024` for an explicit date plus
  one day and `12:30 IST` for `10:00 EAT in IST`. Blood returned `nil` for all
  three. Move a probe into the baseline when support lands.
- `calculator_tests.blood` independently pins representative results and checks
  the recursion limit. The comparison uses live Swift output as its oracle.

Both sides use 2024-02-29 at 15:30 UTC, en_US_POSIX conventions and GBP as the
local currency. One USD buys 0.8 EUR, 0.5 GBP, 100 JPY or 1.25 CAD.
Keep the fixtures in `main.swift` and `fixtures.blood` synchronized.

## Scope and limitations

- The precedence parser tracks calculator intent and percentage state, handles
  implicit products, functions, words, Unicode operators and scientific input.
  It limits recursion to 128 levels. The byte lexer accepts a narrower set of
  whitespace and spelling variants than Swift's Character and regex APIs.
- Quantities accumulate in base units, with separate rules for temperatures
  and composite terms. `registry.blood` snapshots all 42 units, aliases, scales,
  offsets and default targets. Radix conversions check signed 64-bit bounds
  before multiplying the unsigned magnitude.
- Blood's shortest decimal and fixed precision formatters needed extra logic
  to approximate Foundation's ten significant digits and currency precision.
  Other locales, floating-point rounding boundaries and math library results
  can differ. Currency support uses the five fixture codes and common symbols.
  Fetching, caching, stale rates and the full ISO currency metadata are outside
  the experiment.
- Blood's civil date helpers support UTC offsets from now, including calendar
  months and years. The port bounds elapsed offsets at seven billion seconds
  and calendar amounts at 1,000 months or years. It omits explicit date parsing,
  date subtraction, DST and localized date conventions. `zones.blood` snapshots
  Swift's fixed offsets and uses GMT as the default. It has no equivalent here
  for Foundation's system abbreviation lookup.
- Registry and zone snapshots are independent of Swift at runtime. Recheck
  them when the production tables change. For an app integration, keep locale,
  calendar, time-zone and rate services on the Swift side until those gaps are
  resolved and the full result metadata has comparison coverage.
