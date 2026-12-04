# Reordered patches (top400 rank 302)

The source is `crates/edit_prediction_cli/src/reorder_patch.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`.

All 22 production functions are implemented, including unified-diff parsing, header rendering, edit selection and application, normalization, reordered groups, index remapping and edit locations. The enum is represented by `PatchLine.kind` and its owned payload. Ordered integer sets are sorted, duplicate-free arrays; negative lookup indexes retain the source behavior. Array sizes and offsets use V's native `int` indexing domain.

`Patch`, `Hunk`, `PatchLine`, and `EditLocation` are owners with explicit deep `IClone` support. Query receivers and borrowed strings use references. Extracting two patches explicitly clones the source into independent owners; mutation never aliases the input. Taking a returned edit location copies the selected owned record before the temporary location array is destroyed. There are no missing module adapters in this self-contained source.

The source comment ledger preserves each production comment with its source location. The Rust example in the ledger documents provenance; the executable V translation of that workflow is exercised in `patch_test.v`.

Validation command: `TMPDIR="$PWD/build/tmp" build/toolchain/v/v -ownership -no-skip-unused reorderpatch/patch_test.v`.

Validated with unmodified V 0.5.2 at `10f53cd38904cc5eb2ff11ca76832c90cccb1443`: all ten behavioral groups and every declaration compile/run with `-ownership -no-skip-unused -cc gcc -gc none`. Parsing keeps independent header/hunk locals and explicitly clones each completed hunk before resetting its accumulator. This preserves value independence on the current ownership compiler.

Unicode White_Space is handled explicitly for Rust trim, trim_end and split_whitespace behavior; NBSP and EM SPACE header/order regressions pass. The Rust-specific helper does not use V ASCII-only fields/trim_space.
