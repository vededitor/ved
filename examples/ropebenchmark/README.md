# Rope benchmarks

From the repository root, build with the managed ownership compiler and its default garbage collector.

```sh
build/toolchain/v/v -ownership -cc clang -cflags -O3 -o build/ropebench examples/ropebenchmark
build/ropebench
build/ropebench point_to_offset/4096 3
SIMPLE_TEXT=1 build/ropebench chars
```

The default run measures eight operations at 4 KiB and 64 KiB once each. The optional arguments select a name prefix and iteration count. Any nonempty `SIMPLE_TEXT` selects lowercase ASCII and newlines. Seed 9999 is reset for each case. Throughput uses the source benchmark's nominal byte count per iteration, including for repeated pushes. Timings exclude input generation and report a mean without Criterion's statistical sampling.

Keep garbage collection enabled for the full suite. One optimized run on macOS peaked at about 23 MB with the default collector and 16 GB with `-gc none`.

The two stress cases are opt-in. Each performs 100,000 appends of 128 bytes. The current V rope rebuilds its chunk sequence on every append, so these can take much longer than the standard cases.

```sh
build/ropebench "append many/small to large"
build/ropebench "append many/large to small"
```
