# Editor Git translation provenance

This modified GPL-3.0-or-later translation covers rank90 of `top50.txt`, `crates/editor/src/git.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`.

The complete source is 3,255 lines and 116,366 bytes. Its Git blob is `e15d981553e0f44c1bfb899d8694502ee55eb6f7`; its SHA256 is `89635c7591437138076012b4d4dba579686fec7f128a076c90ddfc74c20f85c7`. The editor crate license declaration comes from `crates/editor/Cargo.toml`, Git blob `4aeb91daea2fa983ff38c281d55885e783920ff9`, SHA256 `d1933150887c22c215c7e5afc2031de89a584d4673a05dee0c42acb6aa5fe0d0`.

The port preserves 117 production function bodies and one bodyless renderer trait declaration. Production includes the suffix after the two explicit conditional test helpers. Only `diff_review_line_range` and `take_all_review_comments` are excluded. The comment ledger retains all 146 indexed comments, including documentary comments in those helpers. All 20 production macros, eight derive sites and 183 lexical closure sites are recorded; 181 closure sites are production and two belong to the excluded test helper at source lines 2892 and 2896. There are no separately indexed async blocks: asynchronous move closures remain in the closure ledger.

The exact upstream definitions of `MultiBufferDiffHunk`, multibuffer/text anchors, Lamport clock extrema and blame revision helpers were fetched at the same pin and verified against Git blob hashes. Their paths, byte sizes and SHA256 hashes are recorded in `editor_git_upstream.json`. The source inventory uses all four explicit options: production suffixes, const functions, enclosing test configuration and qualified functions.

## Layout

- `editorgit/hunks.v` preserves selection, matching, consecutive buffer grouping, navigation, stage/unstage capability decisions, restore transactions and snapshot hunk projections.
- `editorgit/reviews.v` preserves review comments, overlays, inline editor lifecycle and dragging.
- `editorgit/blame.v` preserves blame guards, subscriptions, popovers, revision actions and timer setup.
- `editorgit/tasks.v` implements save-before-stage, permalink handling and concurrent display-diff joins as resumable owned tasks.
- `editorgit/render.v` builds complete typed owning UI trees and dispatches source callbacks.
- `editorgit/ownership.v` contains actual `sync.arc` ownership, original-allocation weak references and callback-context retention.
- `editorgit/derived.v` implements source Clone, active-payload equality and Debug composition.
- `editorgit/source_comments.v` preserves the exact indexed source comments.

The module compiles independently with typed adapters for missing editor, GPUI, project, multibuffer, Git and platform leaves. It does not constitute an integrated running Zed editor. The adapter contract and measurable representation costs are documented in `editor_git_adapters.md`.

## Reproduction

From the repository root, with the pinned ownership compiler available:

```sh
mkdir -p build/editor_git build/tmp
export TMPDIR="$PWD/build/tmp"
python3 scripts/record_editor_git_translation.py ../upstream/crates/editor/src/git.rs
../v/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -no-skip-unused -shared -path "$PWD|@vlib|@vmodules" \
  -o build/editor_git/libeditorgit.so editorgit
V_COMPILER=../v/v_ownership scripts/test_editor_git.sh
V_COMPILER=../v/v_ownership scripts/check_editor_git_ownership.sh
V_COMPILER=../v/v_ownership scripts/sanitize_ranks_88_90_92.sh editorgit
```

The compiler source pin is `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`. The ownership compiler binary SHA256 is `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`; the authoritative `doc/ownership.md` SHA256 is `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. No compiler or generated C was modified.
