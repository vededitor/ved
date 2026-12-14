# Multi-region marker translation

The pinned Rust production section (lines 1–1059, rank 220) is translated in full. This module has no missing external functions or native integration placeholders. Inline Rust tests are excluded from source coverage; focused V regressions exercise the translated production algorithms.

## Ownership and representation

Rust `&str` and `&[usize]` become borrowed `&string` and `&[]int`; mutable string output is an exclusive `mut strings.Builder`. String and array results move to callers. Ordinary V string slices own copied bytes, so a returned parse/encode result remains valid when the input goes out of scope. Typed `BoundaryResolver['a]` borrows the offsets only during application. `TagStyle` holds scalar captures by value. Parser function pointers capture no owners.

String/array indices use V's native `int` storage limits. Proportional boundary mapping uses a native unsigned `uint` intermediate, matching Rust `usize`: a valid product may exceed the signed index range before division brings the result back within it. Marker numbers use unsigned/signed 64-bit parsing, with the source's strict integer validation, relative negative zero, and absolute unsigned-to-signed conversion. Text is expected to be valid UTF-8, as required by Rust `str`; slice boundary assertions retain the source contract. Unicode whitespace and UTF-8 boundary flooring are explicit implementations.

## Preserved behavior

Blank-line splits, bounded hard-cap nudges, V0316/V0317, V0318 and V0618 block sizes, V0327 token-budget growth and marker trimming all retain their source branches. Legacy markers normalize one final newline, while versioned marker application preserves exact bytes. Equal outer versioned tags represent no edits before bounds checking. Nonmonotonic absolute sequences warn and continue best-effort parsing. Encoding maps interior boundaries using unchanged prefixes/suffixes, snaps to line boundaries, retains cursor-anchor conventions, and expands zero-width versioned edit spans at marker boundaries.

## Verification

Run `V_COMPILER=build/toolchain/v/v python3 scripts/validate_top400_batch3.py --module multiregion`. The validator audits all 41 production functions and 58 comment tokens, compiles every declaration with `-ownership`, executes behavioral tests, and requires ownership errors plus positive controls. Compiler source is unmodified upstream V 0.5.2 at `5f62b5079ebf2dea05773c4f9a606dced7345d60`.

## Compiler inference boundary

The current upstream ownership checker does not infer ownership uniformly through field-derived or forwarded string returns. Internal owning records retain builders and intermediate strings, and public producer returns explicitly cast to string before `to_owned()`. Scalar vectors acquire ownership explicitly with `clone()`. These source-level adaptations keep ownership checking active and make both returned-string and returned-array move/reuse fixtures fail with the expected real diagnostics. The focused gate includes 10 behavior groups, including an allocation-free large-coordinate regression, 2 negative fixtures and 1 positive control.
