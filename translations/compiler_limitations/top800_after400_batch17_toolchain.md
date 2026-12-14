# Batch 17 compiler provenance

This batch uses the latest unmodified upstream V source fetched for this run,
with integrated ownership checking enabled. These identifiers describe the
validated run; future translation work must refresh upstream as required by
`AGENTS.md`.

| Item | Recorded identity |
| --- | --- |
| Version | `V 0.5.3 62aae15` |
| Upstream source revision | `62aae152803a97022b02aac7528ad01ff333ccbe` |
| Compiler | `build/toolchain/v/v` |
| Ownership checker | `integrated` |
| Embedded source revision | `62aae15` |
| Bootstrap revision | `ccf8a58f0bcd6d889391ca1b275d7c1aad5999b1` |
| Compiler SHA-256 | `7009102439fd126d0b8432bdc50aa6591f1394d4a8d1f8d8155c65e08d29d0e6` |
| Upstream modified | `false` |

The managed refresh used the repository's `scripts/update_v.sh`. The module
validator checks the actual compiler's embedded revision, verifies its production
build requirement, checks the tracked compiler source and index are unmodified,
and verifies the executable hash before and after execution. The aggregate
collector additionally requires every module receipt to identify the same
compiler and normalized environment. Neither compiler source nor ownership
checking was changed to make a translation compile.

## Translation gate

All production declarations are compiled, including otherwise-unused declarations:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none
-no-parallel -W -no-skip-unused
```

Each behavior suite and imported positive control runs normally and with address
and undefined-behavior sanitizers. Negative fixtures must fail at the marked
line with the expected ownership diagnostic. Sanitizer leak detection is off;
this does not establish exhaustive leak freedom. Native release counters,
Arc/Weak expiry, cancellation and borrow/move regressions cover concrete
resource lifetimes in the translated modules.

The combined example uses the same flags plus `-parallel-cc`, with `VJOBS=1`.
That splits generated C into upstream-managed translation units while limiting
native compiler memory consumption. It is freshly compiled and executed in both
normal and sanitized configurations after module/dependency fingerprint checks.

Current ownership documentation for this exact revision:
[doc/ownership.md](https://github.com/vlang/v/blob/62aae152803a97022b02aac7528ad01ff333ccbe/doc/ownership.md).
