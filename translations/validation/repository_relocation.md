# Repository relocation validation

The baseline was `d31b440e3e1d11ff1480c3dbe85b2236b623f59b`. Validation
ran on arm64 macOS with unmodified upstream V **0.5.3 837e39b**, source
revision `837e39b678a28975f398d2cbfb8b9ed3ba87be82`, built with
`-prod -d ownership`. The desktop build used upstream V UI revision
`924c23da38834a944132fadf5ccad148161fa190`.

| Check | Result |
| --- | --- |
| Tracked root directories | 1,213 before, 11 after |
| V module directories | 1,206 relocated, including 37 development-tool modules |
| File preservation | All 14,685 baseline files have a destination. The 3,982 moved archive, ranking, license and asset files are byte-identical. |
| V source and fixture changes | 4,109 files have import or path edits. Other V sources and fixtures are byte-identical. |
| Ranked source coverage | The covered Rust source identities match before and after. Top 400 covers 399 sources and Top 800 covers 799 sources. |
| Source inventory and comment audit | `scripts/check_translation.py` reports one missing mapped symbol, `editing_convert_text_case`. The baseline source also lacks the declaration. |
| Desktop editor | macOS build, document and desktop integration suite, native platform probe, host checks and ownership fixtures passed. The pre-move integration run hit a project-move assertion that did not reproduce in the relocated run. |
| AddressSanitizer and UndefinedBehaviorSanitizer | The macOS document and desktop suites passed in both trees, including 296 matching integration checks. |
| Top 1400 fifth batch | Both trees reported the same five failures among 32 gates. Four production modules failed to compile, and the SSH host filter behavior assertion failed. |
| General ownership rejection audit | Both trees passed 5 of 7 gates. V accepted the invalid multibuffer snapshot and project panel state escapes in both trees. |
| Combined console demo | Both trees stopped at the same 18 compiler diagnostics for borrowed optional lease values in `workspacepane` and `workspacepersistence`. The staged build's executable naming was checked with a small V command. |

Linux and Windows runtime suites were outside this host's validation.
