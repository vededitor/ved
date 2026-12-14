# Top1400 next 30 — draft port progress

Pinned Zed revision: 1ee5d079e0c70319134f3579db345be210b808bb.
Selection baseline: 10cc64efedb5c915ce8061016a0fe3ff85843a3f.

Announced before translation: 1273, 1281, 1282, 1283, 1285, 1291, 1294, 1296, 1300, 1303, 1308, 1315, 1320, 1322, 1326, 1330, 1336, 1344, 1348, 1350, 1351, 1354, 1363, 1364, 1365, 1368, 1384, 1387, 1388, 1394.

The previous first30 batch and recognizable existing modules were excluded. These are draft implementations, not audited complete ports. No local V compiler or independent agent runner was available. Ownership validation, behavior testing, and native/sibling attachment remain pending. Use the current upstream compiler and -ownership as specified in AGENTS.md.

| Rank | Source blob | V module |
|---|---|---|
| 1273 | 28fc665de5f009dc9cbd1d976779df370c387080 | basekeymapsetting |
| 1281 | 9ce82d76d3c3c0c126d6b6c74e851c7cc60fc926 | fontfeatures |
| 1282 | 6da390d86a50c53f4ef0a7e5cf3c884176c5f0cd | titlebarsettings |
| 1283 | 3f2e3b7683c428c2b58f8dbbf36443e411a61d30 | uielevation |
| 1285 | 1bc4f001dea8b713841dc819b04c13e1259126e2 | waylandserial |

Settings registration, JSON feature-map reader, GNOME layout parsing, theme and native Wayland surface adapters are explicit missing sibling boundaries. The font-feature empty-list cache is application-owned rather than process-global; the shadow data targets V UI rather than GPUI. Inline Rust tests are not included in the production scope.

## Second batch — draft ports

| Rank | Source blob | V module |
|---|---|---|
| 1291 | 442851e822d40426b7554f08582ff5e8792b3e7b | gpuisharedstring |
| 1294 | 9699bf87a552e430a6bd6adb4ae8307228f35422 | themeplayers |
| 1296 | b5ae74c74ffef144997e369cbb48d8fe88bc1de8 | iosevents |
| 1300 | de3d91bb14d20c276f31d11920fca3ebc3c2b10b | uidisclosure |
| 1303 | a56a68afed3760500323b32de1aeefae8928920e | mermaidaccentcolors/mindmap.v |

Shared strings use Arc[string] rather than SmolStr's inline optimization. Player colors use an explicit palette interface. UIKit event snapshots and callbacks require a V UI native host, and disclosure has a V UI Element render with event dispatch supplied by that host; source icon/tooltip view and accessibility mappings remain approximate. The mindmap port replaces the missing handler in the existing accent processor, using its XML normalization and node-tracking primitives. None of the drafts has been compiled.

## Third batch — draft ports

| Rank | Source blob | V module |
|---|---|---|
| 1308 | 70df1af058ee36ce8215b233e51683bba20fa8b8 | mermaidutil |
| 1315 | 6c0f8df3aa11ea40197be22c11f20428835c7cc5 | uilistsubheader |
| 1320 | 53c3900a39b95f1f29e603844625244adb4d55fb | editorscrollactions |
| 1322 | 3178deccbd0363dd05db5a6015420d92978a0511 | languagemodelutil |
| 1326 | 1c40890c4343415d88ea735346868082637f155c | uiicondecoration |

The Mermaid color math uses the existing gpuicolor module. The list subheader renders a V UI element tree and transfers its owned end element. Scroll actions use an owned cancellable reset-task and generation check; the host supplies the real editor snapshot, timeout and V UI executor. The JSON helper leaves the partial JSON completion library behind a typed boundary. Icon decoration uses V UI with explicit SVG tinting and hover host services. All five are uncompiled drafts.

## Fourth batch — draft ports

| Rank | Source blob | V module |
|---|---|---|
| 1330 | c8cb491af197c8c149abb9eb46f5d8e8e1a773df | hangmonitor |
| 1336 | 8d0d3afed48f0c6a00227bc72f148c9039bad08d | webglyphcache |
| 1344 | f0ce1a475d512534a4363541c2d4535969317545 | uiprogressbar |
| 1348 | d675e7b2e96c5bb40d8e9bf6408c1413155ac868 | migrator/settings_2025_06_27.v |
| 1350 | 2bf7658eeb9036c0b1d08d2af446c0aba788d402 | migrator/settings_2025_06_25.v |

The hang monitor worker owns the detector and callback; OS thread, channel and one-shot endpoints still need a native host. The glyph cache uses shared strings, borrowed lookups and a borrowed glyph return; the existing webtextsystem has a separate partial cache, not yet wired to this port. Progress bars render in V UI (shadow approximation). The two tree-sitter migrations use the existing migrator types and a retained node snapshot adapter; the native query dispatcher must be connected. Ownership/compiler checks are pending.

## Fifth batch — draft ports

| Rank | Source blob | V module |
|---|---|---|
| 1351 | 4659c7e16b5d6e95385b68b376eef2c9d091dbe1 | uilist |
| 1354 | fce8fc8c27aa4ab1fa6547f77cdf34c221f0ed4f | migrator/settings_2026_02_04.v |
| 1363 | 5121c41b61357815f4ccb3174e0df3ca2910b0fd | windowsvsync |
| 1364 | 611544cec5810b2f05808bdfa708e11f63c5e666 | patchmetrics/patch.v |
| 1365 | 1c522be43cfbe131b0524b2d572d1fbe3df92 | githostingproviders |

The list transfers owned V UI child elements, with explicit geometry instead of GPUI flex. The tool-permission migration uses the existing JSON arena and translates the sibling settings traversal, preserving existing configured permissions. The VSync port requires a native DWM host and preserves the original QPC conversion, including its division-by-zero failure. The patch metrics parser had a supporting fragment in adapters.v; this primary port replaces it and adds the full header/range logic. It retains the sibling patch types and their int-width limitation. Git hosting registration requires concrete sibling provider factories and a repository/registry host; synchronous host remote lookup stands in for the Rust async operation. Compiler validation remains pending.

## Sixth batch — draft ports

| Rank | Source blob | V module |
|---|---|---|
| 1368 | 4960cb986010be6bab270d68b0f32407470478c9 | uifacepile |
| 1384 | fa7b226596f03c7c7642d1be39e4c762ffb88291 | grammars |
| 1387 | 7705e0f2cf50857a522d1ca6d0fd0e8d7a8c2ea6 | evalutils |
| 1388 | ffb9223377b31fabb737735df11e9b8570b5ea91 | anthropictelemetry |
| 1394 | a5e38c97b3613ca735fb4eea8f26472ab3f66049 | htmlextension |

Facepile renders owned V UI elements in reverse stacking order; Avatar image/clipping and component registration require the V UI host. The grammar registry shares the existing native language and config owners, using an asset/grammar host and a TOML decoder; asset embedding and grammar linkage remain external. Evaluation preserves the warm-up, 32-task concurrency contract, processor calls, outcome grouping and threshold assertion; the real background executor/channel is still a sibling interface. Anthropic telemetry preserves provider/key gating, owned detached work, payload shape and HTTP status handling; networking and executor services are host-supplied and no telemetry was sent while porting. HTML language server installation uses typed npm, filesystem and settings adapters. All 30 ranks now have draft implementations; compiler/behavior audits and full integration are still pending.

## Ownership validation

Run `bash scripts/update_v.sh`, `bash scripts/install_ui.sh`, then `bash scripts/check_top1400_next30.sh` from the checkout. The checker covers 28 distinct modules for the 30 source ranks (three migration files share the migrator module), records actual compiler/UI revisions and retains individual -ownership diagnostics. No local compiler run has been performed, so no module is marked as passing.
