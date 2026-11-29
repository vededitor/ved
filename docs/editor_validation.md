# Rank 12: editor core validation

Date: **2026-11-29**. No tests were written, ported, or run for this work.

## Source and coverage

| Item | Recorded result |
| --- | --- |
| Upstream repository | `https://github.com/zed-industries/zed` |
| Pinned revision | `1ee5d079e0c70319134f3579db345be210b808bb` |
| Clone depth | 1 |
| Ranking | 12 in the existing `top50.txt` |
| Rust file | `crates/editor/src/editor.rs` |
| Source size | 495,956 bytes; 13,476 lines |
| Source SHA-256 | `7cd155fec327867a487ee795c4d6f40b3c97b5d4c9872c80fa79d8200aedd9ce` |
| Production function bodies | 491 |
| Trait declarations | 26 |
| Excluded test-only helpers | 6, plus inline tooltip test instrumentation |
| Source comments | All 349 preserved with source-line markers |
| Constructor fields | All 208 mapped in `editor_constructor_fields.json` |
| V module | `editorcore`, 38 source files |

The source map distinguishes function bodies, trait declarations and excluded
test helpers. The source inventory was regenerated against the pinned Rust file.
The declaration checker found no missing symbols, and every comment matched its
indexed V ledger. The repository-wide declaration/comment inventory passed for
all eleven translated source files. These are static source checks, not behavior
tests.

## Ownership compiler

V is pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`
(`V 0.5.2 7fc0a72`). The explicit ownership compiler uses the already recorded
`scripts/toolchain/v-prealloc-map-rehash.patch`; no additional compiler changes
were made for this port.

- Patch SHA-256: `fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.
- Compiler binary SHA-256: `26551fe81c5ca47b971a8530c63f34ff5b3e1aabfde1aa30ec41f7c33cdd396b`.
- Required target flags: `-ownership -enable-globals`.
- Full builds also use `-nocache -no-parallel` for the pinned compiler's recorded
  cache and ownership-helper-generation limitations.

The compiler patch changes its runtime map allocation, not its ownership checks.
See `docs/toolchain.json` and the README bootstrap instructions for reproduction.

## Native builds and example execution

The following production builds completed with exit status **0** using the
pinned ownership compiler:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -check -shared editorcore

"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -shared -o build/libeditorcore.so editorcore

"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -o build/zed_acp_thread .

./build/zed_acp_thread
```

The shared-library build checks native code generation for the whole new module,
including functions unused by the example. The combined executable includes all
ten modules and ran with exit status **0**. Its new editor-core output was:

```text
Settings catalogue: 15 pages; language pages: 2
Editor core: 3 lines; selections: 1; rendered editor: 1
```

The existing transcript, conversation, ThreadView, workspace, LSP, Git panel,
AgentPanel, editor element and Git store examples also completed. The new editor
render method returns the existing `editorelement.EditorElement`.

No test runners or test binaries were invoked. Compiler notices about unused
parameters/functions remain non-fatal. A successful build and example run do not
establish behavior equivalence with the native Rust application.

## Review corrections

Source review and ownership compilation corrected retained-value moves and
mutable map projections; stable ordering for inserts at the same offset; undo
restoration of excerpt/buffer snapshots; UTF-16 conversion; right-biased UTF-8
clipping; wrapped-row relative numbering; same-line and half-open fold detection;
completion-label fade composition; effective read-only prompt appearance; and
typed buffer-event payload preservation.

External GPUI, MultiBuffer/CRDT, syntax, project, debugger, database and operating
system services remain explicit adapter contracts. Their request/completion and
snapshot requirements are documented in `editor_adapters.md`.

## Concurrent work and ranking

Before integration, this checkout was fast-forwarded to
`d40a23a1100a0acbdbf01d10ddba9f97965ae6bb`, preserving the independently published
rank-9 Git store translation. The final combined build includes that module.
Rank 11 remains outside this checkout's translation scope.

`top50.txt` was retained unchanged, including its existing 100 ranked entries.
Its SHA-256 is `ee7ed9b68d196440d0c145301b0738acd1043d65781b1075c7260b0a7b6d9a5f`.
