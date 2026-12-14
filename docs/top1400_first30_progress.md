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
