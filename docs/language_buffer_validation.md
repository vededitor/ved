# Language buffer validation

All final gates ran against unchanged module and test bytes with compiler SHA-256
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`. Exact source, script and log hashes are in
`language_buffer_validation.json`.

| Gate | Result |
| --- | --- |
| Native behavior | 30 tests passed across 3 files. |
| AddressSanitizer | The same 30 tests passed with GCC, `-gc none` and `detect_leaks=0:halt_on_error=1`. |
| Public ownership | 12 invalid programs rejected; every error matched its expected fixture filename, line and ownership category. |
| Public valid consumer | 1 program compiled and ran, including owning results read after their original cursor and snapshot dropped. |
| Whole module shared build | `-ownership -enable-globals -nocache -no-parallel -shared` passed. |

The shared artifact was 513,976 bytes with SHA-256
`c5dc641407e78bd9b415a6ec8e6ad73e7bef8d01512fd6f12c8e6fbf01c97a64`. This is a module build, not a complete graphical application.

## Coverage

The 20 behavior tests cover UTF-8 coordinates; word, delimiter and case rules;
chunk bitmaps, highlight stacks and diagnostic severity; edit coalescing and
transactions; whitespace and diff workers; conflict filtering; collaboration
metadata; diagnostics and groups; parse/reload cancellation and completion;
retained snapshots; previews; outlines and queries; syntax indentation; live
registry changes during parsing; partial parse progress; and owned iterator
results. The eight helper tests include exhaustive Rust Unicode classification
and lowercase checks. The two TextView tests cover clipped UTF-8 ranges, byte
reads and explicit copies that outlive their source.

Resource tests assert exact final release/cancellation counts and Arc counts
after cursor and original snapshot destruction. The public ownership report
contains actual diagnostics and fixture hashes. A missing adapter or unrelated
compilation error cannot satisfy a negative ownership case.

## Limits

The fixtures provide only the native contracts they exercise. They do not
implement Zed's production CRDT, parser, file system or graphical executor.
Typed placeholders and the borrowing/owning result distinction are documented
in `language_buffer_adapters.md`. Exact source comments and function locations
are separate audit artifacts maintained by `scripts/audit_languagebuffer.py`.

Known compiler limitations, including the unresolved chained call-result
projection gap, are documented in `language_buffer_compiler_limitations.md`.

Leak detection is disabled in ASAN. Explicit resource counts supplement its
memory-error checks; this is not a global leak-freedom claim. Neither the
excluded Rust tests nor a complete editor application was run.
