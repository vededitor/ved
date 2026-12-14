# File content translation

This module translates rank 366, `crates/file_content/src/file_content.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (Git blob `785611f2efcc769aaec7e5e204797a4f6e691057`). Production lines 1–491 contain 19 functions and 94 comment tokens. The source crate and translated module are GPL-3.0-or-later. `source_comments.v` preserves every exact token; explanatory comments also accompany the translated code.

## Complete assigned-file behavior

The module implements short/interrupted header reads, BOM precedence, strict UTF-8 fast-path validation, escape-byte encoding detection, binary rejection, whole-file encoding, explicit UTF-16 endianness and surrogate encoding, all 52 sorted binary signatures, logarithmic signature lookup, structured BMP/GGUF/SafeTensors recognition, bounded prefix analysis, and the complete UTF-16 plausibility heuristic. Detection consumes exactly 64 KiB per cooperative yield; decoding reads and drains bounded blocks, retries interruptions, flushes at EOF, and checks native decoder capacity and full consumption.

`DetectionTask.poll()` translates the async function into an owned, cancellable state machine. It returns `pending` exactly where the source awaits `yield_now()` after feeding a full block. The executor must reschedule the task before polling again. Short reads continue within the same poll, and EOF feeds the remaining tail with `last = true` before returning the encoding. Dropping the task cancels it and releases its detector and mutable reader lease. No hidden thread, busy-loop scheduler, or synchronous replacement of the yield is installed.

## Required native library services

`Codecs`, `EncodingDetector`, and `Decoder` are typed boundaries for the external `encoding_rs` and `chardetng` libraries. They have no success stubs. Native adapters must match those libraries' replacement/error behavior, BOM handling, default decoder BOM processing, detector feed/guess semantics, and maximum UTF-8 output capacity. `Encoding` is a scalar descriptor corresponding to the source's `&'static Encoding`; a native descriptor must identify a process-lifetime registry entry. The UTF-16 output algorithm remains implemented in this module because it is assigned-file logic.

Returned detectors and decoders are owned interface values with required `drop()` methods. Concrete implementations declare `Drop`, release native resources, and explicitly destroy captured owners. One-slot carriers allow safe moves into cleanup and exact concrete destructor dispatch. Their memory and context owners are released on normal completion, error, and cancellation. `Reader` follows `std::io::Read`: zero is EOF, short reads are permitted, errors with `interrupted_error` are retried where the source retries, and other errors propagate. Reader adapters likewise supply explicit cleanup and must not retain the temporary output buffers.

## Mutable reader ownership

Callers place a native reader in `ReaderOwner` and obtain an owned `ReaderLease['a]` with `borrow_mut()`. A decoding reader or detection task consumes that unique token. Both types retain an explicit apostrophe lifetime and borrow the same reader state and I/O position; no source is copied.

The current unmodified V compiler accepts some conflicting accesses and moves when a mutable borrow is nested in a returned lifetime-generic aggregate. A direct implementation was tested and rejected for this reason. The translated boundary therefore combines the compile-time lifetime/reference path with a retained native state lease and an atomic exclusive-borrow guard. A second lease or direct owner read fails with `reader is already mutably borrowed` while a task/adapter holds the token. Dropping the token restores access. The retained allocation prevents a dangling reader even if the compiler accepts moving or dropping the containing owner too early. It does not copy the reader, change its position, or release it while an active borrow remains. The lifetime reference is private and is never dereferenced by the task; all actual access goes through the retained allocation and guard.

The negative controls verify a local reader cannot escape through `DecodingReader`, the unique lease cannot be reused after moving into an adapter, and consumed bytes cannot be reused. The positive control consumes the adapter and then reads the original owner again. Runtime tests independently verify conflicting accesses are rejected, cancellation restores access, and the native reader plus captured context are released exactly once after the last lease. This documents the compiler limitation instead of claiming that V statically rejects every Rust borrow violation.

`ReaderState.drop` uses the standard `@[markused]` attribute to retain the concrete destructor called indirectly by generic `Arc` code in importing executables. No compiler patch or relaxed fixture flags are used.

## Buffer and string adaptations

Mutable array-slice addresses require a narrow `unsafe` block in V. Each use is confined to a synchronous helper: the source array remains live, indices are checked by slicing, its size is unchanged while the view is used, and the native contract forbids retaining the view. Addressed views avoid implicit slice cloning, which would otherwise lose mutations to the original output buffer. Native-reader interior access is also guarded by the retained state and atomic exclusive lease. These operations do not cast away the source lifetime or clone borrowed I/O state.

V UTF-8 strings require their own string storage, so `utf8.View.str()` makes an owned copy after validation instead of reusing Rust's `Vec` allocation. UTF-16 encoding uses V's Unicode rune iteration; its supplementary-plane conversion and BOM bytes are local. Both whole-file operations retain linear time and space complexity. Streaming buffers remain bounded independently of input size.

## Validation

Run the focused gate from the repository root:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch3.py --module filecontent
```

The gate uses unmodified V `5f62b5079ebf2dea05773c4f9a606dced7345d60` with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`; production adds `-no-skip-unused -shared`. It audits the pinned source, exact function map, and complete comment ledger, then builds all declarations, runs the behavior suite, and checks each negative diagnostic and positive ownership control. `Encoding` is a public scalar type suitable for the combined module link smoke test.

The focused gate passes: all 19 source functions and 94 comments, every production declaration, 21 behavior groups, three exact negative diagnostics, and one positive control. The behavior executable also passes AddressSanitizer and UndefinedBehaviorSanitizer with `ASAN_OPTIONS=detect_leaks=0`; exact native release and Weak expiry assertions remain active.
