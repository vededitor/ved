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
