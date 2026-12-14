# Twelfth ten-file ownership batch within ranks 1–300

**Completed, validated and published.** Ten previously untranslated primary
Rust sources now have V implementations using `-ownership`. Complete maps cover
**1150 production functions and declarations**, **791 original
production comment tokens**, and **18,001 production-section lines**.

Rust revision: `1ee5d079e0c70319134f3579db345be210b808bb`.
Selection baseline: `115fd496c8e34b17681179cb7395b31406d89f89`.
Source publication: [`6d2c9736b461`](https://github.com/vlang/zed.v/commit/6d2c9736b46170179aac10d8222a3612f21c5678).

| Rank | Rust source | V module | Functions/declarations | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 101 | `crates/lsp/src/lsp.rs` | [lspcore](../lspcore) | 70 | 109 | 24 | 2 |
| 119 | `crates/gpui_linux/src/linux/wayland/window.rs` | [waylandwindow](../waylandwindow) | 145 | 115 | 25 | 2 |
| 134 | `crates/language/src/language.rs` | [languagecore](../languagecore) | 151 | 104 | 24 | 2 |
| 213 | `crates/fs/src/fake_git_repo.rs` | [fakegitrepo](../fakegitrepo) | 75 | 41 | 16 | 2 |
| 216 | `crates/project/src/worktree_store.rs` | [worktreestore](../worktreestore) | 72 | 67 | 22 | 2 |
| 217 | `crates/workspace/src/item.rs` | [workspaceitem](../workspaceitem) | 213 | 50 | 12 | 2 |
| 218 | `crates/gpui_platform/benches/randomized_element_tree.rs` | [randomizedelementtreebench](../randomizedelementtreebench) | 78 | 174 | 16 | 2 |
| 222 | `crates/gpui_windows/src/window.rs` | [windowswindow](../windowswindow) | 90 | 83 | 15 | 2 |
| 223 | `crates/agent_servers/src/acp.rs` | [agentserveracp](../agentserveracp) | 56 | 43 | 22 | 2 |
| 243 | `crates/project/src/debugger/dap_command.rs` | [dapcommand](../dapcommand) | 200 | 5 | 20 | 2 |

All ten selected ranks are at most 300. Ranks 219, 226, 236 and 250 were excluded
because implementations already exist. The coverage audit does not count those
four while their maps have unresolved target paths or lack explicit completion
evidence. Rank 223 completes the old unimplemented batch9 reservation; rank 101
had only a historical README note, with no primary
implementation or active manifest reservation. Both sources were absent from
the baseline's accepted completed set. The exact source inventory verifies each
pinned Git blob, byte count, ranking entry, complete production ranges,
receiver-qualified V targets and every inventoried source comment. Rust inline
test modules are outside this production inventory; the new V regressions test
the translated behavior.

## Logic and ownership

The ten modules implement language-server transport and request handling;
Wayland window lifecycle, configuration and frame behavior; language parsing,
highlighting and adapter installation; the fake Git repository; worktree store
creation, paths, scans and entry operations; workspace item contracts, history
and save/close behavior; randomized-element benchmark workloads; Windows window
lifecycle, DPI and input handling; ACP agent authentication and sessions; and DAP
command conversions and defaults. Per-module maps identify every translated
function and each typed native or sibling-service boundary.

Owned values move, borrowed APIs carry explicit apostrophe lifetimes, and shared
entities, native captures and errors use real retained owners. Weak handles do
not keep their targets alive. Concrete Drop implementations release nested
shared cells, task and callback captures, interface payloads and collection
storage. Immutable snapshot leases keep returned entry views valid after a
worktree is released. Cancellation and failure paths are tested with actual
native resources and separate payload-destruction assertions.

A narrow dependency correction in `randomizedelementtree/render.v` copies scalar
style records while rendering a borrowed snapshot. This preserves both root and
child styles and avoids consuming a field before later snapshot access. The
benchmark regressions exercise this dependency with concrete owned renderer
callbacks. Its corrected bytes are included in the frozen dependency proof.

## Validation

The toolchain was refreshed through `scripts/update_v.sh`: **V 0.5.3 7f191cf**,
upstream revision `7f191cfec4a8ec331110b5d2b7d513b8bd8f893f`. It remained unmodified.

- Ten complete production builds with `-ownership -gc none -no-skip-unused
  -no-parallel -cc gcc -nocache`.
- **196 behavior groups** passed normally and under
  **AddressSanitizer and UndefinedBehaviorSanitizer**.
- **20 ownership fixtures** produced the intended
  compiler diagnostics. Invalid-borrow fixtures were compiled only.
- **10 positive ownership controls** ran normally
  and under both sanitizers.
- **125 named lifetime groups** check native release,
  weak expiry, cancellation and retained callbacks/resources.
- The [combined executable](../examples/top400_batch12/main.v) imports all ten
  modules, links all production declarations, and runs pure behavior checks
  normally and under both sanitizers.
- Final aggregation compares exact module, map, dependency, validation-support
  and compiler identities with the frozen per-module receipts.
- The [publication proof](top400_batch12_publication.json) checks
  **281 committed files** and complete module/dependency file sets.

Process-wide leak detection is disabled; targeted native release, weak-expiry
and payload-destruction checks remain enabled. Missing native and sibling
services have typed adapter contracts. The tests supply those adapters, and the
combined executable exercises pure functions. This batch does not run a complete
Windows or Wayland editor session; those native integration boundaries still
need their real platform implementations.

## Coverage and reproduction

The immutable [top400 audit](top400_batch12_coverage.json) increases accepted
primary-source coverage from **385/400** to
**395/400 (98.75%)**. All ten selected
sources are absent from the baseline's completed set and present in the published
set. The [top800 snapshot](top400_batch12_top800_coverage.json) also records
concurrent work outside this batch.

Refresh V for new work. Reproducing this historical receipt requires the exact
recorded compiler identity; the finalizer rejects a mismatch.

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch12.py --require-complete --sanitizers --jobs 1
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/finalize_top400_batch12.py
python3 scripts/report_top400_batch12.py 6d2c9736b46170179aac10d8222a3612f21c5678
```

See the [aggregate receipt](top400_batch12_validation.json), per-module receipts,
source maps, [selection](top400_batch12_selection.json) and compiler report for
machine-readable evidence. Completed ports were pushed incrementally to `main`
using expected-parent updates that preserve concurrent commits.
