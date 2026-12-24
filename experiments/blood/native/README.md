# Swift calling Blood in-process

Run from the repository root on Apple Silicon macOS with Xcode Swift 6, Python 3 and Blood 0.0.20 installed under ~/.blood/bin.

    python3 experiments/blood/native/run.py

The runner copies the local Blood sources and fixture harness into a temporary directory. It builds a static archive and C header and links them into a Swift executable with the same Swift bridge used by the experimental app. Each context gets a separate process. Individual calls run in-process. This measures the bridge directly without launcher fallback, context refresh policy, or UI work.

## Boundary

- Register one thread for the session and release all handles before leaving it. The opaque handle owns a Blood context in a thread-local box. Calls take and restore the box, so the handle must stay on one thread with no concurrent or reentrant use.
- Open from trusted Foundation-generated JSON. The snapshot includes currency rates and precision, zone abbreviations, offsets and transitions. Replace the session on zone, abbreviation, offset, default currency or rate changes. Swift must detect these changes. Clock updates alone use calc_tick with whole Unix seconds within Blood's signed nanosecond range. No automatic refresh is scheduled.
- Swift borrows UTF-8 input for one call and owns a reusable output buffer. Zero means rejection, a negative size signals invalid input, and a positive size gives the bytes required. When the buffer is short, Swift resizes and repeats the evaluation. The wrapper checks runtime trap codes separately. A trap is fatal to the session in this prototype.
- Binary mode transmits expression, display, copyText, sourceDisplay and targetBadge in order. Each UTF-8 field starts with a little-endian UInt64 byte count plus one. Zero means absent. The alternative JSON path uses the same evaluator, handle and output buffer.

## Verification and timing

Both modes check every field and nil against Swift for 287 expressions in four contexts. Additional probes reject an incomplete snapshot, advance and reset the clock, and exercise long input and buffer reuse. The benchmark consumes all fields and checks the checksum on each batch. It measures the median of nine warmed batches per context with at least 20 ms of initial work, then averages those medians. Swift input handling, the C call, Blood evaluation, output serialization and Swift result construction are included. Open+close measures handle setup and teardown using already encoded metadata. Tick measures a separate clock update. Metadata preparation, process startup and UI work are excluded.

Local run against 7387fa3 with Blood 0.0.20, µs/call.

| Context | Swift | JSON | Binary | Open+close | Tick |
|---|---:|---:|---:|---:|---:|
| Leap |10.517|1.941|0.951|1.624|0.168|
| Summer |11.528|1.958|0.969|21.336|0.165|
| Winter |11.863|1.957|0.973|12.171|0.167|
| No rates |9.935|1.894|0.939|1.708|0.166|

The binary implementation averaged 0.958 µs versus Swift's 10.961 µs. These results depend on reusing the snapshot and the narrower Blood semantics. The fixture suite uses en_US_POSIX. The figures exclude launcher work and do not establish full locale or DST parity. See the [launcher instructions](../README.md) for the app integration and fallback policy.
