# Third ten-file ownership batch after rank 150

Status: translation and ownership validation in progress. All ten selected
sources were absent from the completed-source ledger at main revision
`76d1344c366f5e48d50cd64b6773c304f3f9264c`. Ranks1–150 are excluded.

Pinned Zed source: `1ee5d079e0c70319134f3579db345be210b808bb`. New builds use
current unmodified upstream V with ownership enabled; this selection record
does not claim completed implementation or passing validation.

| Rank | Rust source | V module |
| ---: | --- | --- |
| 157 | `crates/sum_tree/src/sum_tree.rs` | `sumtree` |
| 160 | `crates/project/src/context_server_store.rs` | `contextserverstore` |
| 162 | `crates/gpui_windows/src/direct_write.rs` | `directwrite` |
| 166 | `crates/debugger_ui/src/session/running.rs` | `debuggerrunning` |
| 168 | `crates/picker/src/picker.rs` | `picker` |
| 176 | `crates/project/src/buffer_store.rs` | `bufferstore` |
| 182 | `crates/gpui_apple/src/metal_renderer.rs` | `metalrenderer` |
| 187 | `crates/call/src/call_impl/room.rs` | `callroom` |
| 189 | `crates/gpui_windows/src/events.rs` | `windowsevents` |
| 191 | `crates/vim/src/state.rs` | `vimstate` |

Concurrent reservation bfc8a80 included rank165, so it was replaced with unreserved rank157 before implementation.

## Completed modules

- `directwrite` (rank162): 71 production functions, 37 comments, full ownership build, nine behavior groups, AddressSanitizer and exact native-handle release checks passed on upstream V369a192. See `docs/directwrite_translation.json`.
- `contextserverstore` (rank160): 55 production functions, 132 comments, full ownership build, eight behavior groups, ASan/UBSan, cancellation and exact native-owner checks passed on upstream V369a192. See `docs/contextserverstore_translation.json`.
- `debuggerrunning` (rank166): 70 production functions, 12 comments, full ownership build, nine behavior groups, AddressSanitizer and exact deferred-job/capture owner checks passed on upstream V369a192. See `docs/debuggerrunning_translation.json`.
- `metalrenderer` (rank182): 52 production functions, 116 comments, full ownership build, eight behavior groups, AddressSanitizer and exact native-handle/completion checks passed on upstream V369a192. Original shaders/license preserved. See `docs/metalrenderer_translation.json`.
- `windowsevents` (rank189): 75 production functions, 108 comments, full ownership build, twelve behavior groups, AddressSanitizer, reentrant callbacks and exact deferred/native-owner checks passed on upstream V369a192. See `docs/windowsevents_translation.json`.
- `sumtree` (rank157): 81 production functions, 76 comments, full ownership build, fourteen behavior groups, AddressSanitizer, persistent snapshots and exact generic-owner scope/temporary release checks passed on upstream V369a192. See `docs/sumtree_translation.json`.
- `bufferstore` (rank176): 74 production functions, 23 comments, full ownership build, nine behavior groups, ASan/UBSan, shared-load cancellation and exact task/channel/native-owner checks passed on upstream V369a192. See `docs/bufferstore_translation.json`.
- `vimstate` (rank191): 70 production functions, 14 comments, full ownership build, thirteen behavior groups, AddressSanitizer and exact action/task/mark persistence owner checks passed on upstream V369a192. See `docs/vimstate_translation.json`.

Configuration ownership correction: `contextserverstore` now has a concrete destructor that releases every original payload in place and makes an escaping optional command borrow fail compilation. Full production, eight normal/ASan/UBSan groups, four negative ownership controls and a native positive control pass on unmodified V38400776. No compiler patches or manualfree annotations are used.

- `picker` (rank168): 112 production functions, 184 comments, full ownership build, twelve behavior groups, AddressSanitizer, cancellation/reentrant callbacks and exact native/shared owner checks passed on upstream V38400776. See `docs/picker_translation.json`.

- `callroom` (rank187): 66 production functions, 28 comments, full ownership build, thirteen behavior groups, ASan/UBSan, reconnect/cancellation/media behavior and exact native owner checks passed on upstream V38400776. See `docs/callroom_translation.json`.

All ten selected sources are translated and individually validated. The final whole-batch integration gate is in progress on newer unmodified upstream V92c61446.
