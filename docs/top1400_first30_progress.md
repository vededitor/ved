# Top1400 first 30 selected ports — work in progress

Baseline: 722feb291e82acce8b2d22a505d6d730943b31f3.
Zed revision: 1ee5d079e0c70319134f3579db345be210b808bb.

Ranks announced before translation: 1301, 1304, 1309, 1312, 1314, 1317, 1325, 1332, 1333, 1335, 1343, 1345, 1346, 1349, 1352, 1357, 1360, 1361, 1369, 1370, 1376, 1377, 1378, 1379, 1383, 1386, 1391, 1392, 1396, 1400.

Initial implementation files (not compiler-validated; not counted as completed source audits):

| Rank | Source blob | V module |
| --- | --- | --- |
| 1301 | 1f055d58ef42a856ee9cbf5c2effd2edeaa7c850 | cloudtimestamp |
| 1309 | 3ef1003f6cb74ba7f5fc5b6532464e32083d6ab1 | languagecodelabel |
| 1345 | c4aa6b62292222254e6d1841b9689ec7995320bd | projectsearchhistory |

The working environment did not provide a V compiler or an independent agent runner. Build validation and complete inventory mapping are pending. The ports preserve production comments; inline test modules are outside the ranking's translation scope. Code-label highlighting uses an explicit sibling placeholder; returned text slices/history iteration use independent copies where V cannot expose Rust's iterator/slice shape directly.

Validate using the repository's latest upstream compiler policy: `bash scripts/update_v.sh`, then `build/toolchain/v/v -ownership -check -shared MODULE` for each new module.

## Second batch (implementation, validation pending)

| Rank | Source blob | V module |
| --- | --- | --- |
| 1304 | 1fc0bf5ca481fb33c86233bb7267105d41eb90c3 | bufferrowchunks |
| 1312 | 3177cea39f3db3d180e7e30a3af8f3ccadd6d74e | sqlsavepoint |
| 1357 | a0d8978444f0c952bc70e39cf427a7efd3a6136f | settingsserdehelper |
| 1369 | 102ff03abd9de9c8f58f151f46b32d1a1561d40e | textselection |
| 1377 | 4adf8fe10e3131c03f136e46ddf4ac940855b363 | gitcloneprogress |

Row chunks and selections reference the existing textbuffer module. Row chunk cache mutation uses exclusive borrows instead of implicit interior mutation. Savepoints and stderr progress have typed executor/reader boundaries; the Rust nested Result<Option<T>> is represented as a result carrying a struct with an optional field. The f32 serializers return clean JSON fragments instead of using Serde. Generic selection operations still require compiler instantiation checks.

## Third batch (implementation, validation pending)

| Rank | Source blob | V module |
| --- | --- | --- |
| 1370 | 749160f956de936ce5731c77269474d148801001 | channelindex |
| 1379 | d18cb048726d6953edef9ea482d92bac05993d33 | helloworldexample |
| 1383 | 2c1d7f153aa6f574ca649dc15e81b7b93ade22ae | imageinfo |
| 1386 | 21239456a384c8adfdcf1824a6b919fc28666ebb | textoperationqueue |
| 1391 | cb8b47ed0166ba1bf67842766cd50cdd30e8a6d2 | gpuiassets |
| 1392 | 38d3adc1795631e8a504e36787c9ded8ad88c51f | zlogenvconfig |
| 1396 | e300a6e7d533f8fd50a9e97e64ba159751d69b96 | sqltypedstatements |
| 1400 | df587ecd79fe812fc6af10d2d529400701f7ac8f | gitpendingop |

The hello-world and image status item render through upstream V UI (`import ui`); native browser startup and image observations remain host boundaries. UI needs the managed dependency from scripts/install_ui.sh. The SQL prepared wrappers reuse the existing sqlezstatement module and retain the connection lifetime. The channel index uses shared Arc owners and a scoped batch instead of a Rust insert guard. The operation queue uses an ordered array as a sum-tree adapter. The asset cache requires an app-shared allocator; pending-operation updates use exclusive callback borrows.

### Batch 4 — seven draft ports

| Rank | V module | Zed source blob |
|---|---|---|
| 1314 | settingsmergefrom | 661849f0edd017feeb375144c7d4a6464081f761 |
| 1325 | rpcmessagestream | 7c3f3c17cf9efdccef798a230fefb5b0d2dd59a7 |
| 1335 | projectcolorextractor | 0a3da0d81ff2e398d0593a349448688523e09d43 |
| 1349 | windowsresources | 3cc5e5ef7aca9ad751248786240651c261651176 |
| 1352 | cratesioclient | d110a822a79e679f11c453f4a4992f35973975f9 |
| 1360 | telemetryevents | de1af3f7f5ae215b1e34c707cf79452c03726898 |
| 1376 | httpasyncbody | a59a7339db1e4449b875e2c539e98c86b4279365 |

These are unverified ports. Collection merging uses explicit copy/merge callbacks and an owned JSON tree; ordered map sorting is a caller contract. RPC needs real protobuf/Zstd and socket adapters; the HTTP reader needs its transport implementation. The crates.io sibling DTOs are temporary opaque JSON representations; its client interface is not an HTTP implementation. Telemetry still needs the request-level serialization bridge for optional field omission and event flattening. Windows resource compilation needs the native compiler adapter. Color extraction uses the existing gpuicolor types and a V scanner rather than Rust regex. The original CI failure predates this batch (baseline run 49087961815 and first-port run 49238249270).

### Batch 5 — seven draft ports

| Rank | V module | Zed source blob |
|---|---|---|
| 1317 | clientllmtoken | b6a07f21f6a58da97b5b3d22d12a7d1652d9a8d2 |
| 1332 | workspacehistorymanager | 09f47d19ab2e6911dff1a3ab158e06818f95ae51 |
| 1333 | editorclangdext | b0919d5c23453d440430bcc643c8a566a646b6f0 |
| 1343 | jsonlanguageserverext | 1f2fa0330b75deeb41342ae2401ddc8dbe05159c |
| 1346 | glslextension | 77865564cc1efead12327715aa77c5a0df2965af |
| 1361 | projecttelemetrysnapshot | 1cd7bd75614a08e23a007a00653cca446465bdc2 |
| 1378 | projectclangdext | 7e6ebc30d06024241e10fe5428a218dee316583f |

V UI/application ownership, weak-handle dispatch, native jump-list updates, transport, LSP, extension download and project/Git access use typed host interfaces pending sibling integration. The callback entrypoints are translated, but hosts still need to supply registration, task scheduling, cleanup and execution. Telemetry snapshots run sequentially in this draft; the Rust implementation joins async tasks. No telemetry is sent by the port. Independent agent execution and local V compiler access were unavailable. All 30 selected sources now have draft implementation files; none is claimed as ownership-compiler verified or fully audited. Inline Rust test modules are not included in the production-port count.

### Focused ownership validation

Run `bash scripts/update_v.sh` followed by `bash scripts/check_top1400_first30.sh`. This checks each module separately using the latest production ownership compiler and V UI dependency and preserves failures in `build/top1400_first30/`. The dedicated GitHub Actions workflow runs the same checks. A successful `-check -shared` is not a complete generic-instantiation or native integration test. No passing results are asserted in this document.
