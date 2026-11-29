# Zeta prompt translation validation

Rank 34 is implemented in `zetaprompt/`. The source is
`crates/zeta_prompt/src/zeta_prompt.rs` from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Production coverage

The fresh pinned-source inventory and V symbol checker pass:

| Record | Verified coverage |
| --- | --- |
| Production function map | 104 of 104 entries |
| Exact original production comments | 284 of 284 comments |
| Production source sections | 1–3149, 4038–4663, 5316–5521 |
| Production lines in those sections | 3,981 |
| Source SHA-256 | `deb2461275eabe5050bb398ccce030abef536e449dd590b7e38ecc74b134b537` |

The production suffixes after the embedded Hashline and variable-edit test
modules are included. Rust test modules are excluded as requested by `top50.txt`.
`zeta_prompt_translation_map.json` maps every production function to its V
implementation. `zeta_prompt_comment_preservation.json` maps every exact source
comment to its retained V marker in `source_comments.v`; the working modules also
have adapted explanations beside the logic. No source-local production algorithm
uses a placeholder.

Recheck the records against the downloaded source:

```sh
python3 scripts/check_zetaprompt.py --source /path/to/pinned/zeta_prompt.rs
```

## Final runtime and library validation

Both runners completed successfully using the final `v_ownership_serial`, based
on V commit `947109a59b33200ab5e6e1c9f9a9eebba63628be` with the integrated
compiler patches for this batch. The verified compiler SHA-256 is
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
The exact source-file hashes and results are recorded in
`zeta_prompt_validation.json`; all 16 V source/test files remained unchanged
during these final runs.

| Suite | Functions | Native ownership build/run | AddressSanitizer build/run |
| --- | ---: | --- | --- |
| `core_test.v` | 14 | Passed | Passed |
| `edits_test.v` | 11 | Passed | Passed |
| `adapters_test.v` | 6 | Passed | Passed |
| Total | 31 | 31 passed | 31 passed |

The independent shared-library build also passed:

```sh
v_ownership_serial -ownership -enable-globals -nocache -no-parallel \
    -shared -o build/libzetaprompt.so zetaprompt
```

The checks exercise format names and ambiguity; the Rust lowercase expansion of
capital dotted I; UTF-8 clipping and byte-column cursor positions; whole-line
token budgets; prefill newline runs; history recency; related-context ordering;
diagnostic distance/limits; Arc clone identity and final strong-owner release;
resolved borrowed views; Zeta1 cleanup; Hashline endpoint/checksum validation,
Unicode whitespace and numeric signs; variable-edit context ambiguity and
multiple-hunk round trips; and typed adapter dispatch/failure propagation.
Hashed-context tests verify that the cursor snippet is required, oversized
optional candidates are skipped, and budgets remain enforced.

All native tests use `-ownership -enable-globals -nocache -no-parallel`.
AddressSanitizer adds `-gc none`, GCC, `-fsanitize=address`, frame pointers and
debug information. Both runners treat memory-error text and duplicate-free
warnings as failures even when the executable exits with status zero. These
completed runs had no such warnings. Leak detection is not claimed: the ASAN
run uses `detect_leaks=0:halt_on_error=1`; V standard-library values can remain
GC-managed with `-gc none`. The Arc lifetime regression separately verifies
that the last strong owner releases its payload.

## Ownership rejection gate

`scripts/check_zetaprompt_ownership.py` requires six invalid programs to be
rejected: moved shared-text owner, moved prompt input, escaping direct Arc borrow,
escaping resolved-region borrow, escaping parsed-command source, and escaping
clamped text. The latest report is `zeta_prompt_ownership_validation.json`.
All **6 of 6** invalid programs were rejected by the final compiler with the
expected ownership diagnostic and no unrelated module errors. This includes the
resolved-region borrow through the Arc-backed prompt input and the borrowed
source retained by parsed commands. The shared compiler fixes preserve this
provenance through returned aggregate fields and Result/Option wrappers. The
public APIs retain their source lifetimes and return borrowed views.

The ownership report records the same final compiler basename and SHA-256 as
the native, sanitizer, and library builds. No invalid fixture was executed.

## Dependency and platform boundaries

Seventeen typed callbacks represent algorithms in the four separate sibling
modules `excerpt_ranges`, `multi_region`, `hashed_regions`, and `udiff`. Their
defaults return explicit missing-adapter errors. The prompt orchestration,
budgeting, Hashline/variable-edit algorithms, legacy formats, and Zeta1 logic in
this source file are implemented. `zeta_prompt_adapters.md` gives the full callback
contracts and ownership mapping.

Native path-component handling currently follows POSIX semantics, matching the
validated Linux target. Windows drive/UNC/backslash adaptation remains a host
integration responsibility. `example_summary()` constructs a real Seed prompt
for the combined application.
