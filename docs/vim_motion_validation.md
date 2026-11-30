# Rank 46 validation

Source: `crates/vim/src/motion.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, SHA-256
`0e9e9d9f739fdc5652d69b7e418b46d79cd91e42edda2a5b1c4edba1b5020356`.

Compiler: unmodified V commit
`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, built with its ownership-enabled
compiler. The positive builds use `-ownership -enable-globals -nocache
-no-parallel`; no normal-mode fallback or ownership-suppression attribute is
used.

## Source coverage

- 72 of 72 production functions map to executable V declarations; method
  mappings also include their module-level implementation helpers.
- 149 of 149 production comments remain in the exact indexed ledger.
- All eight macro invocations and 55 action registration callbacks are mapped.
- Inline `mod test`, lines 3399–5689, is excluded under `top50.txt`'s scope.
- Unicode tables reproduce Rust 1.100.0 / Unicode 18.0.0 properties.

`python3 scripts/record_vim_motion_translation.py /path/to/motion.rs`
verifies the pinned source hash before reproducing the inventories and ledger.
The shared translation checker verifies every mapped V declaration and every
comment marker independently of the recording script.

## Compile and behavior

`V_COMPILER=/path/to/v bash scripts/test_vimmotion.sh` compiles and runs both
the focused regression executable and `examples/vimmotion` in ownership mode.
Both succeeded. The example reports the actual subword and paragraph targets.

The eight focused regression groups cover Unicode byte boundaries and
subwords, position-scoped classifiers retained across language boundaries,
word ends, sentence/paragraph/whitespace edges, find/repeat/reverse/sneak,
owned recursive clones, nested preprocessor directives, bracket fallback,
comment delimiters, syntax ordering, indentation, window margins, vertical
inlay re-clipping, operator range rules, all action registrations, operator
routing/count consumption and missing-adapter errors. A test-only Arc lease
also verifies forwarded method-scope cleanup on successful and unsuccessful
recursive motion calls, with exact reference counts and one final release.

## Ownership gates

`V_COMPILER=/path/to/v python3 scripts/check_vimmotion_ownership.py` checks
public API use-after-move for both `Motion` and `DisplaySnapshot`, rejects
moving a borrowed snapshot and reuse after the consuming `Vim.motion` and
`Vim.search_motion` APIs, and accepts scoped read borrows plus an explicit
independent motion clone. Diagnostics must originate on the intended fixture
line; unrelated compilation failures do not count as passing.

The generated `vim_motion_ownership_validation.json` records the compiler
hash, flags, exact diagnostics and per-case outcomes after successful gates.

## Method cleanup lowering

The pinned compiler uses mismatched qualification keys for ownership cleanup
in non-main-module methods. An isolated Arc clone made inside such a method
remained retained after the method returned; the identical free-function body
released its clone correctly. All 43 remaining production methods therefore delegate to
ordinary module functions. The owning classifier accessor is exported as the
free `classifier_at(&snapshot, point)` function to preserve caller-side return
ownership as well. The APIs retain the original `&`, `mut`, and owned
argument semantics; no compiler patch, explicit release in production code,
or ownership suppression is used. The source recorder checks that every
production method has a mapped implementation helper.

`vim_motion_compiler_limitations.md` preserves the reproduction, expected and
observed counts, and the distinction between this supported lowering and the
compiler behavior it avoids.

## Limits

The checks validate this module's compiled source-local algorithms and
ownership boundaries. Native GUI/editor behavior, folding/font projection,
syntax capture production and sibling normal/visual/Helix operations require
the typed adapters documented in `vim_motion_adapters.md`. These focused
checks do not claim equivalence to Zed's entire application or execute the
excluded upstream integration tests.
