# Top 1400 — seventh batch of 30 draft ports

- Zed source revision: `1ee5d079e0c70319134f3579db345be210b808bb`
- Ved baseline: `0b4b741d7b6c9981565dd0874bbe41d6a888f11a`
- Announced ranks: 1072, 1083, 1085, 1094, 1098, 1101, 1106, 1108, 1112, 1116, 1121, 1132, 1138, 1154, 1155, 1163, 1177, 1178, 1190, 1195, 1203, 1238, 1241, 1276, 1292, 1328, 1372, 1382, 1390, 1395
- Target: latest unmodified V compiler with `-ownership`; V UI for visual components.
- Status: **30 draft ports pushed; no compiler or behavioral parity result.**

The selection was checked against the existing translation manifest and previous six batch selections. Source paths and blob SHAs are in [the batch manifest](top1400_seventh30_manifest.json). The ports use ownership-oriented structures, explicit borrowing and cloning, shared owners where applicable, and typed host boundaries for missing sibling functionality. Native integrations behind these boundaries remain incomplete. Source-comment reference files preserve extracted source prose and line numbers; they are not proof that all comments or behavior have been semantically translated. Rust test parity is not established. No separate agent runner or V compiler was available during this batch.

| Rank | V draft | Status |
| ---: | --- | --- |
| 1072 | [`modules/llm/modelcatalogcache/catalog.v`](../../modules/llm/modelcatalogcache/catalog.v) | Unvalidated |
| 1083 | [`modules/foundation/abspath/abs_path.v`](../../modules/foundation/abspath/abs_path.v) | Unvalidated |
| 1085 | [`modules/ui/uidivider/divider.v`](../../modules/ui/uidivider/divider.v) | Unvalidated |
| 1094 | [`modules/theme/themecolors/status.v`](../../modules/theme/themecolors/status.v) | Unvalidated |
| 1098 | [`modules/agent/draftpromptstore/store.v`](../../modules/agent/draftpromptstore/store.v) | Unvalidated |
| 1101 | [`modules/network/cloudapitypes/types.v`](../../modules/network/cloudapitypes/types.v) | Unvalidated |
| 1106 | [`modules/language/lspinputhandler/input_handler.v`](../../modules/language/lspinputhandler/input_handler.v) | Unvalidated |
| 1108 | [`modules/git/gitjobdebugqueue/queue.v`](../../modules/git/gitjobdebugqueue/queue.v) | Unvalidated |
| 1112 | [`modules/gpui/ownershipdataflow/guide.v`](../../modules/gpui/ownershipdataflow/guide.v) | Unvalidated |
| 1116 | [`modules/git/hostingprovider/provider.v`](../../modules/git/hostingprovider/provider.v) | Unvalidated |
| 1121 | [`modules/agent/edit_prediction/gitlogcontext/index.v`](../../modules/agent/edit_prediction/gitlogcontext/index.v) | Unvalidated |
| 1132 | [`modules/llm/providers/bedrockmodels/models.v`](../../modules/llm/providers/bedrockmodels/models.v) | Unvalidated |
| 1138 | [`modules/agent/messagequeue/queue.v`](../../modules/agent/messagequeue/queue.v) | Unvalidated |
| 1154 | [`modules/project/gittraversal/traversal.v`](../../modules/project/gittraversal/traversal.v) | Unvalidated |
| 1155 | [`modules/collaboration/connectionpool/pool.v`](../../modules/collaboration/connectionpool/pool.v) | Unvalidated |
| 1163 | [`tooling/benchmarks/modelsearchbench/benchmark.v`](../../tooling/benchmarks/modelsearchbench/benchmark.v) | Unvalidated |
| 1177 | [`modules/ui/uitabbar/tab_bar.v`](../../modules/ui/uitabbar/tab_bar.v) | Unvalidated |
| 1178 | [`modules/collaboration/mockparticipant/participant.v`](../../modules/collaboration/mockparticipant/participant.v) | Unvalidated |
| 1190 | [`modules/search/fuzzystrings/strings.v`](../../modules/search/fuzzystrings/strings.v) | Unvalidated |
| 1195 | [`modules/ui/iconnames/icons.v`](../../modules/ui/iconnames/icons.v) | Unvalidated |
| 1203 | [`modules/editor/inlays/inlays.v`](../../modules/editor/inlays/inlays.v) | Unvalidated |
| 1238 | [`modules/gpui/keymapbinding/binding.v`](../../modules/gpui/keymapbinding/binding.v) | Unvalidated |
| 1241 | [`modules/ui/tabledataengine/engine.v`](../../modules/ui/tabledataengine/engine.v) | Unvalidated |
| 1276 | [`tooling/benchmarks/extensioncompilationbench/benchmark.v`](../../tooling/benchmarks/extensioncompilationbench/benchmark.v) | Unvalidated |
| 1292 | [`modules/ui/pickerpersistence/persistence.v`](../../modules/ui/pickerpersistence/persistence.v) | Unvalidated |
| 1328 | [`modules/ui/pickerpreview/preview.v`](../../modules/ui/pickerpreview/preview.v) | Unvalidated |
| 1372 | [`modules/ui/tabularpreviewview/preview_view.v`](../../modules/ui/tabularpreviewview/preview_view.v) | Unvalidated |
| 1382 | [`modules/project/contextserverextension/extension.v`](../../modules/project/contextserverextension/extension.v) | Unvalidated |
| 1390 | [`modules/gpui/deriveappcontext/generator.v`](../../modules/gpui/deriveappcontext/generator.v) | Unvalidated |
| 1395 | [`modules/agent/getcodeactionstool/tool.v`](../../modules/agent/getcodeactionstool/tool.v) | Unvalidated |

## Verification

Run from the repository root:

```sh
bash scripts/update_v.sh
bash scripts/install_ui.sh
bash scripts/check_top1400_seventh30.sh
```

The checker uses `-ownership -check -shared` for each module and records the actual compiler/UI revisions, per-module diagnostics and status under `build/top1400_seventh30/`. It exits nonzero if any module fails. These isolated checks are necessary but not sufficient for full editor build, runtime behavior, or ownership parity.

No result is recorded until a real compiler run produces it.
