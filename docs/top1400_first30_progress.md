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
