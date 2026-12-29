# Zed source files in V

See the [repository architecture](docs/architecture.md) for module locations,
test organization and translation provenance.

## Run the basic desktop editor

The desktop editor targets macOS, Linux X11/XWayland, and Windows. It connects the
translated `textbuffer` engine to native text rendering and local files. Its
window, event loop, input, clipboard and title belong to V UI, and the editor's
Core Text or Pango raster is presented in that window unchanged.
Build with the latest unmodified upstream V. The `v.mod` manifest requires V
itself to be built with `-prod`. Include `-d ownership` when rebuilding V so it
can run the project's ownership checker.

```sh
make
./build/zed-editor .
```

Use `make` from the repository root. The editor entry point is in
`cmd/editor`, so neither `v .` nor `v -prod .` selects it. The build script
also fetches V UI, sets its module path, and enables ownership checking and
custom rendering. To build without Make, run `bash scripts/build_editor.sh`.

macOS uses the Apple Command Line Tools and built-in frameworks. Linux needs
X11 or XWayland, OpenGL/EGL, Cairo, Pango, and fonts, plus the X11 and GL
development headers to build V UI's window backend.

It supports Unicode typing and grapheme movement, mouse/keyboard selection,
scrolling, copy/cut/paste, undo/redo, a local project tree, fuzzy file search,
project-wide text search, document tabs, file opening, saving and reloading,
unsaved-change prompts, word shortcuts, automatic and block indentation, line
editing and comments, navigation, literal Find/Replace, and lexical highlighting
for V, Rust, and JSON. See the desktop editor guide for runtime libraries,
shortcuts, ownership boundaries, and validation.
[Desktop editor guide](docs/editor_app.md)

Run `make native-demo` to build the console demonstration in `cmd/native_demo` at
`build/zed_acp_thread`. The staged build requires the `timeout` command.
[Staged native build guide](docs/native_demo_build.md)

Both builds prefer `v` on `PATH` and enable ownership checking. If that V is
missing or lacks the upstream `unicode` module, the build refreshes unmodified
upstream V under `build/toolchain/v`. Set `V_COMPILER` to select a specific
installation. To refresh an installed upstream V, run
`v up && v -prod -d ownership self`. The desktop build uses Clang on macOS and
`cc` on Linux; TinyCC cannot compile V UI's Objective-C window backend. The
ownership-checked editor imports latest upstream V UI directly. Use
`make native-demo CC=tcc` to select TinyCC for the console demo.
[V UI window host](docs/editor_app.md#v-ui-window-host)
[Desktop CI workflow](.github/workflows/editor.yml)

These concrete application attachments reuse the existing translated Rust logic
and comments. They do not increase the complete Rust-file coverage counts below
or claim that every Zed/GPUI service has been attached to the desktop target.

## Desktop builds and releases

The [Desktop editor workflow](.github/workflows/editor.yml) builds Linux x86-64,
macOS ARM64, and Windows x86-64 archives for pull requests, editor-related pushes to `master` or `main`,
tag pushes, and manual runs. Each job renders a PNG with the packaged editor.
Download test builds from the workflow run.

**Every pushed tag triggers a GitHub Release** once all three builds pass.
Use a fresh version tag for each release. For example, to release the current
commit as `v1.2.3`, run the following commands.

```sh
git tag v1.2.3
git push origin v1.2.3
```

The release includes generated notes, two tarballs, a Windows ZIP, and
`SHA256SUMS`. The tag supplies the editor version. Only the release job has
write access through the built-in GitHub token. Manual runs never publish.
Extract the entire Windows ZIP so the runtime DLLs stay beside `zed-editor.exe`.
See the [build guide](docs/editor_app.md#build-and-run) for platform dependencies.

## Twenty-source ownership batch: selected ranks 821–980

This parallel batch translates **20 previously unimplemented files** from
`top1000.txt`: eight earlier reservations without a module or translation map,
and twelve new sources at 969–980. The numbers were printed before translation:
**821, 825, 828, 829, 831, 833, 834, 840, 969, 970, 971, 972, 973, 974, 975,
976, 977, 978, 979, 980**. Source maps account for **176 production
functions/declarations, 222 original comments and 5,448 production-section
Rust lines**.

All twenty modules compile with unmodified **V 0.5.3 ed03b9e**, built with
`-prod -d ownership`, using `-ownership -gc none -no-skip-unused -W`.
**98 behavior groups, 23 imported positive ownership controls and 25 expected
ownership rejections** pass. Every module's behavior suite and the combined
twenty-module program pass AddressSanitizer/UndefinedBehaviorSanitizer execution.
The final collector verifies the exact current source, dependency, audit and
compiler hashes before reusing any individual gate result, then freshly
builds/runs the combined program.

UI2 host contracts and typed placeholders cover missing sibling/native services.
Ownership checks include watcher sender cancellation, once-only settings updates,
native process/pipe release, image request leases, abandoned screen-capture
completions, retained frames and borrowed headless contexts. Leak detection is
disabled; explicit release counters and Arc/Weak checks establish the tested
resource lifetimes. Native desktop integration and current compiler adaptations
are documented separately from these module gates.

See the [batch guide and source table](translations/reports/top1000_remaining20.md),
[final validation report](translations/validation/top1000_remaining20_validation.json),
[selection proof](translations/validation/top1000_remaining20_selection_proof.json),
[toolchain record](translations/compiler_limitations/top1000_remaining20_toolchain.json), and
[combined example](examples/top1000_remaining20/main.v).
The work was published incrementally to `main`.

## Twenty-source ownership batch: ranks 948–968

This parallel batch adds **20 previously unclaimed files** from `top1000.txt`.
The numbers were printed before translation: **948, 949, 950, 951, 952, 953,
954, 955, 956, 957, 958, 960, 961, 962, 963, 964, 965, 966, 967, 968**.
Rank 959 was excluded because supporting control-character logic already exists.
The source maps cover **207 production functions/declarations, 404 original
comments and 5,035 production-section Rust lines**.

All twenty modules compile with unmodified **V 0.5.3 fca6049** and
`-ownership -gc none -no-skip-unused -W`. **70 behavior groups, 20 imported
positive ownership controls and 23 expected ownership rejections** pass.
The combined twenty-module executable also passes a fresh ownership build and
AddressSanitizer/UndefinedBehaviorSanitizer execution. Five selected module
behavior suites pass those sanitizers separately. Leak detection is disabled;
explicit release counters and Arc/Weak checks cover selected final-owner paths.
UI2 host contracts and typed placeholders identify missing native and sibling
services. Ownership adaptations and compiler limitations are documented per module.

See the [batch guide and source table](translations/reports/top1000_next20.md),
[final validation report](translations/validation/top1000_next20_validation.json),
[selection proof](translations/validation/top1000_next20_selection_proof.json),
[toolchain record](translations/compiler_limitations/top1000_next20_toolchain_build.json), and
[combined example](examples/top1000_next20/main.v).
The work was published incrementally to `main`.

## Twenty-source ownership batch: ranks 927–947

This parallel batch adds **20 previously unclaimed files** from `top1000.txt`.
The numbers were printed before translation: **927, 928, 929, 931, 932, 933, 934, 935, 936, 937, 938, 939, 940, 941, 942, 943, 944, 945, 946, 947**.
Rank 930 was excluded because supporting model logic is already translated.
Source maps cover **232 production functions/declarations, 533 original
comments and 5,663 production-section Rust lines**.

Validation uses unmodified **V 0.5.3 d5b0a85** with
`-ownership -gc none -no-skip-unused -W`. All twenty modules compile;
**94 behavior groups, 23 imported positive ownership controls and
29 expected ownership rejections** pass their gates. The combined
twenty-module program and selected resource suites also pass ASAN/UBSan.
Leak detection is disabled; explicit descriptor, native-release and Arc/Weak
checks cover selected final-owner paths. Typed adapters identify the missing
native/sibling services. Current compiler limitations require documented retained
owners and explicit destruction at several boundaries.

See the [batch guide and complete source table](translations/reports/after800_batch7.md),
[final validation report](translations/validation/after800_batch7_validation.json),
[selection proof](translations/validation/after800_batch7_selection_proof.json),
[toolchain record](translations/compiler_limitations/after800_batch7_toolchain.md),
[publication proof](translations/validation/after800_batch7_publication.json), and
[combined example](examples/after800_batch7/main.v).

## Twenty-source ownership batch: ranks 907–926

This parallel batch adds **20 previously unclaimed files** from `top1000.txt`,
with all numbers printed before translation: **907, 908, 909, 910, 911, 912, 913,
914, 915, 916, 917, 918, 919, 920, 921, 922, 923, 924, 925 and 926**.
Source maps cover **230 production functions/declarations, 563 original comments,
and 5,542 production-section Rust lines**. The accessibility guide at rank 917
has no production functions; its documentation and executable teaching examples
are accounted for separately.

Validation uses unmodified **V 0.5.3 17f9799** with
`-ownership -gc none -no-skip-unused -W`. All twenty modules compile, and
**84 behavior groups, 22 imported positive ownership controls, and 29
expected ownership rejections** pass their gates. Selected resource suites and
the combined twenty-module program also pass ASAN/UBSan. Leak detection is disabled;
explicit destruction counters and lifetime checks cover selected release paths.
Missing native and sibling services have typed adapter contracts. Current compiler
limitations require retained ownership and explicit cleanup in documented APIs.

See the [batch guide and complete source table](translations/reports/after800_batch6.md),
[final validation report](translations/validation/after800_batch6_validation.json),
[selection proof](translations/validation/after800_batch6_selection_proof.json),
[toolchain record](translations/compiler_limitations/after800_batch6_toolchain.md),
[publication proof](translations/validation/after800_batch6_publication.json), and
[combined example](examples/after800_batch6/main.v).

## Twenty-source ownership batch: ranks 883–906

This batch adds the twenty previously unclaimed ranked sources **883, 885, 887,
888, 889, 890, 891, 892, 893, 894, 895, 897, 898, 900, 901, 902, 903, 904, 905,
and 906**. The complete list was printed before translation. Existing supporting
translations at 884, 886, 896 and 899 were excluded using the immutable baseline.

The source maps cover **261 production functions/declarations, 405 original
comments and 5,582 production-section Rust lines**. The V ports use ownership
mode, typed native/dependency adapters, focused behavior suites, imported positive
and negative ownership controls, and AddressSanitizer/UBSan checks. A combined
program imports and exercises all twenty modules. The final report verifies the
exact source/dependency bytes of every reused module receipt and executes the
combined program freshly in both normal and sanitizer configurations.

The suites contain **93 behavior groups, 20 imported positive ownership controls,
and 22 expected ownership rejections**. Validation uses unmodified
**V 0.5.3 cd4d5e1** with `-ownership -gc none -no-skip-unused -W`.
Sanitizer leak detection is disabled; explicit resource-release and Arc/Weak
lifetime checks cover the selected paths.

See the [complete batch guide](translations/reports/after800_batch5.md),
[final validation report](translations/validation/after800_batch5_validation.json),
[selection proof](translations/validation/after800_batch5_selection_proof.json),
[toolchain record](translations/compiler_limitations/after800_batch5_toolchain.md),
[publication proof](translations/validation/after800_batch5_publication.json), and
[combined example](examples/after800_batch5/main.v).
Native service attachment remains described in the per-module adapter contracts;
these checks do not establish full desktop integration or Rust borrow-checker equivalence.

## Twenty-source ownership batch: ranks 862–882

This parallel batch translates **20 previously unclaimed sources** from
`top1000.txt`: **862, 863, 864, 865, 866, 867, 868, 869, 870, 871, 872, 873,
874, 875, 877, 878, 879, 880, 881, 882**. All numbers were printed before
translation. Rank 876 already had a supporting-source claim and was skipped.

The maps cover **313 production functions/declarations**, **329 production
comment tokens**, and **6,232 production-section Rust lines**. The ports use
consuming owners, explicit borrows, current lifetime syntax, Arc/Weak sharing,
and typed adapters for missing native and sibling services. Independent review
added regressions for path equivalence, selective legacy-database decoding,
composed opacity, callback reentry, task cleanup and final-owner release.

The frozen validation suites contain **81 behavior groups**, **22 expected
ownership rejections**, and **20 imported positive controls**. The final receipt
records strict `-ownership -gc none -no-skip-unused -W` production builds,
normal and ASAN/UBSAN behavior execution, and a combined twenty-module program.
Validation uses unmodified **V 0.5.3 cd4d5e1**. Leak detection is disabled;
resource-release and Arc/Weak lifetime checks remain enabled. Native application
attachment and full Rust borrow-checker equivalence remain outside these gates.

See the [batch guide and complete source table](translations/reports/after800_batch4.md),
[final validation receipt](translations/validation/after800_batch4_validation.json),
[selection proof](translations/validation/after800_batch4_selection_proof.json),
[toolchain record](translations/compiler_limitations/after800_batch4_toolchain.md),
[publication record](translations/validation/after800_batch4_publication.json), and
[combined example](examples/after800_batch4/main.v).
The work is published incrementally to `main`.

## Approved twenty-source extension: ranks 842–861

With the user's approval to extend the original top800 selection, this parallel
batch translates the next **20 unclaimed sources** in the existing pinned
top1000 ranking: **842, 843, 844, 845, 846, 847, 848, 849, 850, 851, 852, 853,
854, 855, 856, 857, 858, 859, 860, 861**. The ranks were printed before translation;
ranks 1–400 remain excluded. These additions are beyond the original 800.

Production maps cover **251 Rust functions/declarations**, **187 production
comment tokens**, and **5,796 production-section lines**. Unmodified
**V 0.5.3 c14e93e** passes all twenty production builds with `-ownership -gc none
-no-skip-unused -W`, **153 behavior groups**, **22 expected ownership
rejections**, and **20 imported positive controls**. Behavior suites, positive
controls and the combined twenty-module executable pass normal and ASAN/UBSAN
runs. Sanitizer leak detection is disabled; targeted resource-release,
allocation-identity, owner-count and Weak-expiry checks remain enabled.

The translations preserve consuming owners, explicit borrows, shared inputs and
callback lifetimes. Typed adapters make missing native and sibling services
explicit. The aggregate verifies unchanged module gates, the complete combined
dependency closure and fresh combined execution. Full desktop-service attachment
remains separate integration work. Translations were pushed incrementally to
`main`.

See the [batch guide and full source table](translations/reports/after800_batch3.md),
[aggregate receipt](translations/validation/after800_batch3_validation.json),
[selection proof](translations/validation/after800_batch3_selection_proof.json),
[toolchain record](translations/compiler_limitations/after800_batch3_toolchain.md),
[publication proof](translations/validation/after800_batch3_publication.json), and
[combined example](examples/after800_batch3/main.v).

## Eighteen-source ownership batch after rank 400 (batch 19)

This parallel batch completes **18 previously untouched sources** from the 20
requested, at ranks **401, 402, 403, 404, 405, 406, 407, 408, 409, 410, 411, 412,
414, 415, 416, 419, 423, 425**. These were the available untouched, unreserved
sources after excluding ranks 1–400 and the twenty explicitly excluded ranks.
All selected numbers were printed before translation began.

Production maps cover **749 Rust functions** and **1,030 original production
comment tokens**. Unmodified **V 0.5.3 a00ad8d**
(`a00ad8d85bae2603dac4efb7081d614bdf7ae6ac`) passes all eighteen production builds
with `-ownership -gc none -no-skip-unused -W`, **120 behavior groups**,
**25 expected ownership rejections**, and **18 imported positive controls**.
Behavior suites, positive controls and the combined eighteen-module executable
pass normal and **ASAN/UBSAN** runs. Leak detection is disabled; targeted native
release, Arc/Weak lifetime and original-allocation checks remain enabled.

The translations use consuming owners, explicit lifetime borrows, Arc/Weak
handles and typed adapters for missing sibling/native services. An owning
accessibility subtree lease and a copied scrollbar-state projection enforce safe
access with the current unmodified compiler. Explicit destruction handles observed
cleanup gaps. Native feature integration and complete Rust borrow-checker
equivalence are outside these validation claims.

See the [batch guide and source table](translations/reports/top800_after400_batch19.md),
[aggregate receipt](translations/validation/top800_after400_batch19_validation.json),
[selection proof](translations/validation/top800_after400_batch19_selection_proof.json),
[toolchain record](translations/compiler_limitations/top800_after400_batch19_toolchain.md),
[publication proof](translations/validation/top800_after400_batch19_publication.json), and
[combined example](examples/top800_after400_batch19/main.v).
The [committed coverage report](translations/reports/top800_after400_batch19_coverage.json)
reconciles **747 baseline + 18 this batch + 20 concurrent = 785/800 (98.125%)**.
Translations and corrections were pushed incrementally to `main`.

## Twenty-source ownership batch after rank 400 (batch 18)

This parallel batch completes **20 previously untranslated sources** at ranks
**427, 429, 431, 433, 435, 436, 439, 440, 441, 444, 445, 446, 447, 448, 454, 455, 456, 457, 459, 460**. Ranks 1–400 were excluded, and the selected numbers were printed before translation began.
Exact production maps cover **753 Rust functions/declarations**, **814 original production comment tokens**, and **17,129 production-section Rust lines**.

Unmodified **V 0.5.3 076d37f** passes all twenty production builds with
`-ownership -gc none -no-skip-unused -W`, **169 behavior groups**,
**27 expected ownership rejections**, and **20 imported positive controls**.
Behavior suites, positive controls, and the combined twenty-module program pass
normally and under **ASAN/UBSAN**. Leak detection is disabled; targeted final-release,
Weak-expiry, cancellation, callback-lifetime, and native-resource assertions remain enabled.

The ports use explicit owners, current lifetime syntax, Arc/Weak handles, and typed
adapters for missing services. Where the current checker accepts an unsafe borrowed
storage pattern, the public port representation retains the underlying owner or
returns independently owned text. These storage adaptations and the remaining
native integration contracts are documented per module. No compiler patches or
downgrades were used; this validation does not claim complete Rust borrow-checker equivalence.

See the [batch guide and source table](translations/reports/top800_after400_batch18.md),
[aggregate receipt](translations/validation/top800_after400_batch18_validation.json),
[selection proof](translations/validation/top800_after400_batch18_selection_proof.json),
[toolchain record](translations/compiler_limitations/top800_after400_batch18_toolchain.md),
[publication proof](translations/validation/top800_after400_batch18_publication.json), and
[combined example](examples/top800_after400_batch18/main.v).
The [coverage report](translations/reports/top800_after400_batch18_coverage.json) reconciles
**747 baseline + 20 this batch + 17 concurrent = 784/800 (98%)**.
Validated translations and integration corrections were pushed incrementally to `main`.

## Twenty-source ownership batch after rank 400 (batch 16)

This parallel batch completes **20 previously untranslated sources** at ranks
**498, 499, 500, 502, 505, 506, 508, 513, 521, 524, 527, 529, 532, 536, 543, 546, 557, 564, 572, 582**. Ranks 1–400 were excluded, and the selected numbers were printed before translation began.
Exact production maps cover **650 Rust functions/declarations**, **703 original
production comment tokens**, and **14,078 production-section Rust lines**.

Unmodified **V 0.5.3 62aae15** passes all twenty production builds with
`-ownership -gc none -no-skip-unused`, **124 behavior groups**, **39 expected ownership
rejections**, and **20 imported positive controls**. Behavior suites,
positive controls, and the combined twenty-module program pass normally and
under **ASAN/UBSAN**. Leak detection is disabled; targeted release and lifetime
assertions remain enabled.

The ports use explicit owners, lifetime-annotated borrows, Arc/Weak handles,
and typed adapters for missing sibling and native services. The current compiler
has documented gaps for nested inline and loop-local executor captures. Supported
scopes require named payload/job locals and captured owners that survive scope
construction, start, wait, cancellation, and drop. Native desktop integration and
full equivalence to Rust's borrow checker are outside these validation claims.

See the [batch guide and source table](translations/reports/top800_after400_batch16.md),
[aggregate receipt](translations/validation/top800_after400_batch16_validation.json),
[selection proof](translations/validation/top800_after400_batch16_selection_proof.json),
[toolchain record](translations/compiler_limitations/top800_after400_batch16_toolchain.md),
[publication proof](translations/validation/top800_after400_batch16_publication.json), and
[combined example](examples/top800_after400_batch16/main.v).
The [coverage report](translations/reports/top800_after400_batch16_coverage.json) reconciles
**707 baseline + 20 this batch + 20 concurrent = 747/800 (93.375%)**.
Validated translations and corrections were pushed incrementally to `main`.

## Twenty-source ownership batch after rank 400 (batch 17)

This parallel batch completes **20 previously untranslated sources** at ranks
**462, 464, 466, 468, 469, 470, 472, 474, 475, 476, 479, 480, 481, 482, 483, 484, 490, 491, 494, 497**. Ranks 1–400 and all twenty explicitly excluded ranks were skipped.
Complete production mappings cover **663 Rust functions**,
**784 original production comment tokens**, and
**15,432 production-section Rust lines**.

Unmodified **V 0.5.3 62aae15**
(`62aae152803a97022b02aac7528ad01ff333ccbe`) passes all twenty production builds with
`-ownership -gc none -no-skip-unused -W`, **154 behavior groups**,
**22 expected ownership rejections**, and
**21 imported positive controls**. Behavior suites, positive controls
and the combined twenty-module executable pass normal and ASAN/UBSAN runs.
Sanitizer leak detection is disabled; targeted checks cover native releases,
weak expiry, cancellation and thread affinity.

Owned jobs, named borrows, explicit clones and Arc/Weak handles preserve source
lifetimes. Native and missing sibling services have typed adapters. This batch
validates these modules and their combined example; full native feature
integration remains separate.

See the [batch guide and source-by-source table](translations/reports/top800_after400_batch17.md),
[aggregate receipt](translations/validation/top800_after400_batch17_validation.json),
[selection proof](translations/validation/top800_after400_batch17_selection_proof.json),
[toolchain record](translations/compiler_limitations/top800_after400_batch17_toolchain.md),
[publication proof](translations/validation/top800_after400_batch17_publication.json), and
[combined example](examples/top800_after400_batch17/main.v).
The [coverage inventory](translations/reports/top800_after400_batch17_coverage.json) records
**746/800 (93.25%)**, including concurrent sessions' additions.
Translations and corrections were pushed incrementally to `main`.

## Twenty-source ownership batch after rank 400 (batch 14)

This parallel batch completes **20 previously untranslated sources** at ranks
**418–599**, with ranks 1–400 excluded from the selection. The immutable
selection proof checks prior mappings, completion claims and reservations.
Complete production mappings cover **416 Rust functions**, **906 original
production comment tokens**, and **13,684 production-section Rust lines**.

| Rank | V module and adapter guide |
| ---: | --- |
| 418 | [editorsettingscontent](translations/mappings/settings/editorsettingscontent_adapters.md) |
| 434 | [editorrewrap](translations/mappings/editor/editorrewrap_adapters.md) |
| 438 | [languagemodelregistry](translations/mappings/llm/languagemodelregistry_adapters.md) |
| 450 | [languagemodelselector](translations/mappings/llm/languagemodelselector_adapters.md) |
| 451 | [editpredictionspec](translations/mappings/agent/editpredictionspec_adapters.md) |
| 458 | [securitymodal](translations/mappings/workspace/securitymodal_adapters.md) |
| 461 | [terminalthreadmetadata](translations/mappings/agent/terminalthreadmetadata_adapters.md) |
| 465 | [zedactions](translations/mappings/application/zedactions_adapters.md) |
| 477 | [togglebuttongroup](translations/mappings/ui/togglebuttongroup_adapters.md) |
| 486 | [shadowexample](translations/mappings/gpui/shadowexample_adapters.md) |
| 503 | [languageproto](translations/mappings/language/languageproto_adapters.md) |
| 517 | [gitstashpicker](translations/mappings/git/gitstashpicker_adapters.md) |
| 519 | [predictionscore](translations/mappings/agent/predictionscore_adapters.md) |
| 520 | [tabularheader](translations/mappings/ui/tabularheader_adapters.md) |
| 525 | [channelmodal](translations/mappings/collaboration/channelmodal_adapters.md) |
| 531 | [contextmenupreview](translations/mappings/ui/contextmenupreview_adapters.md) |
| 544 | [gitcommittooltip](translations/mappings/git/gitcommittooltip_adapters.md) |
| 551 | [jsonschemastore](translations/mappings/language/jsonschemastore_adapters.md) |
| 588 | [welcomepage](translations/mappings/workspace/welcomepage_adapters.md) |
| 599 | [predictionrepair](translations/mappings/agent/predictionrepair_adapters.md) |

Production-built, unmodified **V 0.5.3 2ca397c**
(`2ca397c45647f94f834dc5397c6f2c1c253552e0`) passes all twenty production builds
with `-ownership -gc none -no-skip-unused`, **180 behavior groups** normally
and under **ASAN/UBSAN**, **31 expected ownership rejections**, and **20 imported
positive controls** in both modes. These totals come from the twenty completed
module receipts. The fresh combined executable imports all twenty modules and
passes normal and sanitized builds and execution. The aggregate collector
verified every source, mapping, dependency, validation-input and compiler
fingerprint before that combined run.

The [committed coverage inventory](translations/reports/top800_after400_batch14_coverage.json)
records all twenty additions, increasing the completed ranked-source count from
**667/800** at this batch's baseline to **687/800 (85.875%)**. The existing
`buttonlike` module at rank **382** received one compiler-compatibility repair
needed by the new toggle-button port. Its seven behavior groups passed normally
and under ASAN/UBSAN, recorded separately in the
[dependency regression receipt](translations/reports/top800_after400_batch14_buttonlike_regression.json).
That repair is the only change to existing V production code in this batch and
does not add another translated source.

Owned values, named borrows, explicit clones, real Arc/Weak handles, cancellation
and native release hooks preserve the translated resource lifetimes. A confirmed
method-cleanup lookup mismatch in this compiler is handled with ordinary owning
helpers or explicit whole-owner cleanup. The compiler remains unmodified.
Targeted Arc-count, Weak-expiry and native-release regressions cover the affected
paths. ASAN leak detection is disabled; cleanup inside consuming standard-library
APIs and compiler-promoted heap wrappers remains outside those guarantees.
Missing native and sibling services retain typed adapter contracts; complete
native editor integration remains separate.

See the [batch guide and exact source mappings](translations/reports/top800_after400_batch14.md),
[aggregate receipt](translations/validation/top800_after400_batch14_validation.json),
[completed selection](translations/reports/top800_after400_batch14_selection.json),
[selection proof](translations/validation/top800_after400_batch14_selection_proof.json),
[toolchain record](translations/compiler_limitations/top800_after400_batch14_toolchain.md),
[publication proof](translations/validation/top800_after400_batch14_publication.json), and
[combined example](examples/top800_after400_batch14/main.v).
Publication identity is verified separately from recorded execution.

## Twenty ownership ports after rank 600

This batch completes **20 production sources that were untranslated at their
recorded selection baselines**: ranks
**617, 624 and 671**, plus **17 sources beyond rank 800** under the authorized
ranking extension. The first 600 entries and all pre-existing production V files
are unchanged. Existing partial ports at ranks 812, 815 and 818 were excluded.
The original top800.txt is an exact byte prefix of [top1000.txt](translations/rankings/top1000.txt).

The concurrent batch at [4aafd33](https://github.com/vlang/zed.v/commit/4aafd33702ff22283fa926bed3e01adb58e74db1) independently
added the same pinned rank 624 source as [sandboxsettingspage](modules/settings/sandboxsettingspage).
Both [sandboxsettings](modules/settings/sandboxsettings) and [sandboxsettingspage](modules/settings/sandboxsettingspage)
are retained as separate modules. This batch completes **20 source translations**,
contributing **19 additional unique Rust sources** relative to that concurrent batch.

The ports map **357 production functions**, retain **409 original
production comment tokens**, and cover **7,798 production-section Rust lines**.
Unmodified **V 0.5.3 de05a77** passed all production builds with ownership enabled,
**158 behavior groups**, **41 expected ownership rejections**, and
**20 public positive controls**. Behavior suites, positive controls, and
the combined twenty-module executable pass normal and ASAN/UBSAN runs.
Leak detection is disabled; targeted lifetime counters check native releases.

Owned jobs, Arc/Weak handles, explicit lifetimes and retaining diagnostic guards
preserve resource lifetimes. Missing native services have typed adapters.
See the [source-by-source report](translations/validation/after600_batch2_all_validation.md),
[combined receipt](translations/validation/after600_batch2_all_validation.json), and
[combined example](examples/after600_batch2_all/main.v).
These links report validation; publication status is recorded separately.

## Twenty ownership ports after rank 700

This parallel batch completes **20 previously untranslated sources**, selected
strictly from ranks **701–800**. It maps **405 production functions**, retains
**322 original production comment tokens**, and covers **9,380 production-section
Rust lines**. The immutable selection proof confirms no earlier translation,
completion claim or reservation at the selection baseline.

Unmodified **V 0.5.3 6e6cd11**
(`6e6cd114a0c0e26da3b296a75299bcf7b47a3fef`) passes all twenty production builds
with `-ownership -gc none -no-skip-unused`, **114 behavior groups**, **28 expected
ownership rejections**, and **20 positive ownership controls**. Behavior suites,
positive controls and the combined twenty-module executable pass ASAN/UBSAN.
Leak detection is disabled; targeted lifetime tests verify shared owners,
borrowed storage, one-shot sends, callbacks, native handles and cancellation.

Native and missing sibling services have typed integration boundaries. The report
also records the accepted generic-lifetime probe in `projecttaskstore`, V's Unicode
13 grapheme-table scope, and unavailable specialized TOML adapters.

See the [source-by-source report](translations/validation/top800_after700_batch1_validation.md),
[collective receipt](translations/validation/top800_after700_batch1_validation.json),
[completed selection](translations/reports/top800_after700_batch1_selection.json),
[selection proof](translations/validation/top800_after700_batch1_selection_proof.json),
[publication proof](translations/validation/top800_after700_batch1_publication.json), and
[combined example](examples/top800_after700_batch1/main.v).
Ports and corrections were pushed incrementally to `main`, preserving concurrent commits.

## Translation coverage

V translations using ownership mode for Zed production code. The
[committed coverage snapshot](translations/reports/top800_after400_batch16_coverage.json) records
**747 of 800 ranked Rust sources (93.375%)**, including
**399 of the first 400 (99.75%)**
and **199 of the first 200 (99.5%)**.
Each counted source has accepted primary function mappings, completion evidence
and committed V production code. Relative to the immutable 707-source baseline,
batch 16 contributes twenty unique translations and concurrent work contributes
twenty more. All baseline covered sources remain covered.

[top800.txt](translations/rankings/top800.txt) extends the pinned ranking without changing any byte of
its original [top400.txt](translations/rankings/top400.txt) prefix. The ranking is based on Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`; [provenance](translations/reports/top800_ranking.json)
verifies all 800 blob identities, byte sizes and line counts.

The [project-wide LOC report](translations/reports/top800_after400_batch1_progress_after.md)
counts **1,887,166 Rust lines** and **1,151,715 V lines**
at V source snapshot `722d11b05cf0dd6c7c10f12d30dd044e874a767f`. Of the V total,
**851,778 lines** are production code and adapters;
tests, comment archives and examples are reported separately. These source
measurements describe source coverage. A complete native editor still requires
the documented external-service integration.

The first one hundred source files are split into ninety-nine modules: `acpthread`, `conversation`, `workspace`, `lspstore`, `gitpanel`, `editorelement`, `agentpanel`, `gitstore`, `settingspage`, `outlinepanel`, `editorcore`, `gpuiwindow`, `nativeagent`, `acpv1`, `devcontainer`, `zedapp`, `agentthread`, `markdownview`, `projectsearch`, `workspacepane`, `acpv2`, `gitgraph`, `projectpanel`, `sidebar`, `multibuffer`, `worktree`, `settingsui`, `workspacepersistence`, `bedrock`, `zetaprompt`, `blockmap`, `languagebuffer`, `lspcommand`, `editorsplit`, `buffersearch`, `vimmotion`, `openaicompletion`, `vimhelix`, `macoswindow`, `threadmetadatastore`, `bufferdiff`, `contextmenu`, `gpuilist`, `displaymap`, `markdownpreview`, `hoverpopover`, `keymapeditor`, `migrator`, `collabpanel`, `zedfs`, `editprediction`, `terminalview`, `utilpaths`, `vimcommand`, `waylandclient`, `terminalpanel`, `randomizedelementtree`, `remoteservers`, `x11client`, `editfiletool`, `terminalelement`, `gpuiapp`, `collabrpc`, `gpuiplatform`, `debuggersession`, `editorgit`, `semantictokens`, `terminaltool`, `pythonlang`, `vimobject`, `openlistener`, `hyperlinks`, `contextserveroauth`, `cloudmodels`, `columnarselection`, `editorselection`, `gpuijournal`, `actionlog`, `buffercodegen`, `inlayhints`, `projectcore`, `gitrepository`, `messageeditor`, `worktreepicker`, `hoverlinks`, `terminalcore`, `gpuidiv`, `textbuffer`, `branchpicker`, `settingsstore`, `agentserverstore`, `recentprojects`, `editorinput`, `editoritems`, `completionprovider`, `geometry`, `visualtestrunner`, `wgpurenderer`, and `remotessh`. The sixth file, `ThreadView`, extends the existing `conversation` module. Ranks 102–106 add the `inlaymap`, `filefinder`, `keymapfile`, `elicitation`, and `editoreditprediction` modules.

[top 200.txt](<top 200.txt>) records the **200 largest eligible Rust source files**, including byte sizes, line counts, and the pinned source revision. It replaces `top50.txt` and preserves the original first 100 ranks. The current coverage ledger records **199 of 200 files (99.5% of the list)**. Regenerate it from a full or sparse checkout with `python3 scripts/rank_rust_sources.py /path/to/zed --revision 1ee5d079e0c70319134f3579db345be210b808bb --limit 200 > "top 200.txt"`.

## Remaining top400 ownership audit

The confirmed remaining five entries within ranks 1–300 are handled by this
batch. `autoupdate`, `vimsurround`, `greptool` and `writefiletool` now have complete
source/comment audits and fresh ownership validation: **79
functions/declarations**, **195 original comment tokens**,
**57 behavior groups** normally and under ASAN/UBSAN,
**9 intended ownership rejections**, and
**4 positive controls** normally and sanitized.
These finish and repair existing implementations; the prior ten-file batch is
not counted again.

Rank 128's `sandboxendtoend` is an explicitly **partial** harness translation,
with operational bypass probes excluded. It passes its separate scoped tests
but remains outside completed coverage. The combined five-module executable
passes normally and sanitized using unmodified **V 0.5.3 a35accb**.
Accepted top400 coverage is **399/400**; rank **128** remains incomplete.

See the [report](translations/validation/top400_batch13_validation.md),
[aggregate receipt](translations/validation/top400_batch13_validation.json),
[publication proof](translations/validation/top400_batch13_publication.json),
[selection](translations/reports/top400_batch13_selection.json), and
[coverage audit](translations/reports/top400_batch13_coverage.json). Native services use typed
adapter contracts; full platform integration remains separate.

## Twelfth ten-file ownership batch within ranks 1–300

This parallel batch adds `lspcore`, `waylandwindow`, `languagecore`, `fakegitrepo`,
`worktreestore`, `workspaceitem`, `randomizedelementtreebench`, `windowswindow`,
`agentserveracp` and `dapcommand` at ranks **101, 119, 134, 213, 216, 217, 218,
222, 223 and 243**. Complete maps cover **1150 production
functions and declarations**, **791 original comment tokens**
and **18,001 production-section Rust lines**.

Unmodified **V 0.5.3 7f191cf** passed all production builds in
ownership mode, **196 behavior groups** normally and under
**ASAN/UBSAN**, **20 intended ownership rejections**,
and **10 positive controls** normally and sanitized.
The combined executable passes both modes. Frozen source, map, dependency and
compiler identities are rechecked; publication proof covers
**281 files**, with **125 named native-lifetime groups**.

Moves, explicit lifetimes, retained native owners, weak references and concrete
Drop cleanup preserve ownership. Typed adapters cover missing native services.
The full editor's native platform integration is outside these module tests.
See the [report](translations/validation/top400_batch12_validation.md),
[aggregate receipt](translations/validation/top400_batch12_validation.json),
[publication proof](translations/validation/top400_batch12_publication.json),
[selection](translations/reports/top400_batch12_selection.json),
[combined example](examples/top400_batch12/main.v) and
[coverage audit](translations/reports/top400_batch12_coverage.json).
Ports were pushed incrementally to `main`, preserving concurrent work.

## Eleventh ten-file ownership batch within ranks 1–300

This parallel batch adds `extensionsui`, `remoteservercore`, `debuggernewprocess`,
`textfinderdelegate`, `debuggervariablelist`, `editorcompletions`, `headlessproject`,
`panegroup`, `sandboxnet` and `settingscontent` at ranks **211, 212, 215, 224, 227,
228, 241, 268, 272 and 281**. Complete maps cover **449 production functions**,
**921 original comment tokens** and **15,869 production-section Rust lines**.

Unmodified **V 0.5.3 d2e47e4** passed all production builds in
ownership mode, **157 behavior groups** normally and under
**ASAN/UBSAN**, **26 intended ownership rejections**,
and **11 positive controls** normally and sanitized.
The combined executable passes both modes. Frozen source, map, dependency and
compiler identities are rechecked; publication proof covers
**209 files**, with **74 named native-lifetime groups**.

Moves, explicit lifetimes, real Arc/Weak owners and custom Drop cleanup preserve
ownership. Stable snapshots and retained render guards handle documented
aggregate-borrow limitations. Typed adapters cover missing native services.
See the [report](translations/validation/top400_batch11_validation.md),
[aggregate receipt](translations/validation/top400_batch11_validation.json),
[publication proof](translations/validation/top400_batch11_publication.json),
[selection](translations/reports/top400_batch11_selection.json),
[combined example](examples/top400_batch11/main.v) and
[coverage audit](translations/reports/top400_batch11_coverage.json).
Ports and reviewed corrections were pushed incrementally to `main`, preserving
concurrent work.

## Tenth ownership batch beyond rank 400

This parallel batch completes **20 previously untranslated sources** at ranks
424–694, with ranks 1–400 excluded. Complete maps cover **315 production
functions**, **592 original production comment tokens**, and **9,121
production-section Rust lines**. An immutable selection proof checks earlier
translations, claims, and reservations; concurrent after-700 work is preserved.

Unmodified **V 0.5.3 e34fe25** passes all production declarations with
`-ownership -gc none -no-skip-unused`, **169 behavior groups** normally and
under **ASan/UBSan**, **26 exact-line negative ownership/API checks**, and
**20 imported positive controls** in both modes. The combined example
imports all twenty modules and passes fresh normal and sanitized builds/runs.
The aggregate receipt rechecks all module/dependency/map/compiler fingerprints.

Owned moves, named views, real Arc/Weak owners, and explicit native cleanup
preserve the translated lifetimes. Owned snapshots and scoped setters avoid
confirmed interior-reference escape gaps in current V. Tests cover task and
stream lifetimes, weak workspace/callback behavior, watcher teardown, nested
request data, and native release counts. Global leak scanning is disabled;
resource claims use the documented targeted lifetime checks. Missing native
services have typed integration contracts.

See the [source-by-source report](translations/validation/top800_after400_batch10_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch10_validation.json),
[completed selection](translations/reports/top800_after400_batch10_selection.json),
[selection proof](translations/validation/top800_after400_batch10_selection_proof.json), and
[combined example](examples/top800_after400_batch10/main.v).
Ports and reviewed corrections were pushed incrementally to `main`.

## Ninth ownership batch beyond rank 400

Batch nine completes **20 previously untranslated sources**, with ranks 1–400
excluded. Complete primary maps cover **295 production functions/declarations**,
**366 original production comment tokens**, and **8,173 production-section Rust
lines**. An immutable baseline proof checks prior maps, claims and reservations.

Unmodified **V 0.5.3 f0140dc** (`f0140dc66b0050276277e580f5a06c3cc7e2b730`) passes
all twenty production builds with `-ownership -gc none -no-skip-unused`,
**114 behavior groups** normally and under **ASAN/UBSAN**,
**23 expected ownership rejections**, and **21 imported positive controls** in
both modes. The combined executable imports all twenty modules and passes fresh
normal and sanitized builds/runs. The aggregate receipt verifies the current
file, dependency, map and compiler identities of the collected module gates.

Moves, named borrows, real Arc/Weak owners and explicit native cleanup preserve
ownership. Targeted regressions verify task cancellation/detachment, retained
cache owners, repeated logging refreshes, GPU resource release and native SQLite
allocation cleanup. Global leak scanning is disabled; resource claims use the
documented owner-count and native-lifetime checks. Missing services have typed
adapters, with Histogram, tokenizer and rectangle-packing boundaries stated
explicitly in the module notes.

See the [source-by-source report](translations/validation/top800_after400_batch9_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch9_validation.json),
[completed selection](translations/reports/top800_after400_batch9_selection.json),
[selection proof](translations/validation/top800_after400_batch9_selection_proof.json),
[publication proof](translations/validation/top800_after400_batch9_publication.json),
[coverage snapshot](translations/reports/top800_after400_batch9_top800_coverage.json) and
[combined example](examples/top800_after400_batch9/main.v).
Publication verification matches **153 files across 21 module/dependency scopes**
to the validated source and input fingerprints. The coverage snapshot accepts
all twenty batch sources and includes other concurrent completed work.
Ports and reviewed corrections were pushed incrementally to `main`, preserving
concurrent work.

## Eighth ownership batch beyond rank 400

Batch eight completes **20 previously untranslated sources**, all after rank 400,
with **256 production functions or declarations**,
**474 original comment tokens** and
**7,558 production-section Rust lines**. Immutable baseline
proof checks prior source maps, claims and reservations; ranks 1–400 were excluded.

Unmodified **V 0.5.3 325230c** (`325230cf47b32d3c5f76c079227d0c9e88d5dbc5`) passes all
twenty production builds with `-ownership -gc none -no-skip-unused`,
**104 behavior groups** normally and under **ASAN/UBSAN**,
**23 expected ownership rejections**, and
**21 positive ownership controls** normally and sanitized.
The fresh combined executable imports all twenty modules and passes both modes.

Owned inputs and tasks, named borrows, actual Arc/Weak owners, retained native
values and concrete cleanup preserve the covered lifetimes. SQLite columns use
owning snapshots to remain valid after stepping or native statement destruction.
Global leak scanning is disabled; targeted lifetime checks cover native owners,
subscriptions and callback guards. Missing native and sibling services have
documented typed adapters.

See the [source-by-source report](translations/validation/top800_after400_batch8_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch8_validation.json),
[completed selection](translations/reports/top800_after400_batch8_selection.json),
[selection proof](translations/validation/top800_after400_batch8_selection_proof.json),
[publication proof](translations/validation/top800_after400_batch8_publication.json),
[coverage snapshot](translations/reports/top800_after400_batch8_top800_coverage.json) and
[combined example](examples/top800_after400_batch8/main.v).
Ports and reviewed corrections were pushed incrementally to `main`, preserving
concurrent work. Full native application integration remains documented per module.

## Seventh ownership batch beyond rank 400

Batch seven completes **20 previously untranslated sources**, all after rank 400,
with **283 production functions or declarations**, **647 original
production comment tokens** and **6,593 production-section Rust lines**.
Immutable baseline proof checks prior maps, manifest claims and reservations;
the first 400 ranked sources were excluded.

Unmodified **V 0.5.3 a35accb** (`a35accb759f533730a9bc88cec2f921c88437d80`)
passes all twenty production builds with `-ownership -gc none -no-skip-unused`,
**163 behavior groups** normally and under **ASAN/UBSAN**,
**22 intended ownership rejections**, **20 imported positive controls**,
and the fresh combined executable normally and sanitized. Actual Arc/Weak owners,
owned tasks, retained views and concrete cleanup preserve the covered lifetimes.
Global leak scanning is disabled; targeted native-resource tests check release.
Missing native/sibling dependencies have typed adapters.

See the [source-by-source report](translations/validation/top800_after400_batch7_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch7_validation.json),
[selection proof](translations/validation/top800_after400_batch7_selection_proof.json),
[publication proof](translations/validation/top800_after400_batch7_publication.json),
[completed selection](translations/reports/top800_after400_batch7_selection.json) and
[combined example](examples/top800_after400_batch7/main.v).
Ports and reviewed corrections were pushed incrementally to `main`, preserving
concurrent work. Native application integration remains documented per module.

## Sixth ownership batch beyond rank 400

Batch six completes **20 previously untranslated sources**, all after rank 400,
with **203 production functions**, **347 original production comment
tokens** and **5,449 production-section Rust lines**. A separate immutable-Git
selection proof confirms that none of these sources had prior maps or reservations
at the starting commit; the first 400 ranked sources were excluded.

Unmodified **V 0.5.3 a5b2a54**
(`a5b2a54c070d4ff25ba55bb79d3db2d30cd965e0`) passes all twenty production
builds with `-ownership -gc none -no-skip-unused`, **164 behavior groups**
normally and under **ASAN/UBSAN**, **26 intended ownership rejections**,
**20 imported positive controls**, and a fresh combined twenty-module
executable normally and sanitized. Actual Arc/Weak owners, owned callback
captures, explicit cleanup and retained immutable views handle the reviewed
ownership paths. Leak scanning is disabled; targeted lifetime tests verify the
affected native/shared owners. Missing native services have typed adapters.

See the [source-by-source report](translations/validation/top800_after400_batch6_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch6_validation.json),
[selection proof](translations/validation/top800_after400_batch6_selection_proof.json),
[publication proof](translations/validation/top800_after400_batch6_publication.json),
[completed selection](translations/reports/top800_after400_batch6_selection.json) and
[combined example](examples/top800_after400_batch6/main.v).
Completed ports and reviewed fixes were pushed incrementally to `main`, preserving
concurrent work. Native application integration remains documented per module.

## Twenty more ownership ports beyond rank 400

Batch five completes **20 previously untranslated sources** at ranks
**745, 749, 750, 752, 753, 755, 758, 761, 762, 764, 768, 769, 771, 772, 775, 776, 778, 784, 797, 798**. Ranks 1–400 were excluded. Exact source maps cover
**418 production functions or required declarations**, **274 original
production comment tokens**, and **8,257 production-section Rust lines**.

Unmodified **V 0.5.3 7f191cf** (`7f191cfec4a8ec331110b5d2b7d513b8bd8f893f`) passes all twenty
production builds with `-ownership -gc none -no-skip-unused`, **160 behavior groups**
normally and under **ASAN/UBSAN**, **54 exact-line ownership rejections**,
**20 positive ownership controls**, and a fresh combined twenty-module executable
normally and sanitized. Actual Arc/Weak owners, explicit borrowed lifetimes,
owned deferred tasks, and concrete cleanup preserve the reviewed ownership paths.
Typed adapters document missing native/editor services.

See the [source-by-source report](translations/validation/top800_after400_batch5_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch5_validation.json),
[publication proof](translations/validation/top800_after400_batch5_publication.json),
[completed selection](translations/reports/top800_after400_batch5_selection.json), and
[combined example](examples/top800_after400_batch5/main.v).
The report records two Apache-2.0 source modules and eighteen GPL-3.0-or-later
source modules. Completed ports and review fixes were pushed incrementally
to `main`, preserving concurrent work.

## Twenty ownership ports beyond rank 400

This parallel batch completes **20 previously untranslated sources** at ranks
**660, 664, 670, 678, 688, 709, 712, 746, 748, 754, 763, 774, 777, 785,
789, 791, 792, 795, 799, and 800**. Ranks 1–400 were excluded. Exact source maps
cover **395 production functions or required declarations**, **542 original
production comment tokens**, and **7,835 production-section Rust lines**.

Unmodified **V 0.5.3 f9a823f** (`f9a823fc87d0aaeb822ae0cb6bbb0303c3b9b770`) passes all twenty
production builds with `-ownership -gc none -no-skip-unused`, **126 behavior groups**
normally and under **ASAN/UBSAN**, **50 exact-line ownership rejections**,
**20 positive ownership controls**, and a fresh combined twenty-module executable
normally and sanitized. Actual Arc/Weak ownership, checked borrowed getters,
non-Copy scalar markers, and explicit generic cleanup preserve the reviewed
ownership paths. Typed adapters document missing native/editor services.

See the [source-by-source report](translations/validation/top800_after400_batch4_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch4_validation.json),
[publication proof](translations/validation/top800_after400_batch4_publication.json),
[completed selection](translations/reports/top800_after400_batch4_selection.json), and
[combined example](examples/top800_after400_batch4/main.v).
The report records the six Apache-2.0 source modules and fourteen GPL-3.0-or-later
source modules. Completed ports and review corrections were pushed incrementally
to `main`, preserving concurrent work.

## Third ownership batch beyond rank 400

This parallel batch adds `vscodethemeconverter`, `filterlanguages`, `gpuiqueue`,
`customhighlights`, `canonicalpath`, `forgejohost`, `excerptranges`, `apcacontrast`,
`utilmarkdown`, and `mermaidaccentcolors` at ranks **714, 715, 724, 741, 760, 765,
781, 786, 794, and 796**. All ten were previously untranslated and unreserved;
the first 400 ranked sources are outside this batch. Maps cover **121 production
functions**, **380 original production comment tokens**, and **3,672 production-section Rust lines**.

Unmodified **V 0.5.3 d2e47e4**
(`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`) passed all ten complete production
builds with `-ownership -gc none -no-skip-unused`, **99 behavior groups** normally
and under **ASAN/UBSAN**, **24 intended ownership rejections**, and **11 positive
ownership controls** normally and sanitized. Exact source, map, fixture, compiler
and dependency hashes are rechecked before fresh combined normal/sanitized runs.
The combined executable exercises all ten public APIs together.

Moves, explicit borrows/lifetimes, actual Arc/Weak owners and native Drop cleanup
preserve the translated ownership paths. Resource checks cover descriptor
closure, final queue release, payload destruction and task cancellation.
Retained immutable storage handles current compiler borrow-checking gaps.
Typed adapters document missing native/editor services. Linux native behavior
is validated; other native targets remain documented integration boundaries.

See the [source-by-source report](translations/validation/top800_after400_batch3_validation.md),
[aggregate receipt](translations/validation/top800_after400_batch3_validation.json),
[publication proof](translations/validation/top800_after400_batch3_publication.json),
[completed selection](translations/reports/top800_after400_batch3_selection.json), and
[combined example](examples/top800_after400_batch3/main.v).
Completed modules were pushed incrementally to `main`, preserving concurrent work.


## Tenth ten-file ownership batch within ranks 1–300

This parallel batch adds `ratepredictionmodal`, `webevents`, `lsplogview`,
`mentionset`, `dbrooms`, `gituiinit`, `debuggerbreakpointlist`, `uidatatable`,
`themecontent`, and `gpuistylemacros` at ranks **214, 229, 232, 239, 245, 247,
252, 253, 262, and 279**. All ten were previously untranslated primary sources
within the requested rank limit. Maps cover **411 production functions**,
**772 original comment tokens**, and **14,745 production-section Rust lines**.

Unmodified **V 0.5.3 9631b42**
(`9631b42b5dff41be739e6666d33bdee515bc45b1`) passed all ten full production
builds with `-ownership -gc none -no-skip-unused`, **98 behavior groups**
normally and under **ASAN/UBSAN**, **17 intended ownership rejections**, and
**10 positive ownership controls** normally and sanitized. The combined
ten-module executable links every production declaration and passes normally
and under sanitizers. Final aggregation rechecks exact frozen source/map
hashes; publication verification checks **117 files** against the committed tree.

Moves, explicit borrows and lifetimes, actual Arc/Weak owners, owned pending
tasks and deterministic native cleanup preserve the translated ownership
paths. Runtime tests cover cancellation, expired weak captures, retained table
callbacks, database rollback/locks, loading contexts and image paste. Theme
regressions cover shared-name consumption, rounding overflow, option omission
and ignored JSON validation. Missing external services have typed adapters.

See the [source-by-source report](translations/validation/top400_batch10_validation.md),
[aggregate receipt](translations/validation/top400_batch10_validation.json),
[publication proof](translations/validation/top400_batch10_publication.json),
[completed selection](translations/reports/top400_batch10_selection.json),
[combined example](examples/top400_batch10/main.v), and
[top400 coverage audit](translations/reports/top400_batch10_coverage.json).
Completed modules were pushed incrementally to `main`, preserving concurrent work.


## Ten ownership ports from the expanded top800 ranking

This batch adds `terminalpathtarget`, `cppconfig`, `vscodetasks`, `gpuicrategraph`,
`platformscheduler`, `terminalupdates`, `tabstop`, `patternextraction`,
`agenttemplates`, and `utilarchive` at ranks **420, 569, 610, 699, 726, 730, 735,
738, 757, and 790**. All were previously untranslated primary sources at ranks
400 or higher. Maps preserve **67 production functions**, **90 original
production comment tokens**, and **1,343 inventoried production-section Rust lines**.

Unmodified **V 0.5.3 9631b42**
(`9631b42b5dff41be739e6666d33bdee515bc45b1`) passed the complete collective gate:
all ten production builds with `-ownership -gc none -no-skip-unused`,
**88 behavior groups** normally and under **ASAN/UBSAN**,
**22 exact-line ownership rejections**, **10 imported positive
controls** normally and sanitized, and the combined ten-module executable
normally and sanitized. Published-file verification checks **80 files across
all ten module scopes** against the collective receipt.

Moves, explicit lifetimes, real Arc/Weak owners and native Drop cleanup retain
source ownership. Owned copies and retained adapter owners avoid the current
compiler's unchecked projected-reference and retained-string-borrow cases.
Resource counters and Weak-expiry tests cover native engine release, task
cancellation, timer captures and archive cleanup. Typed adapters define missing
native and sibling services; unconnected operations fail explicitly.

See the [source-by-source report](translations/validation/top800_after400_batch1_validation.md),
[collective receipt](translations/validation/top800_after400_batch1_validation.json),
[publication proof](translations/validation/top800_after400_batch1_publication.json),
[completed selection](translations/reports/top800_after400_batch1_selection.json),
[combined example](examples/top800_after400_batch1/main.v), and
[project LOC and coverage](translations/reports/top800_after400_batch1_progress_after.md).
Completed ports and review corrections were pushed incrementally to `main`,
preserving the concurrent session's work within ranks 1–300.


## Final nine ownership ports after rank 300

This batch completes `x11clipboard`, `outlinepicker`, `gpuikeymap`,
`listdirectorytool`, `vimrepeat`, `windowspsec`, `ioswindow`, `webwindow`, and
`rulesskillsmigration` at ranks **305, 320, 327, 343, 346, 362, 370, 371, and 375**.
All ranks 301–400 now have accepted completed primary translations. Five existing
ports were audited and corrected; four new ports were added. Source maps cover
**301 production functions**, **675 source comment tokens** and
**6,299 production-section lines**. Ranks 1–300 were left to the other session.

Unmodified **V 0.5.3 4399ee9** (`4399ee9ac51b7d200bcb90e54b2765259e325021`) passed all nine
complete production builds with `-ownership -gc none -no-skip-unused`,
**149 behavior groups** normally and under **ASAN/UBSAN**, **28
intended ownership rejections**, **9 imported positive controls**, and
the combined nine-module executable normally and sanitized. Moves, explicit
lifetimes, native Arc/Weak owners, owned pending tasks and deterministic native
cleanup preserve the reviewed ownership paths. Typed adapters cover missing
native services; live editor integration remains separate.

See the [source-by-source report](translations/validation/top400_after300_batch9_validation.md),
[collective receipt](translations/validation/top400_after300_batch9_validation.json),
[publication proof](translations/validation/top400_after300_batch9_publication.json),
[completed selection](translations/reports/top400_after300_batch9_selection.json),
[combined example](examples/top400_after300_batch9/main.v), and
[project LOC and coverage](translations/reports/top400_after300_batch9_progress_after.md).
Ports and review corrections were pushed incrementally to `main`, preserving
the concurrent session's work.

## Eighth ten-file ownership batch after rank 300

This parallel batch adds `gpuientitymap`, `editsession`, `diagnosticsview`,
`acpterminal`, `editorfold`, `appletext`, `diffmultibuffer`, `terminalalacritty`,
`wasmhost`, and `replsession` from previously untranslated ranks **315, 325, 330,
335, 340, 359, 363, 365, 369, and 386**. Ranks 1–300 were excluded. Complete
source maps inventory **487 production functions**, **706 original comment
tokens**, and **10,995 lines in the inventoried production sections**.

The collective gate passed with unmodified **V 0.5.3 d6a14ea**
(`d6a14ea71908a8e4c5910d8d3d9db99b004287ff`): ten complete production builds using
`-ownership -gc none -no-skip-unused`, **182 behavior groups**
normally and under **ASAN/UBSAN**, **34 intended ownership
rejections**, **10 imported positive controls**,
and the combined ten-module executable normally and sanitized.

Moves, lifetime-bound borrows, real Arc/Weak ownership, owned asynchronous work
and explicit native cleanup preserve source ownership. Source review and native
release tests cover deferred entity payloads, dirty-buffer one-shot cancellation,
font loading/shaping resources, pending diff navigation, serialized Wasm calls,
and REPL kernel/task lifetimes. Required typed adapters represent missing native
services. No compiler patch or historical pin was applied. Process-wide leak
scanning is disabled; targeted release counters and Weak expiry checks remain
enabled. Full editor integration requires the documented native adapters.

See the [source-by-source validation report](translations/validation/top400_after300_batch8_validation.md),
[collective receipt and fingerprints](translations/validation/top400_after300_batch8_validation.json),
[completed selection](translations/reports/top400_after300_batch8_selection.json),
[combined example](examples/top400_after300_batch8/main.v), and
[project-wide LOC and coverage snapshot](translations/reports/top400_after300_batch8_progress_after.md).
Completed ports and reviewed corrections were pushed incrementally to `main`,
preserving the other session's work within ranks 1–300.

## Eighth ten-file ownership batch within ranks 1–300

This parallel batch adds `dynamicregistration`, `ollamaprovider`, `gpuistyle`,
`replcell`, `gpuitext`, `gpuiscene`, `contextservermodal`, `gpuitextsystem`,
`highlightstree`, and `llmproviderspage` from previously untranslated ranks
**221, 230, 261, 266, 274, 276, 292, 294, 297, and 298**. Every rank is at most 300.
The complete source maps cover **503 production functions or required declarations**,
**832 original comment tokens**, and **13,296 production source lines**.

Unmodified **V 0.5.3 be3d523**
(`be3d523a9eab404589dd2c030fd717bd0def907b`) passed all ten complete production builds
with `-ownership -gc none -no-skip-unused`, **111 behavior groups** normally and
under **ASAN/UBSAN**, **27 intended ownership rejections**, **11 imported positive
controls** in both modes, and the combined ten-module executable normally and
sanitized. The compiler was refreshed through `scripts/update_v.sh`; no compiler
patches or historical pins were used.

Moves, explicit lifetimes, real Arc/Weak ownership, consuming asynchronous
continuations and native Drop cleanup preserve source ownership. Source review
and lifetime tests cover measurement reuse, painting resources, language-task
captures, rendered owners, configuration saves, diagnostic cancellation and
missing-glyph channel closure. Required typed adapters define missing native and
sibling services. Process-wide leak detection is disabled; exact native-release
and weak-expiry assertions remain enabled. Live editor integration requires the
corresponding native services.

See the [source-by-source report](translations/validation/top400_batch8_validation.md),
[complete receipt and fingerprints](translations/validation/top400_batch8_validation.json),
[completed selection](translations/reports/top400_batch8_selection.json), and
[combined example](examples/top400_batch8/main.v). Completed ports were pushed
incrementally to `main`, preserving concurrent work. Reproduce with
`V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch8.py --require-complete --sanitizers --jobs 2`
after refreshing the compiler.

## Seventh ten-file ownership batch within ranks 1–300

This parallel batch adds `skillcreatorpage`, `gpuitaffy`, `agentcontent`,
`editfileeval`, `dockertransport`, `editormouse`, `wasmwit`, `languageregistry`,
`taskinventory`, and `projectsearchcore` from previously untranslated ranks
**234, 242, 254, 255, 257, 278, 288, 290, 291, and 295**. Every selected rank is
at most 300. Exact-source maps cover **385 production functions or required
declarations**, **764 original comment tokens**, and **11,382 production lines**.

Unmodified **V 0.5.3 7fc5ca6**
(`7fc5ca674a0125a474fe0ad675900eb31a481c76`) passed all ten full production builds with
`-ownership -gc none -no-skip-unused`, **191 behavior groups**, **28 intended
ownership rejections**, **11 imported positive controls**, and the combined
ten-module compile/link/run. Focused ASAN checks passed **158 groups across
eight modules**, with compiler revisions and historical source fingerprints
recorded individually. Leak detection was disabled; focused native release,
cancellation and weak-owner expiry assertions remained active.

Moves, explicit lifetimes, real Arc/Weak owners, consuming continuations and
native Drop cleanup preserve ownership. Typed adapters define missing native
and sibling services. Reviews and tests cover asynchronous wakeups, queue
closure, remote cancellation, complete native paths/anchors/encodings, repeated
mouse-hint access and layout-cache ownership. The combined build exercises the
translated modules; a complete native editor still requires the documented
adapters.

See the [source-by-source report](translations/validation/top400_batch7_validation.md),
[complete receipt and fingerprints](translations/validation/top400_batch7_validation.json),
[completed selection](translations/reports/top400_batch7_selection.json),
[coverage ledger](translations/reports/top400_batch7_coverage.json), and
[combined example](examples/top400_batch7/main.v). Completed translations were
pushed incrementally to `main`.

## Seventh ten-file ownership batch after rank 300

This parallel batch adds `lsplogstore`, `daptransport`, `channelstore`, `userstore`,
`mediaplayback`, `dbchannels`, `breakpointstore`, `dbbuffers`, `dapstore`, and
`evalcli` from previously untranslated ranks **314, 319, 332, 333, 342, 368, 378,
380, 381, and 388**. Ranks 1–300 were excluded. The exact-source maps cover
**374 production functions**, **255 original comment tokens**, and **11,075
production source lines**, including evaluator code after its inline tests.

The collective gate passed with unmodified **V 0.5.3 a680a30**
(`a680a306a558db22a8263a05a618a10e111d3f69`): all ten production builds with
`-ownership -gc none -no-skip-unused`, **170 behavior groups** normally and under
**ASAN/UBSAN**, **30 intended ownership rejections**, **10 imported positive
controls**, and the combined ten-module executable normally and sanitized.

Moves, explicit lifetimes, real Arc/Weak owners, native Drop cleanup and owned
pending continuations preserve the source's ownership relationships. Cross-review
and release tests corrected Unicode whitespace trimming, both components of
protocol peer identity, microphone sender reservations and EOF, native capture
awaits, and cleanup on skipped or failed video frames. Typed host adapters define
missing native and sibling dependencies; full editor integration remains separate.

See the [source-by-source report](translations/validation/top400_after300_batch7_validation.md),
[complete receipt and fingerprints](translations/validation/top400_after300_batch7_validation.json),
[completed selection](translations/reports/top400_after300_batch7_selection.json), and
[combined example](examples/top400_after300_batch7/main.v). The report includes
reproduction commands and the tested workarounds for current compiler cleanup
and borrow-checking limitations. Completed ports were pushed incrementally to
`main` alongside the separate session working within ranks 1–300.

## Sixth ten-file ownership batch within ranks 1–300

This parallel batch adds `editormovement`, `opencodeprovider`, `lsplocations`, `agentuiinit`, `linuxsandboxpolicy`, `agentthreadimport`, `xaisubscribed`, `googleaiclient`, `utilcore`, and `projectsemantics` from ten previously untranslated primary sources at ranks **225–286**. Every rank is at most 300. The complete maps cover **381 production functions or required declarations and 631 exact source comment tokens**, including all production suffixes after inline tests.

Unmodified **V 0.5.2 1bb7dc1** (`1bb7dc1e0159a18ec032dca0f11efe6f75504382`) passed all ten complete `-ownership -gc none -no-skip-unused` production builds, **163 behavior groups**, **22 intended ownership rejections**, **10 imported positive controls**, and a combined executable linking every production declaration. Targeted AddressSanitizer runs passed **153 behavior groups across 9 modules** with leak detection disabled and native lifetime counters enabled.

Moves, explicit lifetimes, real Arc/Weak ownership, consuming asynchronous work and native Drop cleanup preserve ownership. Review verifies background-producer permit ownership, request metadata retention, timer wakes, borrowed-row escape rejection and exact native release. Required typed adapters define missing services. The report records the current compiler's mutable-iterator escape limitation and the remaining native integration work.

See the [source-by-source report](translations/validation/top400_batch6_validation.md), [complete execution receipt and fingerprints](translations/validation/top400_batch6_validation.json), [completed selection](translations/reports/top400_batch6_selection.json), and [combined example](examples/top400_batch6/main.v). Completed ports were pushed incrementally to `main`. Reproduce with `V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch6.py --require-complete --jobs 3` after refreshing the compiler through `scripts/update_v.sh`.

## Sixth ten-file ownership batch after rank 300

This parallel batch adds `entryviewstate`, `editorheader`, `imageviewer`, `toolchainselector`, `branchdiff`, `wasmhostv080`, `externalagents`, `copilotsignin`, `daplog`, `elementcore` from ten previously untranslated sources at
ranks **301, 311, 313, 321, 322, 351, 357, 360, 379, 391**. Ranks 1–300 were excluded. The complete maps cover
**430 production functions**, **247 original
comment tokens**, and **10,545 lines** in the covered production sections.

The collective gate passed with unmodified **V 0.5.2 6d98ebd**
(`6d98ebd4b2500a8a3916552cb74eeda432aeecff`): ten complete `-ownership -gc none -no-skip-unused`
production builds, **176 behavior groups** normally and under
**ASAN/UBSAN**, **29 intended ownership rejections**,
**10 imported positive controls**, and the combined ten-module
executable normally and sanitized. Moves, explicit lifetimes, real Arc/Weak
owners, native Drop cleanup and owned asynchronous/error captures preserve
ownership. Required typed adapters define the missing native dependencies.

See the [source-by-source report](translations/validation/top400_after300_batch6_validation.md),
[complete receipt and fingerprints](translations/validation/top400_after300_batch6_validation.json),
[selection manifest](translations/reports/top400_after300_batch6_selection.json), and
[combined example](examples/top400_after300_batch6/main.v). The report explains the concrete
source-review corrections, compiler workarounds and native-integration limits,
including disabled process-wide leak scanning and separate native release tests.

## Fifth ten-file ownership batch after rank 300

This parallel batch adds `manageprofiles`, `threaditem`, `cloudprovider`, `divinspector`, `quickactionbar`, `prettierstore`, `threadsearchbar`, `predictionsetup`, `memoryview`, and `activityindicator` from ten previously untranslated sources at ranks **317, 329, 336, 338, 355, 361, 389, 392, 396, and 398**. Ranks 1–300 were excluded. The complete maps cover **224 production functions and 90 original comment tokens**, spanning **9,203 source lines** in the covered production sections.

The collective gate passed with unmodified **V 0.5.2 ea59386** and `-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`: ten full production builds, **118 behavior groups** normally and under **ASan/UBSan**, **23 intended ownership rejections**, **10 imported positive controls**, and the combined ten-module executable normally and sanitized. Real Arc/Weak owners, scoped borrows, consuming builders, owned asynchronous continuations and native Drop cleanup preserve ownership. Typed adapter contracts supply the missing native dependencies.

See the [source-by-source report](translations/validation/top400_after300_batch5_validation.md), [full validation receipt and fingerprints](translations/validation/top400_after300_batch5_validation.json), [selection manifest](translations/reports/top400_after300_batch5_selection.json), and [combined example](examples/top400_after300_batch5/main.v). The report records the compiler workarounds and native-integration limits, including disabled process-wide leak scanning and separate exact-release tests.

## Ten top400 ownership translations, all within ranks 1–300

This parallel batch adds `editorgitblame`, `agentdb`, `editorrunnables`, `rpcpeer`, `agentsandbox`, `prettiercore`, `iostextinput`, `reploutputs`, `openrouterprovider`, and `languagemodelcore` from ten previously untranslated primary sources. All selected ranks are at most 300 (actual range 249–296). The complete source maps cover **319 production functions or required declarations and 487 exact source comment tokens**. Completed modules were pushed incrementally to `main`.

Unmodified **V 0.5.2 f0cb403** (`f0cb403042fcf845468cbe6e5d2a9af3573db761`) passed all ten complete `-ownership -gc none -no-skip-unused` production builds, **108 behavior groups**, **18 intended ownership rejections**, **10 positive controls**, and a combined executable linking every production declaration from all ten modules. Targeted AddressSanitizer runs also passed 53 behavior groups across the database, runnable, OpenRouter and RPC ports; leak detection was disabled while native release and reference-count assertions remained enabled.

Moves, explicit lifetimes, real Arc/Weak owners, owned asynchronous captures and scoped native destruction preserve ownership. Required typed adapters define missing native and sibling services. The combined gate validates the translated modules; full editor and live native-service integration remain separate.

See the [source-by-source report](translations/validation/top400_batch5_validation.md), [complete receipt and file fingerprints](translations/validation/top400_batch5_validation.json), [completed selection](translations/reports/top400_batch5_selection.json), and [combined example](examples/top400_batch5/main.v). Reproduce with `V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch5.py --require-complete --jobs 3` after refreshing the compiler with `scripts/update_v.sh`.

## Ten more top400 ownership translations, ranks 235–395

This parallel batch adds `keystrokeinput`, `documentsymbols`, `tasksui`, `remoteconnections`, `devcontainerdocker`, `taskmodal`, `lspcommandselector`, `anthropicprovider`, `editordiagnostics`, and `textdiffview` from ten previously untranslated primary sources. The complete maps cover **226 production functions and trait declarations and 139 exact source comment tokens**, including the Anthropic production code after its inline test module. Completed translations were pushed incrementally to `main`.

Unmodified **V 0.5.2 03b6396**, revision `03b6396996becea6f8a2d9fbce698aa978dcd54c`, passed the complete `-ownership -gc none` gate: all production declarations, **189 behavior groups**, **18 intended ownership rejections**, **10 imported positive controls**, and a combined executable linking all ten modules with `-no-skip-unused`. Per-module ASan/UBSan runs passed on the separately recorded compiler revision `929a437`; leak detection was disabled, while native release counts and Weak-expiry assertions remained enabled.

Moves, explicit lifetimes, Arc/Weak identities, owning asynchronous captures and concrete destructors translate ownership. Regressions cover temporary guard cleanup, task cancellation, captured native owners, and debounce wake registration. Required typed adapters define the missing native and sibling services. This validates the ten translations and their combined executable; live service integration and the complete editor remain outside this batch.

See the [source-by-source report](translations/validation/top400_batch4_validation.md), [validation results and exact file fingerprints](translations/validation/top400_batch4_validation.json), and [completed selection manifest](translations/reports/top400_batch4_selection.json). Reproduce with `python3 scripts/validate_top400_batch4.py --require-complete --jobs 3` after building the latest compiler through `scripts/update_v.sh`.

## Fourth ten-file translation batch after rank 300

This parallel batch adds `openaiclient`, `pythondap`, `lmstudioprovider`, `protocore`, `proxyconnection`, `uitoggle`, `zetaprediction`, `profileselector`, `buttonlike`, and `projectundo` from previously untranslated ranks 303, 304, 310, 339, 352, 353, 364, 372, 382, and 385. The exact-source audit covers **310 function/trait mappings (296 bodies and 14 required declarations)** and preserves **656 production comment tokens**. Ranks 1–300 are outside this batch.

Unmodified **V 0.5.2 03b6396** (`03b6396996becea6f8a2d9fbce698aa978dcd54c`) passed all ten complete `-ownership -gc none -no-skip-unused` production builds, **145 behavior groups** normally and under ASan/UBSan, **24 intended ownership rejections**, **10 positive controls**, and the combined executable in both modes. Moves, lifetime-bound borrows, actual Arc/Weak owners, native release/cancellation hooks, and typed adapters preserve source ownership and missing-module boundaries. Native integration contracts remain explicit.

See the [batch report and reproduction commands](translations/validation/top400_after300_batch4_validation.md), [complete execution receipt](translations/validation/top400_after300_batch4_validation.json), [completed selection manifest](translations/reports/top400_after300_batch4_selection.json), and [combined example](examples/top400_after300_batch4/main.v). Completed ports were pushed incrementally to main.

## Third ten-file translation batch after rank 300

This batch adds `projectcontent`, `copilotpredictiondelegate`, `googlecompletion`, `compliancechecks`, `mistralprovider`, `bufferdiagnostics`, `clienttelemetry`, `modelselector`, `uniformlist` and `watcherdebug` from previously untranslated ranks 309, 318, 324, 349, 354, 376, 384, 387, 393 and 399. All **217 production functions and 630 source comment tokens** are mapped and preserved. Ranks 1–300 are outside this batch.

Unmodified **V 0.5.2 929a437** (`929a437f0278ec29a60348bfc04f629b09c28b30`) passed ten complete `-ownership -gc none -no-skip-unused` production builds, **103 behavior groups** normally and under ASan/UBSan, **24 intended ownership rejections**, **10 positive controls**, and the combined executable in both modes. Missing native services and sibling dependencies have typed adapters. See the [batch report](translations/validation/top400_after300_batch3_validation.md), [execution receipt](translations/validation/top400_after300_batch3_validation.json), and [selection manifest](translations/reports/top400_after300_batch3_selection.json).

## Ten more top400 ownership translations, ranks 220–390

This parallel batch adds `multiregion`, `vimsurround`, `greptool`, `hashedregions`, `acpthreadiff`, `gotoline`, `vimrepeat`, `eslintadapter`, `filecontent`, and `agenttoolpermissions`: **200 production functions and 595 exact source comment tokens** from ten previously untranslated files at pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Completed modules were pushed incrementally to `main`.

The complete local gate passed with unmodified **V 0.5.2 5f62b50**, revision `5f62b5079ebf2dea05773c4f9a606dced7345d60`: every production declaration under `-ownership -no-skip-unused`, **166 behavior groups**, **25 intended ownership rejections**, **10 positive controls**, and a combined ten-module executable. Moves, lifetime-bound borrows, real Arc/Weak captures, owning task payloads and explicit Drop cleanup preserve ownership. Documented compiler borrow-tracking gaps are covered by retained text/display owners, an owned marker snapshot, and the file reader's exclusive runtime lease guard. Missing services have typed integration contracts.

See the [source-by-source report](translations/validation/top400_batch3_validation.md), [validation results and fingerprints](translations/validation/top400_batch3_validation.json), and [selection manifest](translations/reports/top400_batch3_selection.json). Reproduce with `python3 scripts/validate_top400_batch3.py --require-complete --jobs 3` after refreshing the compiler through `scripts/update_v.sh`.

## Ten selected top400 ownership translations, ranks 238–375

This parallel batch adds `emmetext`, `writefiletool`, `vimpaste`, `outlinepicker`, `gpuianimation`, `gpuikeymap`, `cursoranimation`, `listdirectorytool`, `jsxautoclose`, and `rulesskillsmigration`: **164 production functions and 391 exact source comment tokens** from ten previously untranslated files at pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Completed modules were pushed incrementally to `main`.

The complete local gate passed with unmodified **V 0.5.2 d2f35cf**, revision `d2f35cf92381fa807eb2fb89546d975ba4397d34`: all production declarations under `-ownership -no-skip-unused`, **92 behavior groups**, **13 expected ownership rejections**, **10 positive controls**, and the combined ten-module executable. Moves, lifetime-bound borrows, real Arc/Weak captures, owned callable payloads and Drop cleanup preserve ownership. Missing native/sibling services have explicit typed adapter contracts.

See the [source-by-source report](translations/validation/top400_batch2_validation.md), [validation results and file fingerprints](translations/validation/top400_batch2_validation.json), and [selection manifest](translations/reports/top400_batch2_selection.json). Reproduce with `python3 scripts/validate_top400_batch2.py --require-complete --jobs 3` after building the latest compiler through `scripts/update_v.sh`.

## Ten ownership translations from ranks 201–210

The first batch from `top400.txt` translates ten previously unported pinned Zed sources into `linuxsandbox`, `predictioncli`, `uiscrollbar`, `acpconnection`, `devcontainerclient`, `vimsearch`, `openairesponses`, `threadworktreearchive`, `commandpalette`, and `workspacedock`. Their manifests map **569 production functions or trait declarations and 846 Rust comment tokens**, with **143 focused behavior groups**. The source audit checks source identity, complete mappings, target symbols, and preserved comments; source review and behavior tests separately support the local logic translation.

| Rank | Package | Functions | Comment tokens | Behavior groups |
| --- | --- | ---: | ---: | ---: |
| 201 | `linuxsandbox` | 42 | 269 | 13 |
| 202 | `predictioncli` | 24 | 65 | 13 |
| 203 | `uiscrollbar` | 102 | 71 | 12 |
| 204 | `acpconnection` | 106 | 109 | 19 |
| 205 | `devcontainerclient` | 62 | 11 | 19 |
| 206 | `vimsearch` | 15 | 59 | 14 |
| 207 | `openairesponses` | 17 | 25 | 12 |
| 208 | `threadworktreearchive` | 17 | 200 | 14 |
| 209 | `commandpalette` | 37 | 12 | 14 |
| 210 | `workspacedock` | 147 | 25 | 13 |

The ports preserve moves, lifetime-bound borrows, real Arc/Weak relationships, native Drop cleanup, and owned task/callback captures. Source-local state changes, serialization, branch decisions and asynchronous operation ordering execute in V. Typed missing-dependency adapters cover imported GPUI, OS, Git, filesystem, HTTP, database and executor services; the tests use controlled implementations of those contracts.

Each frozen manifest records a passing `-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel -no-skip-unused -shared` production build and its behavior groups both normally and under ASan/UBSan. Exact native-owner counts cover fixture resources on exercised completion, error and cancellation paths; process-wide leak scanning is disabled. Historical package results retain their actual compiler revisions. The collective run uses unmodified V **0.5.2 acdd8dc**, revision `acdd8dcec1588a9c2826ee44b5037ace0520e7ca`.

**All collective gates passed:** ten full production builds, 143 normal behavior groups, 143 ASan/UBSan behavior groups, the combined ten-module executable in both modes, 20 intended ownership rejections, and 10 positive controls run both normally and sanitized. Tested module files match published commit `5017fd5bd5e2d69c4139763229d83f87500fd757`. The coverage ledger records **213/400 (53.25%)**, including **196/200 (98.0%)** from the original list.

`top400.txt` extends the original size/path ranking at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 400 selected source blobs have verified bytes, lines and Git identities, and the first 200 rows plus header exactly preserve the unchanged `top 200.txt`. There were 1,921 eligible Rust files; the bounded fetch supplied 312 missing selected blobs, and ranks 201–210 were materialized for this batch. See [ranking provenance](translations/reports/top400_ranking.json).

Independent review corrected command-palette interception/link/action-clone callback order and added a regression. The verification tooling also distinguishes expected ownership-rejection JSON from runtime failures while requiring the intended fixture diagnostic, and runs positive controls under sanitizers.

Run `bash scripts/build_top400_batch1.sh` for the current-upstream gate. See [build entry point](scripts/build_top400_batch1.sh), [batch verifier](scripts/verify_top400_batch1.py), [source audit](scripts/audit_top400_batch1.py), [ownership controls](scripts/check_top400_batch1_ownership.py), and [coverage inventory](scripts/audit_top400_coverage.py). See the [batch report](translations/validation/top400_batch1_validation.md), [collective evidence](translations/validation/top400_batch1_validation.json), and refreshed [coverage ledger](translations/reports/top400_batch1_coverage.json). These results cover translated logic and adapter fixtures; live full-editor/native-service integration remains separate.

## Ten selected translations from ranks 111–143

Ten more previously untranslated sources within the first 150 ranks add
**1,046 production functions and 1,014 production comment entries** from Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. Translation proceeded in
parallel, and completed modules were pushed incrementally to `main`. Linux
platform and benchmark metrics retain Apache-2.0; the other eight ports retain
GPL-3.0-or-later.

| Rank | Rust source | V module and guide | Functions | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 111 | `crates/editor/src/display_map/fold_map.rs` | [`foldmap`](translations/mappings/editor/foldmap_adapters.md) | 86 | 53 | 16 | 2 / 1 |
| 113 | `crates/editor/src/navigation.rs` | [`editornavigation`](translations/mappings/editor/editornavigation_adapters.md) | 90 | 68 | 14 | 2 / 1 |
| 121 | `crates/workspace/src/multi_workspace.rs` | [`multiworkspace`](translations/mappings/workspace/multiworkspace_adapters.md) | 124 | 155 | 15 | 2 / 1 |
| 124 | `crates/remote/src/remote_client.rs` | [`remoteclient`](translations/mappings/remote/remoteclient_adapters.md) | 107 | 83 | 11 | 2 / 1 |
| 129 | `crates/client/src/client.rs` | [`collabclient`](translations/mappings/collaboration/collabclient_adapters.md) | 83 | 63 | 17 | 3 / 1 |
| 132 | `crates/rope/src/rope.rs` | [`textrope`](translations/mappings/text/textrope_adapters.md) | 137 | 65 | 13 | 2 / 1 |
| 138 | `crates/gpui_linux/src/linux/platform.rs` | [`linuxplatform`](translations/mappings/platform/linuxplatform_adapters.md) | 108 | 82 | 30 | 2 / 1 |
| 141 | `crates/language/src/syntax_map.rs` | [`syntaxmap`](translations/mappings/language/syntaxmap_adapters.md) | 91 | 64 | 20 | 3 / 1 |
| 142 | `crates/workspace/src/notifications.rs` | [`workspacenotifications`](translations/mappings/workspace/workspacenotifications_adapters.md) | 104 | 46 | 12 | 2 / 1 |
| 143 | `crates/bench_metrics/src/bench_metrics.rs` | [`benchmetrics`](translations/mappings/telemetry/benchmetrics_adapters.md) | 116 | 335 | 11 | 2 / 1 |

The [manifest](translations/reports/top200_batch_111_143/source_manifest.json),
[source audit](translations/reports/top200_batch_111_143/source_audit.json),
[batch report](translations/validation/top200_batch_111_143/validation.md) and
[validation record](translations/validation/top200_batch_111_143/validation.json) record exact source
coverage, ownership adaptations, module fingerprints and publication commits.
All production declarations compile with `-ownership -W -gc none -no-parallel`
and `-no-skip-unused`, using GCC and unmodified **V 0.5.2 e35f54e** revision
`e35f54e0b45fc5cfdd5300b29e91a4e329649269`.

**159 behavior groups, 22 exact-line ownership
rejection fixtures and 10 native positive controls pass.** All
behavior suites, native positive controls and the
[combined executable](examples/top200_batch_111_143/main.v) run under ASan and
UBSan. General leak detection is disabled; actual native-release counts, Arc
counts and Weak expiry check resource lifetimes and failure/cancellation cleanup.

Real shared owners, consumed task captures, concrete destructors and
lifetime-bound borrows translate Rust ownership. Retained syntax-layer views
accommodate a current compiler limitation without patching the compiler.
Typed adapters cover missing sibling and native services; native editor
integration remains required. Guides document internal array substitutions and
their complexity differences.

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_111_143.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_111_143.py --sanitizers
```

The [coverage ledger](translations/reports/top200_batch_111_143/coverage.json) now records
**196 of the first 200 ranked sources (98.0%)**, preserving the previous
186-source ledger and excluding unfinished reservations. Remaining first-200
ranks are **101, 119, 128 and 134**. Concurrent work above rank 200 is preserved
and is outside this ledger.

## Ten selected translations from ranks 115–149

Ten previously untranslated files within the first 150 ranks add **544 production
functions and 507 production comment entries**. Parallel translation and independent
source/ownership review used Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`; completed modules were pushed incrementally
to `main`. All ten source crates use GPL-3.0-or-later.

| Rank | Rust source | V module and guide | Functions | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 115 | `crates/zed/src/main.rs` | [`zedbootstrap`](translations/mappings/application/zedbootstrap_adapters.md) | 40 | 83 | 14 | 2 / 1 |
| 116 | `crates/vim/src/vim.rs` | [`vimcore`](translations/mappings/vim/vimcore_adapters.md) | 58 | 151 | 17 | 2 / 1 |
| 120 | `crates/extension_host/src/extension_host.rs` | [`extensionhost`](translations/mappings/extensions/extensionhost_adapters.md) | 53 | 50 | 20 | 2 / 1 |
| 123 | `crates/repl/src/notebook/notebook_ui.rs` | [`notebookui`](translations/mappings/terminal/notebookui_adapters.md) | 78 | 74 | 11 | 3 / 1 |
| 127 | `crates/edit_prediction_ui/src/edit_prediction_button.rs` | [`editpredictionbutton`](translations/mappings/agent/editpredictionbutton_adapters.md) | 24 | 4 | 8 | 2 / 1 |
| 133 | `crates/agent_ui/src/agent_diff.rs` | [`agentdiff`](translations/mappings/agent/agentdiff_adapters.md) | 73 | 13 | 9 | 2 / 1 |
| 139 | `crates/editor/src/code_context_menus.rs` | [`codecontextmenus`](translations/mappings/editor/codecontextmenus_adapters.md) | 66 | 80 | 28 | 2 / 1 |
| 140 | `crates/debugger_ui/src/debugger_panel.rs` | [`debuggerpanel`](translations/mappings/debugger/debuggerpanel_adapters.md) | 54 | 8 | 9 | 2 / 1 |
| 145 | `crates/editor/src/display_map/wrap_map.rs` | [`wrapmap`](translations/mappings/editor/wrapmap_adapters.md) | 61 | 32 | 11 | 2 / 1 |
| 149 | `crates/agent_ui/src/inline_assistant.rs` | [`inlineassistant`](translations/mappings/agent/inlineassistant_adapters.md) | 37 | 12 | 13 | 2 / 1 |

The [source manifest](translations/reports/top200_batch_115_149/source_manifest.json),
[source audit](translations/reports/top200_batch_115_149/source_audit.json),
[batch report](translations/validation/top200_batch_115_149/validation.md) and
[validation record](translations/validation/top200_batch_115_149/validation.json) record exact source
coverage, adapter contracts, tested fingerprints and compiler flags. All production
declarations build with `-ownership -W -gc none -no-skip-unused` and GCC using
unmodified V 0.5.2 revision `23293ee891d89a0355bf73c5c7255b38773e0be7`.
**140 behavior groups, 21 ownership rejection fixtures
and 10 native positive controls pass.** Behavior, positive controls
and the [combined executable](examples/top200_batch_115_149/main.v) run under both
ASan and UBSan. General leak detection is disabled; exact native-release and Arc
counts check documented resource lifetimes, cancellation and error cleanup.

Real owning requests/tasks, Arc/Weak captures, lifetime-bound borrows and concrete
destructors preserve Rust ownership relationships. Named reply cleanup and safe
optional-owner accessors accommodate current compiler limitations without compiler
patches. Typed missing-service adapters return explicit unavailable errors; native
GPUI/editor/platform integration remains required.

Reproduce with the latest unmodified compiler:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_115_149.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_115_149.py --sanitizers
```

The [coverage snapshot](translations/reports/top200_batch_115_149/coverage.json) records
**186 of 200 sources (93.0%)** at reviewed remote
revision `dc3fac8d58b11d1cac5bc6f096b3c0ca3f7d9c1b`, preserving prior snapshots and excluding unfinished
reservations.

## Third ownership batch after rank 150

Ten previously untranslated sources after rank 150 add **726 production
functions and 730 real comment tokens**. Parallel implementation and independent
review used the pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`; completed modules were published
incrementally to `main`.

| Rank | Rust source | V module and guide | Functions | Comment tokens |
| ---: | --- | --- | ---: | ---: |
| 157 | `crates/sum_tree/src/sum_tree.rs` | [`sumtree`](translations/mappings/foundation/sumtree_adapters.md) | 81 | 76 |
| 160 | `crates/project/src/context_server_store.rs` | [`contextserverstore`](translations/mappings/project/contextserverstore_adapters.md) | 55 | 132 |
| 162 | `crates/gpui_windows/src/direct_write.rs` | [`directwrite`](translations/mappings/platform/directwrite_adapters.md) | 71 | 37 |
| 166 | `crates/debugger_ui/src/session/running.rs` | [`debuggerrunning`](translations/mappings/debugger/debuggerrunning_adapters.md) | 70 | 12 |
| 168 | `crates/picker/src/picker.rs` | [`picker`](translations/mappings/ui/picker_adapters.md) | 112 | 184 |
| 176 | `crates/project/src/buffer_store.rs` | [`bufferstore`](translations/mappings/project/bufferstore_adapters.md) | 74 | 23 |
| 182 | `crates/gpui_apple/src/metal_renderer.rs` | [`metalrenderer`](translations/mappings/platform/metalrenderer_adapters.md) | 52 | 116 |
| 187 | `crates/call/src/call_impl/room.rs` | [`callroom`](translations/mappings/collaboration/callroom_adapters.md) | 66 | 28 |
| 189 | `crates/gpui_windows/src/events.rs` | [`windowsevents`](translations/mappings/platform/windowsevents_adapters.md) | 75 | 108 |
| 191 | `crates/vim/src/state.rs` | [`vimstate`](translations/mappings/vim/vimstate_adapters.md) | 70 | 14 |

All ten production modules compile with `-ownership -no-skip-unused -W -gc none`
and GCC. **107 behavior groups, four ownership rejection cases and one positive
control pass** using unmodified upstream V 0.5.2 revision
`7dc68cf26611dce23b75b477a7632761786fae58`. The all-module
[combined executable](examples/top200_after150_batch3/main.v) passes normally
and with ASan and UBSan on that same compiler.

Per-module sanitizer validation covers **107 ASan groups and 30 UBSan groups**.
Those runs retain their actual upstream compiler revisions: `369a19248` for
seven modules and `38400776` for `contextserverstore`, `picker` and `callroom`.
UBSan covers `contextserverstore`, `bufferstore` and `callroom`. Leak detection
is disabled; exact owner-count and native-release assertions check documented
resource lifetimes, early errors and cancellation.

Ownership uses explicit apostrophe lifetimes, real `sync.arc.Arc`/`Weak` owners,
consumed task and action payloads, and concrete destructors. `sumtree` retains
persistent copy-on-write nodes. Missing sibling and native functions have typed
adapters; native GPUI, Windows, Apple Metal, filesystem, network and media
integration remains separate. The [batch report](translations/reports/top200_after150_batch3.md),
[source audit](translations/reports/top200_after150_batch3_source_audit.json) and
[validation record](translations/validation/top200_after150_batch3_validation.json) document the
contracts, compiler adaptations, commands and 122 verified file hashes.

Reproduce the production, behavior, ownership and source-audit gates with:

```sh
ZED_SOURCE_DIR=/path/to/pinned/zed bash scripts/build_top200_after150_batch3.sh
```

The script refreshes unmodified upstream V when `V_COMPILER` is unset. The
[coverage snapshot](translations/reports/top200_after150_batch3_coverage.json) preserves the
152-source baseline, adds these ten distinct sources, and incorporates ten
completed concurrent translations: **172 of 200 sources (86.0%)**. Ranks
170, 175, 196 and 199 are the remaining uncovered sources after rank 150 in
that snapshot. In-progress reservations are not counted.

## Ten selected translations from ranks 110–165

This batch translates ten previously uncovered sources at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, using parallel implementation and independent
source/ownership review. It adds **488 production functions and 868 production
comment entries**. All code was published incrementally to `main`.

| Rank | Rust source | V module and guide | Functions | Comments |
| ---: | --- | --- | ---: | ---: |
| 110 | `crates/call_hierarchy/src/call_hierarchy.rs` | [`callhierarchy`](translations/mappings/lsp/callhierarchy_adapters.md) | 49 | 1 |
| 112 | `crates/fs/src/fs_watcher.rs` | [`fswatcher`](translations/mappings/storage/fswatcher_adapters.md) | 61 | 134 |
| 117 | `crates/openai_subscribed/src/openai_subscribed.rs` | [`openaisubscribed`](translations/mappings/llm/openaisubscribed_adapters.md) | 47 | 63 |
| 118 | `crates/language_models/src/provider/llama_cpp.rs` | [`llamacpp`](translations/mappings/llm/llamacpp_adapters.md) | 53 | 72 |
| 125 | `crates/vim/src/normal.rs` | [`vimnormal`](translations/mappings/vim/vimnormal_adapters.md) | 23 | 50 |
| 126 | `crates/agent_ui/src/config_options.rs` | [`agentconfigoptions`](translations/mappings/agent/agentconfigoptions_adapters.md) | 46 | 7 |
| 130 | `crates/edit_prediction_cli/src/split_commit.rs` | [`splitcommit`](translations/mappings/agent/splitcommit_adapters.md) | 33 | 141 |
| 131 | `crates/git_ui/src/commit_view.rs` | [`commitview`](translations/mappings/git/commitview_adapters.md) | 58 | 41 |
| 146 | `crates/gpui/src/profiler.rs` | [`gpuiprofiler`](translations/mappings/gpui/gpuiprofiler_adapters.md) | 79 | 233 |
| 165 | `crates/anthropic/src/anthropic.rs` | [`anthropicclient`](translations/mappings/llm/anthropicclient_adapters.md) | 39 | 126 |

The [source manifest](translations/reports/top200_batch_110_165/source_manifest.json),
[source audit](translations/reports/top200_batch_110_165/source_audit.json),
[validation report](translations/validation/top200_batch_110_165/validation.md) and
[machine-readable results](translations/validation/top200_batch_110_165/validation.json) record exact
source coverage and tested files. All ten production modules build with every
declaration enabled. **96 behavior groups, 18 ownership rejection fixtures and
10 native positive controls pass**, using unmodified V 0.5.2 revision `369a19248be1d70ae9f36d0c5473496f9df6024f`
with `-ownership -W -gc none` and GCC. Every behavior group, every positive control
and the [combined executable](examples/top200_batch_110_165/main.v) pass under
both ASan and UBSan. Leak detection is disabled; exact native-release and shared
owner-count assertions cover documented resource lifetimes.

Real moves, lifetime-bound borrows, Arc/Weak sharing, native lock owners and
resource destructors preserve the Rust ownership contracts. Typed adapters cover
missing sibling and native functions, with explicit unavailable errors. Complete
GPUI/native editor integration remains separate. Unicode classification and
32-grapheme truncation use the pinned Rust/dependency tables; 766 official
extended-grapheme vectors pass. The profiler is Apache-2.0; the other nine ports
are GPL-3.0-or-later, with preserved Unicode dependency notices.

Reproduce with the latest unmodified upstream compiler:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_110_165.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_110_165.py --sanitizers
```

The [new coverage snapshot](translations/reports/top200_batch_110_165/coverage.json) preserves the
152 baseline sources, adds these ten, and includes 8 completed concurrent
translations, giving **170 of 200 sources (85.0%)** at the recorded revision.

## Second ownership batch after rank 150

Ten more sources from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` add **508 production functions and
528 real comment tokens**. Selection excluded the first 150 ranks. The
[batch report](translations/reports/top200_after150_batch2.md) and
[validation record](translations/validation/top200_after150_batch2_validation.json) describe the
source mappings, executable local behavior, ownership and imported adapters.

| Rank | V module | Ownership and source records | Functions | Comment tokens |
| ---: | --- | --- | ---: | ---: |
| 158 | [`copilotchat`](modules/agent/copilotchat) | [Guide](translations/mappings/agent/copilotchat_adapters.md) · [Map](translations/mappings/agent/copilotchat_translation.json) | 62 | 23 |
| 164 | [`threadsarchive`](modules/agent/threadsarchive) | [Guide](translations/mappings/agent/threadsarchive_adapters.md) · [Map](translations/mappings/agent/threadsarchive_translation.json) | 62 | 7 |
| 169 | [`inlineprompt`](modules/agent/inlineprompt) | [Guide](translations/mappings/agent/inlineprompt_adapters.md) · [Map](translations/mappings/agent/inlineprompt_translation.json) | 57 | 10 |
| 171 | [`selectionscollection`](modules/editor/selectionscollection) | [Guide](translations/mappings/editor/selectionscollection_adapters.md) · [Map](translations/mappings/editor/selectionscollection_translation.json) | 78 | 51 |
| 172 | [`pullexamples`](modules/agent/edit_prediction/pullexamples) | [Guide](translations/mappings/agent/pullexamples_adapters.md) · [Map](translations/mappings/agent/pullexamples_translation.json) | 37 | 14 |
| 180 | [`noderuntime`](modules/runtime/noderuntime) | [Guide](translations/mappings/runtime/noderuntime_adapters.md) · [Map](translations/mappings/runtime/noderuntime_translation.json) | 56 | 76 |
| 183 | [`copilotclient`](modules/agent/edit_prediction/copilotclient) | [Guide](translations/mappings/agent/copilotclient_adapters.md) · [Map](translations/mappings/agent/copilotclient_translation.json) | 32 | 6 |
| 188 | [`titlebar`](modules/workspace/titlebar) | [Guide](translations/mappings/workspace/titlebar_adapters.md) · [Map](translations/mappings/workspace/titlebar_translation.json) | 25 | 16 |
| 194 | [`nativeviews`](modules/platform/macos/nativeviews) | [Guide](translations/mappings/platform/nativeviews_adapters.md) · [Map](translations/mappings/platform/nativeviews_translation.json) | 50 | 285 |
| 195 | [`cosmictext`](modules/platform/graphics/cosmictext) | [Guide](translations/mappings/platform/cosmictext_adapters.md) · [Map](translations/mappings/platform/cosmictext_translation.json) | 49 | 40 |

All ten production modules and **82 focused behavior groups passed** using
unmodified upstream V **0.5.2**, revision
`872062401080747fab42125f2c7c1867e331ec78`, with ownership checking enabled.
Production builds use `-no-skip-unused`; the recorded flags also include `-ownership -W -gc none` and GCC.
The combined native executable passed with all ten modules imported and
`-no-skip-unused` enabled. Three ownership rejection checks also passed.

Per-module sanitizer runs cover **82 AddressSanitizer groups** and **31
UndefinedBehaviorSanitizer groups**. ASan used compiler revision `ec332e49`
except for `pullexamples` and `nativeviews`, which used `87206240`. UBSan covers
`pullexamples`, `copilotchat` and `copilotclient`. Leak detection was disabled;
separate exact owner-count assertions check retained native resources and
captured Arc payloads. The validation record preserves the full revisions,
flags and scope.

The [combined example](examples/top200_after150_batch2/main.v) and
[production and behavior script](scripts/build_top200_after150_batch2.sh)
provide batch entry points. With a pinned Rust checkout, run
`ZED_SOURCE_DIR=/path/to/pinned/zed bash scripts/build_top200_after150_batch2.sh`
from the repository root; it refreshes upstream V when `V_COMPILER` is unset.
The [source audit](scripts/audit_top200_after150_batch2.py) checks pinned blobs,
function mappings and real Rust comment tokens, excluding inline tests.

The [new coverage ledger](translations/reports/top200_after150_batch2_coverage.json) preserves
the earlier 142 covered ranks and adds these ten distinct sources, giving
**152 of 200 files (76.0%)**. This measures translated ranked source files;
typed native-service adapters and complete editor integration remain separate.

## Ten selected translations from ranks 114–163

These ten files were untranslated at selection commit
`f830033321023dd8dd4247c8743593815d832ced`. Parallel translation and independent
reviews used Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

| Rank | Rust source | V module and guide | Translated behavior | Production functions | Comment entries |
| ---: | --- | --- | --- | ---: | ---: |
| 114 | `crates/anthropic/src/completion.rs` | [`anthropiccompletion`](translations/mappings/llm/anthropiccompletion_adapters.md) | Request conversion, prompt caching, event mapping and compaction | 12 | 50 |
| 122 | `crates/agent_skills/agent_skills.rs` | [`agentskills`](translations/mappings/agent/agentskills_adapters.md) | Skill loading, discovery, watches, built-ins, metadata and share URLs | 39 | 267 |
| 135 | `crates/editor/src/display_map/tab_map.rs` | [`tabmap`](translations/mappings/editor/tabmap_adapters.md) | Tab expansion, coordinates, chunks, cursors and incremental edits | 40 | 60 |
| 136 | `crates/agent_settings/src/agent_settings.rs` | [`agentsettings`](translations/mappings/agent/agentsettings_adapters.md) | Models, profiles, prompts, regex rules and permission settings | 38 | 70 |
| 137 | `crates/agent/src/tool_permissions.rs` | [`toolpermissions`](translations/mappings/agent/toolpermissions_adapters.md) | Command/path normalization, rules and decision precedence | 13 | 116 |
| 144 | `crates/agent/src/tools/read_file_tool.rs` | [`readfiletool`](translations/mappings/agent/readfiletool_adapters.md) | Permission flow, text/image/PDF handling and bounded file results | 11 | 92 |
| 147 | `crates/gpui/src/key_dispatch.rs` | [`keydispatch`](translations/mappings/gpui/keydispatch_adapters.md) | Dispatch trees, node reuse, key sequences, replay and listeners | 36 | 76 |
| 148 | `crates/language/src/language_settings.rs` | [`languagesettings`](translations/mappings/language/languagesettings_adapters.md) | Global/local resolution, overrides, merges and file-type globs | 22 | 246 |
| 150 | `crates/settings_json/src/settings_json.rs` | [`settingsjson`](translations/mappings/settings/settingsjson_adapters.md) | JSONC edits, key ranges, arrays, indentation and duplicate keys | 13 | 31 |
| 163 | `crates/dev_container/src/devcontainer_json.rs` | [`devcontainerjson`](translations/mappings/project/devcontainerjson_adapters.md) | Configuration decoding, merges, substitution and lifecycle commands | 27 | 15 |

The [exact-source manifest](translations/reports/top200_batch_114_163/source_manifest.json) and
[source audit](translations/reports/top200_batch_114_163/source_audit.json) account for all
**251 production functions and 1,023 production comment entries**. Inline Rust
test modules are excluded consistently with the ranking. Focused V behavior
tests and ownership rejection fixtures are included separately.

Owned requests, tasks, collections and results move. Shared profiles, service
handles, snapshots and provider state retain real `sync.arc.Arc` owners;
borrowed views use explicit lifetimes. Unique text and native resources have
actual destruction. Where the current compiler cannot track a reference inside
a returned aggregate, the public API returns owned text or retains its backing
owner. Compile-failure fixtures check real moves and escaping borrows, and
positive controls check explicit clones and retained owners.

All ten production modules compile with every declaration enabled. The
[combined executable](examples/top200_batch_114_163/main.v) imports all ten,
checks retained owners and releases, and exercises the typed missing-service
boundary. The [validation report](translations/validation/top200_batch_114_163/validation.md)
records native builds, behavior groups, ownership diagnostics, sanitizer scope,
and compiler adaptations. Missing sibling/native functions have typed adapters;
complete GPUI, filesystem, protocol and parser integration remains separate.
The regex/glob adapters require PCRE2 development headers and `libpcre2-8`.

Validation uses unmodified upstream V **0.5.2**, revision
`23a9611d80cba890032708cc9743e115eca3b13e`, with `-ownership -W -gc none` and
GCC. This records the tested compiler; refresh upstream V for new builds.
Reproduce all gates, including the combined executable, with:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
python3 scripts/audit_top200_batch_114_163.py /path/to/pinned/zed
python3 scripts/validate_top200_batch_114_163.py --sanitizers
```

Use repeatable `--module NAME` arguments for individual modules, or
`--combined-only` for just the combined executable. Each compiler invocation uses
a separate temporary directory to avoid malformed cached generic headers.

The **142-source coverage snapshot** also incorporates the separately published
ranks 167 (`copilotmodel`), 186 (`lspbutton`), 190 (`worktreeservice`) and 197
(`projectsettings`), which were absent from the older 128-source ledger. The
[snapshot ledger](translations/reports/top200_batch_114_163/coverage.json) counts each ranked
Rust source once, including rank 200's overlapping V ports.

## Ownership translations after rank 150

This batch covers ten sources from the pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, with the first 150 ranks excluded.
The [batch report](translations/reports/top200_after150_batch.md) links the source mappings,
ownership and adapter contracts, and validation records.

| Rank | V module |
| ---: | --- |
| 156 | [`hangdetector`](modules/gpui/hangdetector) |
| 159 | [`bracketcolorization`](modules/editor/bracketcolorization) |
| 167 | [`copilotmodel`](modules/agent/copilotmodel) |
| 177 | [`mermaid`](modules/ui/mermaid) |
| 184 | [`chatcompletion`](modules/llm/chatcompletion) |
| 186 | [`lspbutton`](modules/language/lspbutton) |
| 190 | [`worktreeservice`](modules/git/worktreeservice) |
| 197 | [`projectsettings`](modules/project/projectsettings) |
| 198 | [`pendingkeystrokes`](modules/vim/pendingkeystrokes) |
| 200 | [`promptformat`](modules/agent/edit_prediction/promptformat) |

Run the [production and behavior build script](scripts/build_top200_after150.sh)
with `bash scripts/build_top200_after150.sh`. It refreshes upstream V when
`V_COMPILER` is unset, compiles with `-ownership`, executes the focused suites,
and runs the [ownership rejection checks](scripts/check_top200_after150_ownership.py).
Run the [source audit](scripts/audit_top200_after150.py) with
`python3 scripts/audit_top200_after150.py /path/to/pinned/zed` to verify source
identity, production function coverage, and preserved comments.

Ranks **167, 186, 190 and 197** add four unique Rust sources to the historical
[128-source coverage ledger](translations/reports/top200_batch_161_200/coverage.json).
Concurrent publications add ranks **114, 122, 135–137, 144, 147, 150 and 163**.
The [coverage snapshot](translations/reports/top200_after150_coverage.json) records the resulting
**141 unique sources** at the reviewed commit. Rank 200 is counted once across
its two V modules. Validation in this batch report covers the ten modules above.

## Ten selected translations from ranks 161–200

This batch translates the production code from ten previously untranslated
sources at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
The module links describe ownership, external adapters and validation scope.

| Rank | Rust source | V module and guide | Translated behavior | Production functions | Comment entries |
| ---: | --- | --- | --- | ---: | ---: |
| 161 | `crates/languages/src/go.rs` | [`golang`](translations/mappings/language/golang_adapters.md) | gopls discovery/install, labels, diagnostics and Go tasks | 23 | 15 |
| 173 | `crates/gpui/src/text_system/line_wrapper.rs` | [`linewrapper`](translations/validation/line_wrapper_validation.md) | Wrapping, indentation, truncation and text-run splicing | 18 | 64 |
| 174 | `crates/edit_prediction_metrics/src/reversal.rs` | [`editreversal`](translations/validation/edit_reversal_validation.md) | Edit normalization, history filtering and reversal metrics | 26 | 13 |
| 178 | `crates/languages/src/typescript.rs` | [`typescriptlang`](translations/mappings/language/typescriptlang_adapters.md) | Language-server discovery/install, labels, settings and package tasks | 23 | 3 |
| 179 | `crates/gpui/src/text_system/line.rs` | [`textline`](translations/validation/text_line_validation.md) | Shaped-line splitting, cursors, backgrounds and decorations | 19 | 67 |
| 181 | `crates/shell_command_parser/src/shell_command_parser.rs` | [`shellcommandparser`](translations/mappings/tasks/shell_command_parser_adapters.md) | AST traversal, normalization, prefixes and expansion classification | 51 | 31 |
| 185 | `crates/theme/src/default_colors.rs` | [`defaultcolors`](translations/mappings/theme/default_colors_adapters.md) | All 33 palettes and light/dark theme assignments | 39 | 10 |
| 192 | `crates/acp_thread/src/mention.rs` | [`acpmention`](translations/mappings/agent/acp_mention_adapters.md) | Mention URIs, path/URL handling, labels, links and JSON | 28 | 47 |
| 193 | `crates/settings/src/vscode_import.rs` | [`vscodeimport`](translations/mappings/settings/vscodeimport_adapters.md) | JSONC settings parsing, typed conversion and default filtering | 46 | 25 |
| 200 | `crates/edit_prediction_cli/src/format_prompt.rs` | [`formatprompt`](translations/mappings/agent/format_prompt_adapters.md) | Prompt/response formatting, excerpts, history and context budgets | 18 | 50 |

The [exact-source manifest](translations/reports/top200_batch_161_200/source_manifest.json)
records **291 production functions and 325 production comment entries**, their
source blobs, translated function mappings and excluded inline test ranges.
The source audit checks every function mapping against production V code and
checks preserved or V-adapted comment text. All ten production builds and
**67 behavior groups passed**; the [validation report](translations/validation/top200_batch_161_200/validation.md)
records compiler flags, ownership results, sanitizer scope and adapter limits.
Focused behavior suites exercise local algorithms and adapter contracts. The **13 ownership rejection cases
with paired positive controls** cover real module APIs, including use after
move and borrowed views escaping their owners.

Owned strings, collections, task payloads and returned aggregates move in V.
Borrowed APIs use reference receivers and explicit lifetimes for escaping
views; retained shared resources use real `sync.arc.Arc` owners. All
source-local logic remains implemented. Typed placeholders describe missing
sibling and native services, including language-server/process execution,
font measurement and painting, shell AST parsing, diff engines, project
services and prompt backends. Focused tests supply those external fixtures;
full native editor integration remains work for the documented adapters.

The validation toolchain is unmodified upstream V **0.5.2**, source revision
`94e0969dbedad6922644123ceaf18ee55919e719`. This records the compiler used for the
batch; refresh upstream V for new work. From the repository root, reproduce
the production builds, behavior tests, source audit and ownership checks with:

```sh
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"

bash scripts/build_top200_batch_161_200.sh
python3 scripts/audit_top200_batch_161_200.py /path/to/pinned/zed
python3 scripts/check_top200_batch_ownership.py --positive-controls
```

Use a Zed checkout containing the pinned source revision for the audit. The
build script compiles every production declaration with
`-ownership -W -gc none -no-skip-unused -shared`, then compiles and executes the
focused behavior suites. It runs modules sequentially and accepts module names
to restrict a run. The ownership gate uses `-ownership -W -gc none -check` and
requires each rejection to occur at the marked source line for its intended
reason. Results are written to `build/top200_batch/` and
`build/top200_batch_ownership/`.

At this earlier batch's publication, five additional sources had been
published concurrently: rank **156**
([`hangdetector`](translations/mappings/gpui/hangdetector_adapters.md)), rank **159**
([`bracketcolorization`](translations/mappings/editor/bracketcolorization_adapters.md)), rank **177**
([`mermaid`](translations/mappings/ui/mermaid_adapters.md)), rank **184**
([`chatcompletion`](translations/mappings/llm/chatcompletion_adapters.md)), and rank **198**
([`pendingkeystrokes`](translations/mappings/vim/pendingkeystrokes_adapters.md)). They were included in
that **128-source historical snapshot** and have separate module validation
records. The [coverage ledger](translations/reports/top200_batch_161_200/coverage.json) preserves
the counted ranks and reviewed remote revision for that snapshot. A concurrently
published `promptformat` module also translated rank 200; that source was counted
once. The current total above includes the four later sources.

## Translations of ranks 151–155

These five additions skip the first 150 ranked sources, which are handled separately.
They use the pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

| Rank | Rust source | V module | Production functions | Rust comment lines |
| --- | --- | --- | ---: | ---: |
| 151 | `crates/editor/src/code_lens.rs` | [`codelens`](modules/editor/codelens) | 17 | 15 |
| 152 | `crates/git_ui/src/project_diff.rs` | [`projectdiff`](modules/git/projectdiff) | 57 | 18 |
| 153 | `crates/markdown/src/parser.rs` | [`markdownparser`](modules/ui/markdownparser) | 12 | 59 |
| 154 | `crates/sandbox/src/macos_seatbelt.rs` | [`macosseatbelt`](modules/sandbox/macosseatbelt) | 6 | 206 |
| 155 | `crates/vim/src/visual.rs` | [`vimvisual`](modules/vim/vimvisual) | 15 | 58 |

The batch translates **107 production function bodies and 356 Rust comment lines**.
The source-local Seatbelt directory closure and all 19 policy string blocks are
also retained. Inline test modules and the two guarded ProjectDiff test helpers
are excluded according to the list's scope.

Owned tasks and returned aggregates move; retained resources use real
`sync.arc` owners and weak handles; borrowed APIs use references and explicit
lifetimes where needed. The Seatbelt configuration file is a single `Drop`
owner that closes and removes its temporary file. Missing native and sibling
services use typed placeholders with explicit dependency failures. The ports
are not yet wired into a complete native editor.

See the [source manifest](translations/reports/ranks_151_155/source_manifest.json), the
[publication and validation status](translations/validation/ranks_151_155/validation.md), and the
module guides for [code lenses](translations/mappings/editor/code_lens_adapters.md),
[project diff](translations/mappings/git/project_diff_adapters.md),
[Markdown parsing](translations/mappings/ui/markdown_parser_adapters.md),
[Seatbelt](translations/mappings/sandbox/macos_seatbelt_adapters.md), and
[Vim visual mode](translations/mappings/vim/vim_visual_adapters.md).

The translations were pushed at the user's direction without waiting for CI
or test completion. A successful final compile or test run is not claimed.
The prepared build command is:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/build_ranks_151_155.sh
```

## New translations beyond rank 100

| Rank | Rust source | V module | Production bodies | Interface declarations | Comments |
| --- | --- | --- | ---: | ---: | ---: |
| 102 | `crates/editor/src/display_map/inlay_map.rs` | [`inlaymap`](modules/editor/inlaymap) | 57 | 0 | 42 |
| 103 | `crates/file_finder/src/file_finder.rs` | [`filefinder`](modules/search/filefinder) | 86 | 0 | 83 |
| 104 | `crates/settings/src/keymap_file.rs` | [`keymapfile`](modules/settings/keymapfile) | 54 | 2 | 98 |
| 105 | `crates/agent_ui/src/conversation_view/elicitation.rs` | [`elicitation`](modules/agent/elicitation) | 48 | 0 | 4 |
| 106 | `crates/editor/src/edit_prediction.rs` | [`editoreditprediction`](modules/editor/editoreditprediction) | 60 | 0 | 26 |
| 107 | `crates/sandbox/src/sandbox.rs` | [`sandbox`](modules/sandbox/sandbox) | 52 | 0 | 355 |
| 108 | `crates/languages/src/rust.rs` | [`rustlang`](modules/language/languages/rustlang) | 35 | 0 | 36 |
| 109 | `crates/gpui/src/gestures.rs` | [`gpuigestures`](modules/gpui/gpuigestures) | 36 | 0 | 221 |

The keymap translation includes JSONC parsing, partial-load error handling, action sequences, schema construction, binding edits, and filesystem fallback tasks. All source-local logic and production comments have indexed mappings; missing GPUI, settings text-editing, asset, and filesystem services have typed adapters. See the [adapter and ownership guide](translations/mappings/settings/keymap_file_adapters.md) and [executed validation record](translations/validation/keymap_file_validation.json).

The inlay-map translation implements incremental synchronization, UTF-8/UTF-16 coordinate mapping and clipping, biased inlays, transform patches, rows, styled chunks, and REPL/color rendering decisions. Immutable views retain real shared owners so they remain valid after their source scope ends. See the [adapter and ownership guide](translations/mappings/editor/inlay_map_adapters.md), including the compiler restriction on discarded owning tuple slots, and the [executed validation record](translations/validation/inlay_map_validation.json). Run `V_COMPILER=/path/to/v bash scripts/test_inlay_map.sh`, `V_COMPILER=/path/to/v python3 scripts/check_inlay_map_ownership.py`, and `V_COMPILER=/path/to/v bash scripts/sanitize_inlay_map.sh` for this port.

The elicitation translation preserves ordered form defaults, snapshot/stale-submission handling, aggregate field validation, Unicode numeric trimming, card render decisions, URL/event ordering, and the full preview catalogue. Retained cards own immutable snapshots and real Arc editor/handler identities. See the [adapter and ownership guide](translations/mappings/agent/elicitation_adapters.md) and [validation record](translations/validation/elicitation_validation.json). Run `V_COMPILER=/path/to/v bash scripts/test_elicitation.sh` and `V_COMPILER=/path/to/v bash scripts/sanitize_elicitation.sh`.

The file-finder translation implements query parsing and Unicode normalization, history and search ranking, cancellation and stale-result checks, exact-path resolution, multi-selection, opening/split/preview policies, and render/action descriptions. Retained views own snapshots; native hosts, targets, weak identities, atomic flags, and resolution tickets use real ownership. See the [adapter guide](translations/mappings/search/file_finder_adapters.md) and [22-group validation record](translations/validation/file_finder_validation.json). Run `V_COMPILER=/path/to/v bash scripts/test_file_finder.sh` and `V_COMPILER=/path/to/v bash scripts/sanitize_file_finder.sh`.

The editor-prediction translation covers provider settings and subscriptions, context and selection gates, full/word/line acceptance, cursor jumps and scroll restoration, inlay/highlight state, popover layout and rendering, and owned file-open continuations. See the [adapter and ownership guide](translations/mappings/editor/editor_edit_prediction_adapters.md) and [validation record](translations/validation/editor_edit_prediction_validation.json). Run `V_COMPILER=/path/to/v bash scripts/test_editor_edit_prediction.sh` and `V_COMPILER=/path/to/v bash scripts/sanitize_editor_edit_prediction.sh`.

Across these five sources, the exact-source audit covers **305 function bodies, two interface declarations, 253 comments, 155 macros, 340 closures, 31 derives, seven async blocks, ten async closures, and one async function**. Each retained public view owns its data or uses a directly checked owner borrow; native resources use real Arc/Weak ownership and consuming tasks. [Batch validation](translations/validation/ranks_102_106_validation.json) records the focused results and the [combined executable](examples/ranks_102_106/main.v). To run the focused suites together:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
bash scripts/test_ranks_102_106.sh --sanitizers
python3 scripts/audit_ranks_102_106.py /path/to/pinned/zed
```

Validation used the latest unmodified upstream V, `bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365`, with `-ownership -W -gc none`. Refresh V with `bash scripts/update_v.sh` for new builds; the shared-library gate includes `-no-skip-unused` so every production declaration is compiled. [Toolchain provenance](translations/compiler_limitations/ranks_102_106_toolchain.json) records the compiler and ownership-document revisions. Run `V_COMPILER=/path/to/v bash scripts/build_ranks_102_106.sh` for all present modules in this batch, `V_COMPILER=/path/to/v bash scripts/test_keymap_file.sh` for the focused keymap suite, and `python3 scripts/audit_ranks_102_106.py /path/to/zed --module keymapfile` to compare the complete function, comment, macro, closure, and derive inventories against the pinned source. The tests check behavior and real owner lifetimes; native editor integration still requires the documented adapters.

### Additional ports at ranks 107–109

**Rank 107 — `sandbox`.** Filesystem and network policy merging, captured-location validation, platform command wrapping, proxy lifetime and event handling, and write-grant preparation, rollback and finalization. Both production sections are included, covering 52 bodies and all 355 preserved and V-adapted comments. Captured locations share real Arc owners; native descriptors, validators, proxy listeners and Seatbelt resources have explicit destruction. See the [ownership and adapter guide](translations/mappings/sandbox/sandbox_adapters.md) and [executed validation record](translations/validation/sandbox_validation.json). Run `V_COMPILER=/path/to/latest/v bash scripts/validate_sandbox.sh`, `V_COMPILER=/path/to/latest/v python3 scripts/check_sandbox_ownership.py`, and `V_COMPILER=/path/to/latest/v bash scripts/sanitize_sandbox.sh`.

**Rank 108 — `rustlang`.** Rust-analyzer discovery and installation, completion and symbol labels, diagnostic rewriting, JSON settings, Cargo context and task construction. The exact-source audit covers 35 production bodies and all 36 preserved and V-adapted comments. The Host uses real shared ownership, and package names returned from borrowed input own their selected text. See the [adapter guide](translations/mappings/shared/rust_language_adapters.md), [compiler limitation and ownership adaptation](translations/compiler_limitations/rust_language_compiler_limitations.md), and [executed validation record](translations/validation/rust_language_validation.json). Run `V_COMPILER=/path/to/latest/v bash scripts/validate_rust_language.sh` and `V_COMPILER=/path/to/latest/v bash scripts/sanitize_rust_language.sh`.

**Rank 109 — `gpuigestures`.** Scroll-axis filtering, touch gesture recognition, velocity estimation, and iOS/Android fling physics. The exact-source audit covers 36 production bodies and 221 preserved and V-adapted comments. See the [ownership and adapter guide](translations/mappings/gpui/gpui_gestures_adapters.md) and [executed validation record](translations/validation/gpui_gestures_validation.json). Run `V_COMPILER=/path/to/latest/v bash scripts/validate_gpui_gestures.sh`.

Together these three ports cover **123 production function bodies and 612 preserved and V-adapted comments**. Validation on the latest unmodified upstream V, `bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365`, passed **59 behavior groups, 13 ownership rejection fixtures, and three positive ownership fixtures**. Every production declaration compiled to native code with `-ownership -W -gc none -no-skip-unused`. All three focused suites passed AddressSanitizer; the language and gesture suites also passed UndefinedBehaviorSanitizer. Leak detection was disabled as documented in the individual records, with native resource release counts checked explicitly in the sandbox suite.

The [combined executable](examples/ranks_107_109/main.v) links all three modules and exercises retained owners and borrowed views. Its native and ASan/UBSan runs passed. The [batch validation record](translations/validation/ranks_107_109_validation.json) records the executed gates, publication commits, compiler adaptations, and the two unrelated failures observed in the pre-existing repository-wide ownership baseline. [Toolchain provenance](translations/compiler_limitations/ranks_107_109_toolchain.json) records the compiler and ownership-document revisions; it is not a compiler pin. These results were executed locally. Native OS enforcement, language services and GPUI integration require the documented typed adapters.

To reproduce the focused gates and combined executable:

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
bash scripts/test_ranks_107_109.sh
python3 scripts/audit_ranks_107_109.py /path/to/pinned/zed
```

## Translation coverage

At the **100-file milestone**, the selected files contain **44.01% of all ranking-eligible Rust bytes**; completing the top **200** would cover **57.87%**. These full-file shares include inline tests. Removing the inline test modules recognized by the repository scanner gives approximate production-source shares of **38.33%** and **52.04%**, respectively. Neither measure is a percentage of a fully working editor: standalone test helpers, native adapters and integration still affect the work remaining.

See the [coverage measurements and definitions](translations/reports/source_coverage.md) and [reproducible data](translations/reports/source_coverage.json) for the pinned revision, byte/line totals and denominator choices.

## Source and scope

The upstream repository was cloned with `git clone --depth 1 https://github.com/zed-industries/zed.git`. The pinned source is [`crates/acp_thread/src/acp_thread.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/acp_thread/src/acp_thread.rs).

The complete file is **1,049,386 bytes and 26,643 lines**. Its prefix before the test module is **326,159 bytes and 8,867 lines**. Dedicated test files, test directories and fixtures were excluded from selection. Inline tests count toward a file's size when ranking, then are omitted from the translation. The larger `editor_tests.rs` is excluded.

The test module, three test-only content inspection helpers, and `send_raw` under `test-support` are excluded. No upstream tests are ported. See [ACP source provenance](translations/reports/upstream.json), [source function/comment inventory](translations/inventories/source_inventory.json), and the [431-function translation map](translations/mappings/agent/translation_map.json).

The second source is [`crates/agent_ui/src/conversation_view.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/conversation_view.rs): **883,145 bytes and 22,512 lines**. Its production prefix is **169,343 bytes and 4,459 lines**, with **140 production functions** and three excluded test-only helpers. The `conversation` module translates conversation registration and permission selection, server startup and authentication, thread events, request elicitations, UI render decisions, notifications, Markdown path resolution, and plan labels. See [conversation provenance](translations/upstream/conversation_upstream.json), [inventory](translations/inventories/conversation_source_inventory.json), and [translation map](translations/mappings/agent/conversation_translation_map.json).

The third source is [`crates/workspace/src/workspace.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/workspace/src/workspace.rs): **817,102 bytes and 21,569 lines**. Its production prefix is **493,795 bytes and 13,158 lines**, containing **393 function bodies**, **30 interface declarations**, and five excluded test-only helpers. The `workspace` module translates workspace creation, file and pane operations, navigation history, docking, collaboration/following, serialization, restoration, remote opening, shutdown, window titles, accessibility, rendering decisions, and window decorations. All **544 production-prefix comment entries** are preserved in indexed V comment ledgers, with explanations beside the translated logic. See [workspace provenance](translations/upstream/workspace_upstream.json), [inventory](translations/inventories/workspace_source_inventory.json), [translation map](translations/mappings/workspace/workspace_translation_map.json), and [adapter/continuation guide](translations/mappings/workspace/workspace_adapters.md).

The fourth source is [`crates/project/src/lsp_store.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/lsp_store.rs): **761,332 bytes and 18,864 lines**. Its prefix before the test module is **709,381 bytes and 17,600 lines**, with **383 production function bodies** and eight excluded test/test-support helpers. The `lspstore` module translates local and remote routing, language-server startup and shutdown, buffer registration, dynamic capabilities and document selectors, formatting and code actions, diagnostics and progress, request caches, completions, inlay hints, navigation, symbol labels, filesystem watchers, and RPC handlers. All **421 source-prefix comment entries** are retained in indexed V ledgers. See [LSP provenance](translations/upstream/lsp_store_upstream.json), [inventory](translations/inventories/lsp_store_source_inventory.json), [translation map](translations/mappings/project/lsp_store_translation_map.json), and [adapter/continuation guide](translations/mappings/project/lsp_store_adapters.md).

The fifth source is [`crates/git_ui/src/git_panel.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git_ui/src/git_panel.rs): **711,559 bytes and 18,797 lines**. Its production prefix is **418,077 bytes and 10,837 lines**, containing **329 production function entries** and four excluded test-only helpers. Both conditional implementations of `potential_co_authors` are represented by one feature-aware V method. The `gitpanel` module translates selection and tree layout, staging and discard, commit/amend/stash operations, remote operations, commit-message generation, draft persistence, history, rendering decisions, and event callbacks. All **280 production-prefix comments** are retained in an indexed V ledger, with adapted comments beside the corresponding logic. See [Git panel provenance](translations/upstream/gitpanel_upstream.json), [inventory](translations/inventories/gitpanel_source_inventory.json), [translation map](translations/mappings/git/gitpanel_translation_map.json), and [adapter guide](translations/mappings/git/gitpanel_adapters.md).

The sixth source is [`crates/agent_ui/src/conversation_view/thread_view.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/conversation_view/thread_view.rs): **666,096 bytes and 16,230 lines**. Its prefix through line **14,888** is **613,498 bytes**. The inventory contains **315 production function entries and seven excluded test-only entries**, for **322 entries** total. The embedded numbered-code tests at lines 578–680, the trailing test module at lines 14,889–16,230, and the separate test-only helper are omitted from the V implementation. All **376 source-prefix comment entries** are preserved in indexed V ledgers. The `conversation` module now also translates thread construction and recovery, submission and queue state, turn tracking, activity and permission controls, plan and compaction rendering, transcript entries and subagent cards, tools and terminal output, sandbox details, thinking and speed controls, errors and notices, feedback, and link-opening continuations. See [ThreadView provenance](translations/upstream/thread_view_upstream.json), [inventory](translations/inventories/thread_view_source_inventory.json), [translation map](translations/mappings/agent/thread_view_translation_map.json), and [adapter guide](translations/mappings/shared/thread_view_adapters.md).

The seventh source is [`crates/editor/src/element.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/element.rs): **586,974 bytes and 14,365 lines**. Its production prefix is **473,022 bytes and 11,440 lines**, containing **168 production function entries**. The `editorelement` module translates the element lifecycle, action registration, selection and text layout, UTF-8 hit testing, diagnostics, blocks and gutters, popovers, cursors, minimap and scrollbars, and paint ordering. All **262 production-prefix comments** are preserved in an indexed V ledger, alongside adapted comments in the implementation. Missing GPUI, editor/display-map, native font and sibling-module APIs are explicit typed adapter contracts. See [editor provenance](translations/upstream/editor_element_upstream.json), [inventory](translations/inventories/editor_element_source_inventory.json), [translation map](translations/mappings/editor/editor_element_translation_map.json), and [adapter guide](translations/mappings/editor/editor_element_adapters.md).

The eighth source is [`crates/agent_ui/src/agent_panel.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/agent_panel.rs): **582,478 bytes and 15,254 lines**. Its prefix through line **7,113** is **272,232 bytes**, with **238 production function entries** and **14 excluded test-only helpers**. The `agentpanel` module translates workspace action registration, saved panel restoration, draft and running-thread retention, agent selection, terminal startup and restoration, notifications, sibling worktree threads, clipboard import/export, menus, onboarding, drag/drop, and rendering. All **233 source-prefix comment entries** are preserved in indexed V ledgers. The trailing test module and test-only helpers are omitted; no tests were written or run for this port. See [AgentPanel provenance](translations/upstream/agent_panel_upstream.json), [inventory](translations/inventories/agent_panel_source_inventory.json), [translation map](translations/mappings/agent/agent_panel_translation_map.json), and [adapter guide](translations/mappings/agent/agent_panel_adapters.md), and [validation record](translations/validation/agent_panel_validation.md).

The ninth source is [`crates/project/src/git_store.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/git_store.rs): **548,039 bytes and 14,193 lines**. Production code appears both before and after the inline test module: lines **1–11,861** and **13,864–14,193**. The `gitstore` module translates all **386 production function entries**, including the final repository scan worker and status conversions, with six test-only helpers excluded. Its logic covers repository discovery and parking, local/remote routing, serial Git jobs, bounded object reads, snapshots and status deltas, optimistic index patches, diff recalculation, conflict parsing, blame and permalinks, graph and commit streams, sharing, trust, and all **58 RPC registrations**. All **304 production comments** are preserved in an indexed V ledger. See [Git store provenance](translations/upstream/git_store_upstream.json), [inventory](translations/inventories/git_store_source_inventory.json), [translation map](translations/mappings/project/git_store_translation_map.json), [adapter guide](translations/mappings/project/git_store_adapters.md), and [validation](translations/validation/git_store_validation.md).

The tenth source is [`crates/settings_ui/src/page_data.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings_ui/src/page_data.rs): **544,887 bytes and 11,892 lines**. Its production prefix ends at line **11,847** and occupies **543,049 bytes**. The `settingspage` module translates the complete 15-page catalogue, **124 named functions**, **481 settings**, **14 dynamic groups**, **nine subpage links**, **two action links**, **97 section headers**, and **1,178 anonymous closures**. All **24 production-prefix comments** are retained in indexed V ledgers. Language inheritance, field writes, enum payload transitions, organization policy overrides, defaults, metadata, file scopes, and local rendering/action callbacks execute in V. The trailing test module is excluded, and no tests were written or run for this port. See [settings provenance](translations/upstream/page_data_upstream.json), [function map](translations/mappings/shared/page_data_translation_map.json), [item and closure inventory](translations/reports/page_data_items.json), [adapter guide](translations/mappings/shared/page_data_adapters.md), and [validation record](translations/validation/page_data_validation.md).

The eleventh source is [`crates/outline_panel/src/outline_panel.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/outline_panel/src/outline_panel.rs): **517,342 bytes and 13,497 lines**. Its production prefix ends at line **5,985** and occupies **244,134 bytes**. The `outlinepanel` module translates all **143 production function entries**, the **18-action registration macro**, and all **31 production comments**. It includes filesystem sections and directory folding, nested and overlapping outline collection, excerpt and symbol selection, search context and highlights, fuzzy-result application, asynchronous updates, editor/settings events, persistence, navigation, menus, rendering, and Panel traits. Native editor/GPUI, language-outline, fuzzy-matcher, icon and persistence calls have typed adapter contracts. See [outline-panel provenance](translations/upstream/outline_panel_upstream.json), [inventory](translations/inventories/outline_panel_source_inventory.json), [translation map](translations/mappings/editor/outline_panel_translation_map.json), [adapter guide](translations/mappings/editor/outline_panel_adapters.md), and [validation](translations/validation/outline_panel_validation.md).

The twelfth source is [`crates/editor/src/editor.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/editor.rs): **495,956 bytes and 13,476 lines**. The `editorcore` module maps **491 production function bodies**, **26 trait declarations**, and all **349 source comments**. Six test-only helpers and the inline tooltip test instrumentation are excluded. Its editor construction, text editing, transaction/selection history, completion replacement, snippet state, highlighting, buffer events, settings, LSP lifecycle, persistence continuations, gutter calculations, relative line numbers, and prompt UI logic execute in V. Its renderer creates the existing `editorelement.EditorElement`. The buffer adapter uses UTF-8 byte positions and versioned anchors, including undo/redo restoration; external GPUI, project, debugger, parser, filesystem, and database APIs use explicit host contracts. See [editor-core provenance](translations/upstream/editor_upstream.json), [function map](translations/mappings/editor/editor_translation_map.json), [constructor field map](translations/reports/editor_constructor_fields.json), [adapter guide](translations/mappings/shared/editor_adapters.md), and [validation record](translations/validation/editor_validation.md). **No tests were added or run for rank 12.**

The thirteenth source is [`crates/gpui/src/window.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/window.rs): **445,145 bytes and 11,357 lines**. Its production prefix is **331,934 bytes through line 8,521**. The `gpuiwindow` module maps **432 production function bodies**, **one Focusable interface declaration**, and all **1,124 production-prefix comments**. Fifteen test/test-support helpers and the two trailing inline test modules are excluded. Window construction, placement, frame pacing, invalidation, focus and arena ownership, rendering scopes, keyed state, layout and painting, input propagation, key chords, touch gestures, actions, native window callbacks, accessibility and inspector control flow execute in V. Missing platform, GPU, font, Taffy, keymap and sibling-module services have typed adapters and actual callback/result boundaries. This GPUI source and its V port are **Apache-2.0** licensed. See [window provenance](translations/upstream/window_upstream.json), [function map](translations/mappings/gpui/window_translation_map.json), [adapter guide](translations/mappings/shared/window_adapters.md), and [validation record](translations/validation/window_validation.md).

The fourteenth source is [`crates/agent/src/agent.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/agent.rs): **438,224 bytes and 11,014 lines**. Its production sections are lines **1–4,441** and **10,957–11,014**, including the MCP conversion helpers after the inline test module. The `nativeagent` module maps **143 production function bodies**, **two trait declarations**, and all **342 production comments**. It implements project context and skill discovery, trust checks, slash-command precedence, skill catalogs and body resolvers, native sessions and persistence, submission receipts, cancellation and retries, model selection, MCP dispatch, subagents, sibling threads, terminal ownership, and protocol conversions. Missing filesystem, database, language-model, GPUI, native-thread and terminal services use typed adapters and explicit completions. See [native-agent provenance](translations/upstream/native_agent_upstream.json), [function map](translations/mappings/agent/native_agent_translation_map.json), [adapter guide](translations/mappings/agent/native_agent_adapters.md), and [validation record](translations/validation/native_agent_validation.md). **No tests were added, ported, or run for rank 14.**

The fifteenth source is [`crates/agent_servers/src/acp/v1.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_servers/src/acp/v1.rs): **432,393 bytes and 10,973 lines**. The `acpv1` module translates all **93 production functions**, including the client handlers after both inline test modules, and preserves all **55 source comments**. It includes process startup and shutdown, capability negotiation, settings/defaults, session sharing and abandonment, replay ordering, configuration and mode updates, session lists, authentication, prompts and cancellation, permissions, files, elicitations, subagents, and terminal handling. The inline `test_support` and `tests` modules and the `new_for_test` constructor are excluded under the ranking file's scope policy. Native SDK transport, GPUI and sibling services have typed, externally completed adapters. See [ACP v1 provenance](translations/upstream/acpv1_upstream.json), [function map](translations/mappings/agent/acpv1_translation_map.json), [adapter guide](translations/mappings/agent/acpv1_adapters.md), and [validation record](translations/validation/acpv1_validation.md).

The sixteenth source is [`crates/dev_container/src/devcontainer_manifest.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/dev_container/src/devcontainer_manifest.rs): **420,622 bytes and 9,865 lines**. Its production prefix is **131,648 bytes and 3,438 lines**. The `devcontainer` module translates all **80 production entries** (78 distinct functions, including both platform branches for two UID methods) and preserves all **158 production comments**. Configuration substitution, image and Compose selection, local and OCI features, Dockerfile generation, metadata merges, build/run commands, UID updates, existing-container reuse, project naming, lifecycle scripts, and post-start markers execute in V. Missing filesystem, Docker/Podman, OCI, command runner, schema decoder, YAML, and Regex dependencies use explicit typed host adapters. See [provenance](translations/upstream/devcontainer_upstream.json), [function map](translations/mappings/project/devcontainer_translation_map.json), [adapter guide](translations/mappings/project/devcontainer_adapters.md), and [validation record](translations/validation/devcontainer_validation.md). **No tests were added, ported, or run for rank 16.**

Rank 17 is [`crates/agent/src/thread.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/thread.rs): **409,350 bytes and 10,577 lines**. The production prefix is **283,863 bytes through line 7,345**. The `agentthread` module maps **271 production function bodies and 20 interface declarations** and preserves **569 source comments**, with 18 test/test-support helpers excluded. It implements message and request conversion, thread models and persistence, completion and compaction continuations, tool dispatch, retry and cancellation, permissions, shared sandbox grants, and settings-driven authorization. Native language-model, GPUI, filesystem, sandboxing and sibling services have typed adapter contracts. See [provenance](translations/upstream/agent_thread_upstream.json), [function map](translations/mappings/agent/agent_thread_translation_map.json), [adapter guide](translations/mappings/agent/agent_thread_adapters.md), and [validation](translations/validation/agent_thread_validation.md).

The eighteenth source is [`crates/zed/src/zed.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zed/src/zed.rs): **385,331 bytes and 10,686 lines**. Its production prefix is **112,258 bytes and 2,884 lines**. The `zedapp` module translates all **58 production function bodies**, represents the **one external declaration** through a native adapter, and preserves **89 production comments** and **17 action declarations** from three macros. Global and workspace initialization, window options, concurrent panels, action callbacks, the About window, quit confirmation, log loading, settings and keymap watchers, theme loading, project configuration, and bundled-file opening execute in V. Missing GPUI, project, filesystem, parser, image, process and platform dependencies use typed pending requests and ordered native effects. See [provenance](translations/upstream/zed_app_upstream.json), [function map](translations/mappings/application/zed_app_translation_map.json), [adapter guide](translations/mappings/application/zed_app_adapters.md), and [validation record](translations/validation/zed_app_validation.md). **No tests were added, ported, or run for rank 18.**

Rank 19 is [`crates/markdown/src/markdown.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/markdown/src/markdown.rs): **379,368 bytes and 9,844 lines**. The production prefix is **207,737 bytes through line 5,422**. The `markdownview` module maps **210 production functions** and preserves **176 source comments**, with three test-only helpers excluded. It implements Markdown parse continuations, event-to-element rendering, styles and layout, UTF-8 source mapping and UTF-16 platform input ranges, selection and mouse handling, links and images, and Mermaid state. Parser, language, native text shaping, HTML and Mermaid dependencies use typed results and explicit completion boundaries. See [provenance](translations/upstream/markdown_upstream.json), [function map](translations/mappings/ui/markdown_translation_map.json), [adapter guide](translations/mappings/shared/markdown_adapters.md), and [validation](translations/validation/markdown_validation.md).

The twentieth source is [`crates/workspace/src/pane.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/workspace/src/pane.rs): **377,300 bytes and 9,963 lines**. Its production prefix is **198,276 bytes through line 5,112**. The `workspacepane` module translates all **165 production functions** and preserves all **148 source comments**, including pane action and split-action declarations. Pane construction, item activation and ordering, pinned and preview tabs, saving and closing, navigation history, drag/drop, tab rendering and UI callbacks execute in V. Native item, project, filesystem, prompt and GPUI services have explicit adapters. See [provenance](translations/upstream/workspace_pane_upstream.json), [function map](translations/mappings/workspace/workspace_pane_translation_map.json), [adapter guide](translations/mappings/workspace/workspace_pane_adapters.md), and [batch validation](translations/validation/ranks_20_22_24_validation.md).

Rank 21 is [`crates/search/src/project_search.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/search/src/project_search.rs): **370,962 bytes and 9,727 lines**. The production prefix is **132,773 bytes through line 3,547**. The `projectsearch` module maps **127 production functions** and preserves **63 source comments**, with two test-only helpers excluded. It implements search preparation, debounce, streamed result reuse and anchoring, path filters, history, replacement, result navigation, view observers and toolbar actions. Smart-case checks use the exact Unicode uppercase data from Zed's pinned Rust toolchain. Native search, query compilation, editor mutations and GUI services have typed request/result contracts. See [provenance](translations/upstream/project_search_upstream.json), [function map](translations/mappings/search/project_search_translation_map.json), [adapter guide](translations/mappings/search/project_search_adapters.md), and [validation](translations/validation/project_search_validation.md).

The twenty-second source is [`crates/agent_servers/src/acp/v2.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_servers/src/acp/v2.rs): **348,526 bytes and 8,606 lines**. Its production prefix is **81,631 bytes through line 2,118**. The `acpv2` module translates all **84 production functions** and preserves all **30 source comments**. Connection negotiation, scoped and ordered requests, authentication, session ownership and initialization, defaults and configuration, prompt receipts, cancellation, session closing and capability decisions execute in V. Native SDK transport and sibling services remain typed adapters with explicit completion. See [provenance](translations/upstream/acpv2_upstream.json), [function map](translations/mappings/agent/acpv2_translation_map.json), [adapter guide](translations/mappings/agent/acpv2_adapters.md), and [batch validation](translations/validation/ranks_20_22_24_validation.md).

Rank 23 is [`crates/project_panel/src/project_panel.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project_panel/src/project_panel.rs): **347,068 bytes and 8,461 lines**. The `projectpanel` module translates all **198 production functions** and preserves **249 source comments**. It covers directory visibility and folding, selection and navigation, diagnostics, file operations, drag/drop, menus, rendering decisions, callbacks, and pending native operations. The unguarded `select_path_for_test` method is retained because it is part of the production source. GPUI, project/worktree, filesystem, icons, and other sibling services use typed adapters. See [provenance](translations/upstream/project_panel_upstream.json), [function map](translations/mappings/project/project_panel_translation_map.json), [adapter guide](translations/mappings/project/project_panel_adapters.md), and [validation](translations/validation/project_panel_validation.json).

The twenty-fourth source is [`crates/git_ui/src/git_graph.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git_ui/src/git_graph.rs): **343,580 bytes and 9,133 lines**. Its production prefix is **213,310 bytes through line 5,439**. The `gitgraph` module translates all **151 production functions**; seven test-only helpers and the trailing inline test module are excluded. All **109 source comments** are preserved. Graph lanes and connectors, changed-file trees, commit selection and search, reference menus, UI rendering and callbacks, loading continuations and persistence decisions execute in V. Native Git, database, timestamp, image, project and GPUI APIs use explicit adapters. See [provenance](translations/upstream/git_graph_upstream.json), [function map](translations/mappings/git/git_graph_translation_map.json), [adapter guide](translations/mappings/git/git_graph_adapters.md), and [batch validation](translations/validation/ranks_20_22_24_validation.md). **No tests were written, ported, or run for ranks 20, 22 or 24.**

Rank 25 is [`crates/sidebar/src/sidebar.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/sidebar/src/sidebar.rs): **340,717 bytes and 8,692 lines**. The `sidebar` module translates all **204 production functions** and preserves **260 comments**; two test-only helpers are excluded. It covers row rebuilding, workspace and thread state, navigation and activation, renaming, MRU switching, archive/restore sequencing, cancellation, rendering decisions, and callbacks. Native workspace, thread, persistence, and GPUI calls use typed contracts and explicit continuations. See [provenance](translations/upstream/sidebar_upstream.json), [function map](translations/mappings/workspace/sidebar_translation_map.json), [adapter guide](translations/mappings/workspace/sidebar_adapters.md), and [validation](translations/validation/ranks_23_25_27_validation.md).

Rank 26 is [`crates/worktree/src/worktree.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/worktree/src/worktree.rs): **315,980 bytes and 8,482 lines**. Its production prefix is **294,495 bytes through line 7,915**. The `worktree` module maps **304 production function bodies** and preserves **450 comments**; fourteen test/test-support entries and the trailing test module are excluded. It implements local and remote worktree state, snapshots and traversal, scanning and filesystem event processing, entry identities, ignore rules, Git discovery and watches, update serialization, file operations and text decoding. Native filesystem, Git, glob/ignore matching, encoding and GPUI services use typed adapters. See [provenance](translations/upstream/worktree_upstream.json), [function map](translations/mappings/project/worktree_translation_map.json), [adapter guide](translations/mappings/project/worktree_adapters.md), and [batch validation](translations/validation/ranks_26_28_30_validation.md).

Rank 27 is [`crates/multi_buffer/src/multi_buffer.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/multi_buffer/src/multi_buffer.rs): **315,775 bytes and 8,564 lines**. The `multibuffer` module maps **413 production function bodies and eight interface declarations**, preserves **187 comments**, and excludes 11 test-support helpers. It implements excerpt and buffer ownership, byte/UTF-16/point coordinates, anchors and cursor traversal, text and diff transforms, edit grouping, metadata projection, diagnostics, selections, brackets and outlines, lazy indentation iterators, and resumable enclosing-indent scans. Native text buffers, language/parser metadata, grapheme segmentation, and language-aware chunks use typed sibling-module contracts. Missing native adapters fail explicitly. See [provenance](translations/upstream/multi_buffer_upstream.json), [function map](translations/mappings/text/multi_buffer_translation_map.json), [adapter guide](translations/mappings/text/multi_buffer_adapters.md), and [validation](translations/validation/ranks_23_25_27_validation.md).

Rank 28 is [`crates/settings_ui/src/settings_ui.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings_ui/src/settings_ui.rs): **313,579 bytes and 8,162 lines**. Production occupies **213,177 bytes**, comprising lines 1–5,448 and the blank separator at line 7,796 between excluded test modules. The `settingsui` module maps **137 production function bodies and seven interface declarations** and preserves **189 comments**. It implements settings search and navigation, page and field rendering, value conversion, control callbacks, project-settings update queues and opening flows, reusing the existing `settingspage` catalogue. Native fuzzy matching, JSONC rewriting, editors and windows use explicit adapters. See [provenance](translations/upstream/settings_ui_upstream.json), [function map](translations/mappings/settings/settings_ui_translation_map.json), [adapter guide](translations/mappings/settings/settings_ui_adapters.md), and [batch validation](translations/validation/ranks_26_28_30_validation.md).

Rank 30 is [`crates/workspace/src/persistence.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/workspace/src/persistence.rs): **286,225 bytes and 7,742 lines**. Its production prefix is **110,928 bytes through line 3,044**. The `workspacepersistence` module maps **92 production function bodies**, excludes one helper inside a test-only query macro, and preserves **97 comments**. It translates database migrations and queries, workspace/remote identity, recursive pane persistence, nested transaction ordering, window state, recent workspaces, trust data and filesystem cleanup decisions. Native SQL, filesystem and GPUI access use typed adapters. See [provenance](translations/upstream/workspace_persistence_upstream.json), [function map](translations/mappings/workspace/workspace_persistence_translation_map.json), [adapter guide](translations/mappings/workspace/workspace_persistence_adapters.md), and [batch validation](translations/validation/ranks_26_28_30_validation.md). **No tests were written, ported, or run for ranks 26, 28 or 30.**

Rank 32 is [`crates/language_models/src/provider/bedrock.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language_models/src/provider/bedrock.rs): **264,266 bytes and 6,684 lines**. The `bedrock` module translates its **101 production functions** through line **3,620** and preserves all **190 production comments**. Its scope includes authentication and credential caching, model discovery and settings, Converse requests and streaming, Mantle requests and cumulative response snapshots, and configuration controls. Missing AWS, HTTP, credential-store, model-catalogue and GUI dependencies use typed adapters. See [provenance](translations/upstream/bedrock_upstream.json), [function map](translations/mappings/llm/bedrock_translation_map.json), and [adapter guide](translations/mappings/llm/bedrock_adapters.md).

Rank 34 is [`crates/zeta_prompt/src/zeta_prompt.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zeta_prompt/src/zeta_prompt.rs): **243,327 bytes and 7,141 lines**. The `zetaprompt` module translates **104 production functions** and preserves **284 production comments** across lines **1–3,149**, **4,038–4,663**, and **5,316–5,521**. Those sections include production code after two embedded test modules. Its scope includes format selection, prompt budgets, event and related-file rendering, cursor regions, hashline commands, variable edits, FIM assembly and Zeta 1 compatibility. The separate excerpt-range, multi-region, hashed-region and unified-diff modules have typed adapter contracts. See [provenance](translations/upstream/zeta_prompt_upstream.json), [function map](translations/mappings/agent/zeta_prompt_translation_map.json), and [adapter guide](translations/mappings/agent/zeta_prompt_adapters.md).

Rank 35 is [`crates/terminal/src/terminal.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal/src/terminal.rs): **240,723 bytes and 6,510 lines**. The `terminalcore` module translates **161 production function bodies** across lines **1–554 and 609–3,673**, retaining the production code after the embedded domain tests, and preserves **255 comments**. Its scope includes terminal construction, local/remote process state, PTY events, input and mouse translation, selections and hyperlinks, shell integration, completion tracking, task exit policy and delayed cleanup. Missing Alacritty, PTY, process, filesystem and GPUI APIs have typed host contracts with owned resources and explicit completions. See [provenance](translations/upstream/terminal_core_upstream.json), [function map](translations/mappings/terminal/terminal_core_translation_map.json), [adapter guide](translations/mappings/terminal/terminal_core_adapters.md), and [ownership validation](translations/validation/terminal_core_ownership_validation.json).

Rank 36 is [`crates/editor/src/display_map/block_map.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/display_map/block_map.rs): **235,425 bytes and 5,819 lines**. The `blockmap` module translates **97 production functions** through line **2,948**, excluding the test-only `BlockSnapshot::text` helper, and preserves **83 production comments**. Its scope includes custom blocks, placements and transforms, display-coordinate mapping, snapshot cursors, block edits, excerpt headers and companion spacers. The module uses the existing `multibuffer` translation and typed wrap-map, GUI and companion contracts. See [provenance](translations/upstream/block_map_upstream.json), [function map](translations/mappings/editor/block_map_translation_map.json), and [adapter guide](translations/mappings/editor/block_map_adapters.md).

Rank 37 is [`crates/gpui/src/elements/div.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/elements/div.rs): **233,887 bytes and 5,865 lines**. The `gpuidiv` module translates **210 production function bodies and one interface declaration** through line **4,538**, preserving **688 comments**. It includes consuming element builders, style refinement, layout/prepaint/paint, scroll handles, focus and accessibility, event propagation, click/hover/drag/drop state and tooltip continuations. Native layout, rendering, platform events and application services have typed contracts. The source and translation are **Apache-2.0** licensed. See [provenance](translations/upstream/gpui_div_upstream.json), [function map](translations/mappings/gpui/gpui_div_translation_map.json), [adapter guide](translations/mappings/gpui/gpui_div_adapters.md), and [ownership validation](translations/validation/gpui_div_ownership_validation.json).

Rank 38 is [`crates/language/src/buffer.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language/src/buffer.rs): **232,250 bytes and 6,282 lines**. The `languagebuffer` module covers **251 production function bodies and 12 File/LocalFile trait declarations**, excludes 17 test-support helpers, and preserves all **535 source-prefix comments** through line **6,237**. Its scope includes buffer state, edits and transactions, parsing and reload continuations, autoindentation, snapshots, diagnostics, highlighting, outline queries and text helpers. Lower text/CRDT, syntax, file and GPUI dependencies have typed adapters. See [provenance](translations/upstream/language_buffer_upstream.json), [function map](translations/mappings/language/language_buffer_translation_map.json), and [adapter guide](translations/mappings/language/language_buffer_adapters.md).

Rank 40 is [`crates/project/src/lsp_command.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/lsp_command.rs): **226,028 bytes and 6,376 lines**, all within the production scope. The `lspcommand` module covers **319 function bodies, 9 LspCommand trait declarations and 40 comments**. It translates capability checks, request construction, LSP/protobuf conversions, buffer/version readiness, completions, locations and call hierarchy, inlay hints, diagnostics, formatting and semantic-token command families. Native server, project, buffer and sibling signature-help operations retain typed contracts. See [provenance](translations/upstream/lsp_command_upstream.json), [function map](translations/mappings/project/lsp_command_translation_map.json), and [adapter guide](translations/mappings/project/lsp_command_adapters.md).

Rank 42 is [`crates/editor/src/split.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/split.rs): **205,899 bytes and 6,631 lines**. The `editorsplit` module covers **79 production function bodies** through line **2,350**, excludes eight test-only helpers, and preserves all **40 prefix comments**, including comments within those excluded helpers. It translates patch/range projection, excerpt synchronization, split lifecycle, width/focus decisions, search routing, Item forwarding and toolbar/render descriptions. It reuses the existing `multibuffer` and `blockmap` types with native Editor, diff and GPUI adapters. See [provenance](translations/upstream/editor_split_upstream.json), [function map](translations/mappings/editor/editor_split_translation_map.json), and [adapter guide](translations/mappings/editor/editor_split_adapters.md).

Rank 44 is [`crates/search/src/buffer_search.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/search/src/buffer_search.rs): **189,164 bytes and 4,919 lines**. The `buffersearch` module translates **71 production function bodies and 24 comments** through line **1,914**. Its scope includes search-bar lifecycle, settings and smart case, search and replacement continuations, match navigation, selection search, history, split-editor routing and toolbar rendering. Native searchable items, query compilation, editors and GPUI use typed adapters. See [provenance](translations/upstream/buffer_search_upstream.json), [function map](translations/mappings/search/buffer_search_translation_map.json), and [adapter guide](translations/mappings/search/buffer_search_adapters.md).

Rank 45 is [`crates/editor/src/display_map.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/display_map.rs): **187,040 bytes and 4,963 lines**. The `displaymap` module translates **146 production function bodies and one trait declaration**, with **159 comments**, through line **2,772**; four test-only helpers are excluded. Its scope includes display-map synchronization and companions, folding and creases, inlays and blocks, highlights and diagnostics, text/point projection, layout and indentation. Missing sibling transform stages and native services have typed adapters. See [provenance](translations/upstream/display_map_upstream.json), [function map](translations/mappings/editor/display_map_translation_map.json), and [adapter guide](translations/mappings/editor/display_map_adapters.md).

Rank 46 is [`crates/vim/src/motion.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/motion.rs): **186,828 bytes and 5,689 lines**. The `vimmotion` module translates **72 production function bodies and 149 comments** through line **3,398**. Its scope includes motion dispatch and selection expansion, word and subword movement, character searches, sentences, paragraphs, brackets, document and screen movement, text objects, operators and action registration. Text positions retain UTF-8 byte coordinates; native display projection, syntax and editor operations have explicit contracts. See [provenance](translations/upstream/vim_motion_upstream.json), [function map](translations/mappings/vim/vim_motion_translation_map.json), and [adapter guide](translations/mappings/vim/vim_motion_adapters.md).

Rank 47 is [`crates/markdown_preview/src/markdown_preview_view.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/markdown_preview/src/markdown_preview_view.rs): **182,055 bytes and 5,031 lines**. The `markdownpreview` module translates **97 production functions and 38 comments** through line **2,357**. It covers preview creation and following, editor synchronization, source navigation, font and scroll behavior, local and external links, image resolution, search filtering, Item behavior and preview persistence. Native Markdown, editor, workspace, filesystem and database services have typed adapters. See [provenance](translations/upstream/markdown_preview_upstream.json), [function map](translations/mappings/ui/markdown_preview_translation_map.json), and [adapter guide](translations/mappings/ui/markdown_preview_adapters.md).

Rank 48 is [`crates/open_ai/src/completion.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/open_ai/src/completion.rs): **181,931 bytes and 4,995 lines**. The `openaicompletion` module translates **37 production function bodies and 29 comments** through line **1,547**. It covers Chat Completions and Responses request conversion, reasoning and compaction metadata, function/custom tool streams, refusals, provider-error classification and token usage. Owned streams and messages move in V; shared text and JSON use `sync.arc`, with direct owner borrows and explicit independent copies. See [provenance](translations/upstream/open_ai_completion_upstream.json), [function map](translations/mappings/llm/open_ai_completion_translation_map.json), and [adapter guide](translations/mappings/llm/open_ai_completion_adapters.md).

Rank 49 is [`crates/editor/src/hover_popover.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/hover_popover.rs): **181,591 bytes and 4,710 lines**. The `hoverpopover` module translates **43 production functions and 35 comments** through line **1,837**. It covers hover scheduling and cancellation, semantic and debugger hover results, fallback ranges, bounded Markdown assembly and balanced code fences, diagnostic popovers, mouse-distance tracking and debugger navigation. Native project, editor, Markdown and GPUI services have typed adapters. See [provenance](translations/upstream/hover_popover_upstream.json), [function map](translations/mappings/editor/hover_popover_translation_map.json), and [adapter guide](translations/mappings/editor/hover_popover_adapters.md).

Rank 50 is [`crates/vim/src/helix.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/helix.rs): **176,341 bytes and 4,959 lines**. The `vimhelix` module translates **50 production functions and 117 comments** through line **1,936**. It includes Helix selections, motions, editing and search continuations, jump labels and label fitting. Native editor and rendering operations use typed adapters. See [provenance](translations/upstream/vim_helix_upstream.json), [function map](translations/mappings/vim/vim_helix_translation_map.json), and [adapter guide](translations/mappings/vim/vim_helix_adapters.md).

Rank 51 is [`crates/keymap_editor/src/keymap_editor.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/keymap_editor/src/keymap_editor.rs): **173,913 bytes and 4,539 lines**. The `keymapeditor` module translates **146 production function bodies and 57 comments** through line **4,054**. Its scope includes keybinding discovery and filtering, editing and recording, context predicates and completions, conflicts, rendering decisions, workspace Item behavior and persistence. Missing editor, action registry, syntax, filesystem, database and GPUI services have typed adapters. See [provenance](translations/upstream/keymap_editor_upstream.json), [function map](translations/mappings/settings/keymap_editor_translation_map.json), and [adapter guide](translations/mappings/settings/keymap_editor_adapters.md).

Rank 52 is [`crates/gpui_macos/src/window.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_macos/src/window.rs): **173,156 bytes and 4,389 lines**. The `macoswindow` module translates **206 production functions and 289 comments** through line **4,337**, excluding one test-support method. The inventory includes native `unsafe` and `extern "C"` callbacks. Its scope covers native window lifecycle, geometry and titlebars, frame scheduling, input and IME, drag operations, tabs, rendering and accessibility. Cocoa, renderer and platform calls use typed host adapters so the translated logic compiles independently of the native macOS frameworks. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/macos_window_upstream.json), [function map](translations/mappings/platform/macos_window_translation_map.json), and [adapter guide](translations/mappings/platform/macos_window_adapters.md).

Rank 53 is [`crates/migrator/src/migrator.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/migrator/src/migrator.rs): **166,662 bytes and 5,423 lines**. Its production prefix is lines **1–390**; the remainder is an inline test module. The `migrator` module translates all **four production function bodies and 19 comments**, including ordered keymap/settings migration dispatch, lazy query construction, overlapping-edit selection and application, JSON updates and unchanged-result filtering. Dated migration callbacks and patterns, Tree-sitter and JSON text-editing services are typed sibling contracts. See [provenance](translations/upstream/migrator_upstream.json), [function map](translations/mappings/settings/migrator_translation_map.json), and [adapter guide](translations/mappings/settings/migrator_adapters.md).

Rank 54 is [`crates/agent_ui/src/thread_metadata_store.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/thread_metadata_store.rs): **164,904 bytes and 4,476 lines**. The `threadmetadatastore` module translates **78 production functions and 144 comments** through line **1,865**, excluding three test-only helpers. It covers thread identity and metadata, migrations, database queries and writes, reload ordering, operation batching, archive lifecycle, worktree and remote-connection metadata, and store events. Native database, filesystem, thread-store and GPUI operations have typed adapters. See [provenance](translations/upstream/thread_metadata_store_upstream.json), [function map](translations/mappings/agent/thread_metadata_store_translation_map.json), and [adapter guide](translations/mappings/agent/thread_metadata_store_adapters.md).

Rank 55 is [`crates/collab_ui/src/collab_panel.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/collab_ui/src/collab_panel.rs): **164,693 bytes and 4,346 lines**. The `collabpanel` module translates **118 production function bodies and 27 comments** across the full file, excluding one guarded test-support helper. It covers channel/contact entries and filtering, selection and tree navigation, favorites, channel mutations and call continuations, context menus, notifications, panel persistence and rendering decisions. Native collaboration, channel/user stores, workspace, filesystem and GPUI operations have typed host contracts. See [provenance](translations/upstream/collab_panel_upstream.json), [function map](translations/mappings/collaboration/collab_panel_translation_map.json), and [adapter guide](translations/mappings/collaboration/collab_panel_adapters.md).

Rank 56 is [`crates/buffer_diff/src/buffer_diff.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/buffer_diff/src/buffer_diff.rs): **154,639 bytes and 4,390 lines**. The `bufferdiff` module covers **86 production function bodies, three interface declarations and 105 source comments** through line **2,455**, excluding eleven test/test-support helpers. Its scope includes diff snapshots, hunk queries and summaries, patch projection, secondary and pending hunk state, base-text changes, word-diff selection and staging continuations. Missing text, language, diff-engine and GPUI services use typed adapters. See [provenance](translations/upstream/buffer_diff_upstream.json), [function map](translations/mappings/text/buffer_diff_translation_map.json), and [adapter guide](translations/mappings/text/buffer_diff_adapters.md).

Rank 57 is [`crates/gpui/src/app.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/app.rs):
**150,159 bytes and 4,044 lines**. The `gpuiapp` module covers **266 production function
bodies and 585 comments** through line **3,836**, excluding three guarded test helpers.
Its scope includes application borrowing and lifecycle, system-window tabs, effects and
observers, entity/window/global leases, input and action dispatch, assets and drag/drop.
Missing native and sibling services have typed contracts. This translation is **Apache-2.0**.
See [provenance](translations/upstream/gpui_app_upstream.json), [function map](translations/mappings/gpui/gpui_app_translation_map.json),
and [adapter guide](translations/mappings/gpui/gpui_app_adapters.md).

Rank 58 is [`crates/ui/src/components/context_menu.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/context_menu.rs): **146,798 bytes and 3,742 lines**. The `contextmenu` module covers **93 production functions and 67 comments** through line **2,546**. It includes menu builders and entries, selection and action dispatch, focus and dismissal, submenu opening and navigation, pointer timing, persistent-menu rebuilding, documentation asides and rendering decisions. Native elements, actions, focus and event scheduling have typed host contracts. See [provenance](translations/upstream/context_menu_upstream.json), [function map](translations/mappings/ui/context_menu_translation_map.json), and [adapter guide](translations/mappings/ui/context_menu_adapters.md).

Rank 59 is [`crates/collab/src/rpc.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/collab/src/rpc.rs):
**146,620 bytes and 4,256 lines**. The `collabrpc` module covers **134 production function
bodies, two interface declarations and 112 comments**, excluding two guarded test helpers.
Its scope includes server and connection lifecycle, handler registration, request and stream
responses, protocol validation, project/room/channel/contact routing and notifications.
Database, protocol transport, executor and sibling services have typed contracts.
See [provenance](translations/upstream/collab_rpc_upstream.json),
[function map](translations/mappings/collaboration/collab_rpc_translation_map.json), and [adapter guide](translations/mappings/collaboration/collab_rpc_adapters.md).

Rank 60 is [`crates/gpui/src/elements/list.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/elements/list.rs): **146,386 bytes and 3,884 lines**. The `gpuilist` module covers **75 production functions and 184 comments** through line **1,747**. It includes variable-height list layout and measurement, item caches and splices, scroll anchors and bounds, tail following, visible-range selection, focus retention, prepaint and paint. External GPUI elements and window operations use typed adapters. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/gpui_list_upstream.json), [function map](translations/mappings/gpui/gpui_list_translation_map.json), and [adapter guide](translations/mappings/gpui/gpui_list_adapters.md).

Rank 61 is [`crates/gpui/src/platform.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/platform.rs):
**146,277 bytes and 4,116 lines**. The `gpuiplatform` module covers **261 production function
bodies, 136 interface declarations and 897 comments**. Four inline test modules and four
test-only helpers, including a nested helper, are excluded. Its scope includes platform,
window, display, dispatcher and text-system contracts; frame timing, window defaults,
atlases, input forwarding, clipboard entries and image processing decisions. Native codecs
and operating-system primitives have typed contracts. This translation is **Apache-2.0**.
See [provenance](translations/upstream/gpui_platform_upstream.json),
[function map](translations/mappings/gpui/gpui_platform_translation_map.json), and
[adapter guide](translations/mappings/gpui/gpui_platform_adapters.md).

Rank 62 is [`crates/fs/src/fs.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/fs/src/fs.rs): **144,177 bytes and 4,124 lines**. The `zedfs` module covers **85 production function bodies, 42 interface declarations and 212 comments** through line **4,037**, explicitly excluding 125 test/test-support helpers. It includes filesystem contracts, real filesystem operation sequencing, file locks and ownership, job tracking, trash restoration, metadata and platform decisions, watchers, Git operations, and recursive copy/read helpers. Native operating-system and sibling services have typed boundaries. See [provenance](translations/upstream/fs_upstream.json), [function map](translations/mappings/storage/fs_translation_map.json), and [adapter guide](translations/mappings/shared/fs_adapters.md).

Rank 63 is [`crates/agent/src/tools/terminal_tool.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/tools/terminal_tool.rs): **139,881 bytes and 3,527 lines**. The `terminaltool` module covers **23 production function bodies and 206 comments** through line **1,108**. It translates input normalization, command authorization, sandbox setup and retries, terminal execution and cancellation, output truncation and completion messages. Native project, terminal, permission and sandbox services have typed owning contracts. See [provenance](translations/upstream/terminal_tool_upstream.json), [function map](translations/mappings/agent/terminal_tool_translation_map.json), and [adapter guide](translations/mappings/agent/terminal_tool_adapters.md).

Rank 64 is [`crates/edit_prediction/src/edit_prediction.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/edit_prediction/src/edit_prediction.rs): **137,054 bytes and 3,640 lines**. The `editprediction` module covers **100 production function bodies and 66 comments** throughout the file, excluding one test-only helper. It includes edit/event history, project and buffer registration, provider selection, prediction refresh and cancellation, request/response handling, feedback and settled-prediction batching, consent/settings decisions, and upsell state. External model, HTTP, editor, account and GPUI services have typed adapters. See [provenance](translations/upstream/edit_prediction_upstream.json), [function map](translations/mappings/agent/edit_prediction_translation_map.json), and [adapter guide](translations/mappings/agent/edit_prediction_adapters.md).

Rank 65 is [`crates/languages/src/python.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/languages/src/python.rs): **137,043 bytes and 3,810 lines**. The `pythonlang` module covers **108 production function bodies and 77 comments** through line **3,023**. It translates Python server installation and launch decisions, configuration, completion and symbol labels, task templates, toolchain discovery and resolution, environment activation and error propagation. Filesystem, process, Node, PET discovery and syntax-highlighting services have typed contracts. See [provenance](translations/upstream/python_upstream.json), [function map](translations/mappings/language/python_translation_map.json), and [adapter guide](translations/mappings/shared/python_adapters.md).

Rank 66 is [`crates/terminal_view/src/terminal_view.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal_view/src/terminal_view.rs): **136,680 bytes and 3,771 lines**. The `terminalview` module covers **107 production function bodies and 84 comments** through line **2,302**. It includes terminal actions and input, selection and search, embedded sizing and scroll behavior, focus/cursor/rename handling, menus and rendering decisions, terminal event routing, workspace integration, splitting, persistence and working-directory selection. Native terminal, project, editor, database and GPUI operations have typed adapters. See [provenance](translations/upstream/terminal_view_upstream.json), [function map](translations/mappings/terminal/terminal_view_translation_map.json), and [adapter guide](translations/mappings/terminal/terminal_view_adapters.md).

Rank 67 is [`crates/vim/src/object.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/object.rs): **136,366 bytes and 4,113 lines**. The `vimobject` module covers **44 production function bodies and 100 comments** through line **1,944**. It translates object actions and selection updates, word and sentence boundaries, paragraphs and indentation, surrounding delimiters, HTML tags and syntax-aware argument objects. It reuses the existing Vim motion UTF-8 and Unicode primitives; editor and syntax snapshots remain typed integration boundaries. See [provenance](translations/upstream/vim_object_upstream.json), [function map](translations/mappings/vim/vim_object_translation_map.json), and [adapter guide](translations/mappings/vim/vim_object_adapters.md).

Rank 68 is [`crates/util/src/paths.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/util/src/paths.rs): **135,488 bytes and 3,716 lines**. The `utilpaths` module covers **68 production function bodies, six interface declarations and 294 comments** through line **1,604**. Its scope includes path normalization and subtree grants, sanitized and shared paths, line/column parsing and canonicalization, glob matching decisions, natural and hierarchical sorting, WSL paths and URL conversions. External filesystem, glob, Unicode and platform primitives have typed adapters. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/util_paths_upstream.json), [function map](translations/mappings/foundation/util_paths_translation_map.json), and [adapter guide](translations/mappings/foundation/util_paths_adapters.md).

Rank 70 is [`crates/vim/src/command.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/command.rs): **132,894 bytes and 3,790 lines**. The `vimcommand` module covers **43 production function bodies and 46 comments** through line **2,620**, together with the registered actions and nested continuations. It includes command and range parsing, the ordered command registry, option and filename completions, save/read/split/edit operations, marks, selections, global commands and shell execution/cancellation. Editor, project, workspace, search, process and executor primitives use typed sibling contracts. See [provenance](translations/upstream/vim_command_upstream.json), [function map](translations/mappings/vim/vim_command_translation_map.json), and [adapter guide](translations/mappings/vim/vim_command_adapters.md).

Rank 72 is [`crates/gpui_linux/src/linux/wayland/client.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_linux/src/linux/wayland/client.rs): **130,610 bytes and 3,454 lines**. The `waylandclient` module covers **97 production function bodies, four interface declarations and 86 comments** through line **3,199**. Its scope includes connection setup and teardown, global/protocol dispatch, output and window state, activation, frame retries, keyboard repeat and composition, IME, pointer/scroll/pinch events, clipboard and drag/drop continuations. Native Wayland, keymap, event-loop, window and portal services have typed adapters. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/wayland_client_upstream.json), [function map](translations/mappings/platform/wayland_client_translation_map.json), and [adapter guide](translations/mappings/platform/wayland_client_adapters.md).

Rank 73 is [`crates/text/src/text.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/text/src/text.rs): **130,237 bytes and 3,885 lines**. The `textbuffer` module translates **268 production function bodies and six interface declarations**, excluding seven test-support helpers, and preserves **95 comments**. It includes CRDT edits and deferred operations, replicated undo/redo, transaction history, snapshots and anchors, text/UTF-16 coordinates, chunk iteration, line endings, indentation, subscriptions and wait continuations. External Rope, SumTree, clock and executor dependencies have explicit V adapters; ordered-array storage has different complexity and sharing from the original persistent trees. See [provenance](translations/upstream/text_buffer_upstream.json), [function map](translations/mappings/text/text_buffer_translation_map.json), [adapter guide](translations/mappings/text/text_buffer_adapters.md), [compiler limitations](translations/compiler_limitations/text_buffer_compiler_limitations.md), and [ownership validation](translations/validation/text_buffer_ownership_validation.json).

Rank 74 is [`crates/terminal_view/src/terminal_panel.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal_view/src/terminal_panel.rs): **130,140 bytes and 3,446 lines**. The `terminalpanel` module covers **63 production function bodies and 18 comments** through line **1,887**. It includes pane creation and splitting, restoration and serialization, task scheduling and replacement, terminal selection, focus and reveal decisions, panel settings, rendering and terminal-provider continuations. Missing workspace, terminal, persistence, shell and GPUI services have typed adapters. See [provenance](translations/upstream/terminal_panel_upstream.json), [function map](translations/mappings/terminal/terminal_panel_translation_map.json), and [adapter guide](translations/mappings/terminal/terminal_panel_adapters.md).

Rank 75 is [`crates/editor/src/items.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/items.rs): **129,446 bytes and 3,555 lines**. The `editoritems` module translates **98 production function bodies and 62 comments** through line **2,604**. It covers editor follow protocol, workspace item lifecycle, persistence, search and replacement, tab rendering, and format-on-save decisions. Borrowed access uses `&`/`mut`, independent values clone explicitly, and retained tasks and shared handles preserve ownership in V `-ownership` mode. Missing sibling and native APIs have typed contracts. See [provenance](translations/upstream/editor_items_upstream.json), [function map](translations/mappings/editor/editor_items_translation_map.json), [comment mapping](translations/mappings/editor/editor_items_comment_preservation.json), and [adapter guide](translations/mappings/editor/editor_items_adapters.md).

Rank 76 is [`crates/gpui/src/randomized_element_tree.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/randomized_element_tree.rs): **129,316 bytes and 3,495 lines**. The `randomizedelementtree` module covers **113 production function bodies and 206 comments** through line **2,979**, excluding nine explicitly test-only helper functions. The benchmark-support production code remains in scope: seeded generation, four topologies, all 24 mutation kinds, snapshots, entity synchronization and notifications, layout and text styles, measured leaves, list state, popups, paths and rendering callbacks. GPUI and exact random-distribution primitives have typed contracts. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/randomized_element_tree_upstream.json), [function map](translations/mappings/gpui/randomized_element_tree_translation_map.json), and [adapter guide](translations/mappings/gpui/randomized_element_tree_adapters.md).

Rank 77 is [`crates/git_ui/src/branch_picker.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git_ui/src/branch_picker.rs): **128,613 bytes and 3,506 lines**. The `branchpicker` module translates **67 production function bodies and 31 comments** through line **2,187**, including **29 production macros, 188 closures, five derives and two async blocks**. It preserves branch ordering and tracked-remote filtering, fuzzy-match snapshots, creation and remote-name transitions, deletion and force-delete prompts, checkout/diff-base decisions, subscriptions and render callbacks. Unique tasks cancel or transfer once; shared entities retain real Arc owners; weak UI references preserve native identity and generation. Missing repository, GPUI, fuzzy-match and executor primitives have typed adapters. The inline tests and two test-only inspection helpers are excluded under the existing ranking policy. See [provenance](translations/upstream/branch_picker_upstream.json), [function map](translations/mappings/git/branch_picker_translation_map.json), [comment mapping](translations/mappings/git/branch_picker_comment_preservation.json) and [adapter guide](translations/mappings/git/branch_picker_adapters.md).

Rank 78 is [`crates/recent_projects/src/recent_projects.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/recent_projects/src/recent_projects.rs): **127,920 bytes and 3,285 lines**. The `recentprojects` module translates **49 production function bodies and 43 comments** through line **2,424**. It covers recent-project and folder filtering, section-aware selection, deletion, local and remote opening, WSL actions, menus, and render callbacks. Borrowed access uses `&`/`mut`, independent values clone explicitly, and retained tasks and shared handles preserve ownership in V `-ownership` mode. Missing sibling and native APIs have typed contracts. See [provenance](translations/upstream/recent_projects_upstream.json), [function map](translations/mappings/project/recent_projects_translation_map.json), [comment mapping](translations/mappings/project/recent_projects_comment_preservation.json), and [adapter guide](translations/mappings/project/recent_projects_adapters.md).

Rank 79 is [`crates/editor/src/input.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/input.rs): **127,553 bytes and 3,134 lines**. The `editorinput` module translates **52 production function bodies and 116 comments** through line **3,134**. It covers text insertion, autoclose and surround, linked edits, newline and list continuation, comment toggling, snippets, syntax unwrapping, and UTF-16 IME operations. Borrowed access uses `&`/`mut`, independent values clone explicitly, and retained tasks and shared handles preserve ownership in V `-ownership` mode. Missing sibling and native APIs have typed contracts. See [provenance](translations/upstream/editor_input_upstream.json), [function map](translations/mappings/editor/editor_input_translation_map.json), [comment mapping](translations/mappings/editor/editor_input_comment_preservation.json), and [adapter guide](translations/mappings/editor/editor_input_adapters.md).

Rank 80 is [`crates/recent_projects/src/remote_servers.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/recent_projects/src/remote_servers.rs): **126,624 bytes and 3,376 lines**. The `remoteservers` module covers **92 production function bodies and 38 comments** in production sections **1–3,116** and **3,152–3,152** (the latter is a separating blank line). Both inline test modules are excluded. It includes SSH/WSL and dev-container mode transitions, server/project picker ordering, filtered-result application and cancellation, settings updates, remote path selection, connection continuations, config watchers, focus and rendering. Missing filter, connection, filesystem, project and GPUI services have typed adapters. See [provenance](translations/upstream/remote_servers_upstream.json), [function map](translations/mappings/project/remote_servers_translation_map.json), and [adapter guide](translations/mappings/project/remote_servers_adapters.md).

Rank 81 is [`crates/agent_ui/src/completion_provider.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/completion_provider.rs): **126,434 bytes and 3,430 lines**. The `completionprovider` module translates **75 production function bodies, four interface declarations and 87 comments** through line **2,843**. It covers slash and mention parsing, context selection, file/symbol/session/skill searches, relevance grouping, completion labels and confirmation callbacks. Search tasks own their captures; shared handles use real Arc owners, native weak leases preserve generation identity, and deferred callbacks are consumed once. Missing editor, project, fuzzy-match, mention and GPUI operations have typed adapters. See [provenance](translations/upstream/completion_provider_upstream.json), [function map](translations/mappings/agent/completion_provider_translation_map.json), [comment mapping](translations/mappings/agent/completion_provider_comment_preservation.json), and [adapter guide](translations/mappings/agent/completion_provider_adapters.md).

Rank 82 is [`crates/gpui_linux/src/linux/x11/client.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_linux/src/linux/x11/client.rs): **125,513 bytes and 3,221 lines**. The `x11client` module covers **79 production function bodies and 92 comments** through line **2,902**. It includes connection setup and teardown, event batching and key-repeat filtering, keyboard composition and XIM, mouse and pinch events, clipboard and drag/drop, cursor state, refresh scheduling, XInput scroll state and display scaling. Native X11, XKB, XIM, window, event-loop and portal services have typed owning adapters. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/x11_client_upstream.json), [function map](translations/mappings/platform/x11_client_translation_map.json), and [adapter guide](translations/mappings/platform/x11_client_adapters.md).

Rank 83 is [`crates/gpui/src/geometry.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/geometry.rs): **124,501 bytes and 4,165 lines**. The `geometry` module translates **263 production function bodies, four interface declarations and 1,555 comments** through line **4,081**. It retains generic points, sizes, bounds, edges and corners; distinct pixel/rem/angle units; conversions, numeric ordering and rounding; CSS lengths, refinements, serialization and grid placement. Owning generic coordinates clone explicitly while scalar geometry remains copyable. Decimal parsing rounds directly to single precision. Display, window and layout primitives have typed adapters. This source and its translation are **Apache-2.0** licensed. See [provenance](translations/upstream/geometry_upstream.json), [function map](translations/mappings/gpui/geometry_translation_map.json), [comment mapping](translations/mappings/gpui/geometry_comment_preservation.json), and [adapter guide](translations/mappings/gpui/geometry_adapters.md).

Rank 84 is [`crates/agent/src/tools/edit_file_tool.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/tools/edit_file_tool.rs): **123,713 bytes and 3,302 lines**. The `editfiletool` module covers **seven production function bodies and 35 comments** through line **285**, excluding one test-only helper. It translates streamed input selection, stable-path detection, session creation and reuse, partial and final edit processing, failure and cancellation retention, tool metadata, input serialization/schema, execution and replay. Missing session, tool-input and executor operations, plus exact Rust string/path Debug primitives, have typed contracts. See [provenance](translations/upstream/edit_file_tool_upstream.json), [function map](translations/mappings/agent/edit_file_tool_translation_map.json), and [adapter guide](translations/mappings/agent/edit_file_tool_adapters.md).

Rank 85 is [`crates/zed/src/visual_test_runner.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zed/src/visual_test_runner.rs): **120,556 bytes and 3,601 lines**. The `visualtestrunner` module translates **all 30 production function bodies and 352 comments**. The runner scenarios are production code and remain in scope: initialization, fixture creation, screenshot and baseline decisions, RGBA comparison, breakpoint/settings/diff/agent/sidebar scenarios, render descriptions and cleanup. Native application contexts, window constructors, resources and tasks have owning contracts. Real macOS screenshot capture still requires the native GPUI renderer adapter. See [provenance](translations/upstream/visual_test_runner_upstream.json), [function map](translations/mappings/application/visual_test_runner_translation_map.json), [comment mapping](translations/mappings/application/visual_test_runner_comment_preservation.json), and [adapter guide](translations/mappings/application/visual_test_runner_adapters.md).

Rank 86 is [`crates/terminal_view/src/terminal_element.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal_view/src/terminal_element.rs): **119,808 bytes and 3,127 lines**. The `terminalelement` module covers **59 production function bodies, two interface declarations and 163 comments** through line **2,019**. It includes cell and background batching, block/quadrant/sextant geometry, colors and contrast, viewport clipping and device-pixel alignment, terminal layout and painting, cursor and IME behavior, highlights and mouse/key handlers. Native text shaping, terminal models, theme and GPUI operations have typed owning adapters. See [provenance](translations/upstream/terminal_element_upstream.json), [function map](translations/mappings/terminal/terminal_element_translation_map.json), and [adapter guide](translations/mappings/terminal/terminal_element_adapters.md).

Rank 87 is [`crates/settings/src/settings_store.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings/src/settings_store.rs): **118,575 bytes and 3,486 lines**. The `settingsstore` module translates **81 production function bodies, nine interface declarations and 114 comments** through line **1,707**, including **29 macros, 65 closures, nine derives and two async blocks**. It implements settings registration, typed value retention, default/global/user/profile/server precedence, path-specific caches, migration and parse status, file queries, schema changes, file watching and FIFO atomic updates. Stateful updates own concrete callback payloads; typed values and shared content retain actual Arc allocations. Missing JSON/settings types, filesystem, oneshot, schema and GPUI primitives use typed contracts. Inline tests and three test-only functions, including a nested helper, are excluded. See [provenance](translations/upstream/settings_store_upstream.json), [function map](translations/mappings/settings/settings_store_translation_map.json), [comment mapping](translations/mappings/settings/settings_store_comment_preservation.json) and [adapter guide](translations/mappings/settings/settings_store_adapters.md).

Rank 88 is [`crates/project/src/debugger/session.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/debugger/session.rs): **117,273 bytes and 3,381 lines**, all in production scope. The `debuggersession` module covers **144 production function bodies, three interface declarations and 44 comments**. It translates session boot and initialization, breakpoint configuration, request caching, event and thread state, snapshots and history, stack frames and variables, memory requests, restart/shutdown and remote browser/companion continuations. Native DAP, process, filesystem, networking and GPUI services have typed owning adapters. See [provenance](translations/upstream/debugger_session_upstream.json), [function map](translations/mappings/project/debugger_session_translation_map.json), and [adapter guide](translations/mappings/project/debugger_session_adapters.md).

Rank 90 is [`crates/editor/src/git.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/git.rs): **116,366 bytes and 3,255 lines**. The `editorgit` module covers **117 production function bodies, one interface declaration and 146 comments**, excluding two explicitly test-only helpers and retaining the production suffix. It translates hunk selection/resolution, stage/unstage/restore decisions, diff-review comments and overlays, blame display and navigation, permalink actions and owning UI callbacks. Missing editor, Git, project and GPUI services have typed adapters. See [provenance](translations/upstream/editor_git_upstream.json), [function map](translations/mappings/editor/editor_git_translation_map.json), and [adapter guide](translations/mappings/editor/editor_git_adapters.md).

Rank 92 is [`crates/editor/src/semantic_tokens.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/semantic_tokens.rs): **115,615 bytes and 2,942 lines**. The `semantictokens` module covers **13 production function bodies and three comments** through line **507**, excluding one test-only task accessor and the inline test module. It translates refresh scheduling/cancellation, buffer/version filtering, highlight invalidation, server precedence, visible-anchor conversion, style rules, interning and stable highlight ordering. Missing LSP, buffer, theme and GPUI operations have typed owning contracts. See [provenance](translations/upstream/semantic_tokens_upstream.json), [function map](translations/mappings/editor/semantic_tokens_translation_map.json), and [adapter guide](translations/mappings/editor/semantic_tokens_adapters.md).

Rank 94 is [`crates/zed/src/zed/open_listener.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zed/src/zed/open_listener.rs): **111,377 bytes and 3,319 lines**. The `openlistener` module translates **25 production function bodies and 43 comments** through line **1,163**. It covers URL routing, SSH/WSL options, CLI connections, the unbounded request queue, path canonicalization, workspace matching and opening, diff views, release waits and CLI responses. Unique receivers move into their consumers; shared native services retain Arc/Weak identity. Missing filesystem, IPC, GPUI and sibling-module operations have typed adapters. See [provenance](translations/upstream/open_listener_upstream.json), [function map](translations/mappings/application/open_listener_translation_map.json), and [adapter guide](translations/mappings/application/open_listener_adapters.md).

Rank 96 is [`crates/terminal/src/alacritty/hyperlinks.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/terminal/src/alacritty/hyperlinks.rs): **107,961 bytes and 2,010 lines**. The `hyperlinks` module translates **11 production function bodies and 28 comments** through line **481**. It preserves OSC8 adjacency, URL parentheses handling and normalization, logical terminal-line traversal, UTF-8 byte-to-cell mapping, named path captures, regex precedence and timeout ordering. Native terminal, regex and URL primitives use typed adapters whose owned handles retain their host until release. See [provenance](translations/upstream/hyperlinks_upstream.json), [function map](translations/mappings/terminal/hyperlinks_translation_map.json), and [adapter guide](translations/mappings/terminal/hyperlinks_adapters.md).

Rank 98 is [`crates/context_server/src/oauth.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/context_server/src/oauth.rs): **106,376 bytes and 2,896 lines**. The `contextserveroauth` module translates **38 production function bodies, two interface declarations and 201 comments** through line **1,294**. It includes OAuth endpoint validation, authentication-header parsing, metadata discovery and issuer checks, CIMD/DCR selection, PKCE, authorization URLs, token exchange and refresh, callback cancellation, shared provider state and secret-redacted formatting. Native URL/JSON/HTTP and callback-server dependencies have typed placeholders. See [provenance](translations/upstream/oauth_upstream.json), [function map](translations/mappings/agent/oauth_translation_map.json), and [adapter guide](translations/mappings/shared/oauth_adapters.md).

Rank 99 is [`crates/project/src/agent_server_store.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/agent_server_store.rs): **105,429 bytes and 2,892 lines**. The `agentserverstore` module translates **93 production function bodies, three interface declarations and 123 comments** through line **2,032**, including **46 macros, 79 closures, nine derives and one async block**. It implements agent registration and migration, custom/archive/NPX/remote command resolution, environment precedence, installation leases, stale-cache cleanup, partial npm repair, remote command handling and watch forwarding. Native resources use real shared ownership; weak references preserve generation identity; install locks remain owned across the corresponding operations. Filesystem streams, processes, HTTP, RPC, native URL/path primitives and executors are explicit missing-module adapters. Inline tests and one test-support helper are excluded. See [provenance](translations/upstream/agent_server_store_upstream.json), [function map](translations/mappings/project/agent_server_store_translation_map.json), [comment mapping](translations/mappings/project/agent_server_store_comment_preservation.json) and [adapter guide](translations/mappings/project/agent_server_store_adapters.md).

Rank 91 is [`crates/language_models_cloud/src/language_models_cloud.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language_models_cloud/src/language_models_cloud.rs): **115,787 bytes and 2,908 lines**. The `cloudmodels` module covers **35 production function bodies, four interface declarations and 51 comments** through line **1,399**. It translates authenticated requests and the single token-refresh retry, cloud error classification, model capabilities and catalog updates, provider request construction, token counts, both compaction paths, and incremental completion/status streams. Native HTTP, tokens, serialization, provider conversions, executors and rate limiters have typed adapters. See [provenance](translations/upstream/cloud_models_upstream.json), [function map](translations/mappings/llm/cloud_models_translation_map.json), and [adapter guide](translations/mappings/llm/cloud_models_adapters.md).

Rank 93 is [`crates/editor/src/columnar_selection.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/columnar_selection.rs): **113,955 bytes and 2,852 lines**. The `columnarselection` module covers **22 production function bodies** through line **600**; that prefix contains **zero source comments**. Three test helpers and the inline test module are excluded. Its V logic batches endpoints, calculates grapheme columns, resolves folds and hidden rows, caches chunks lazily, and preserves the cross-chunk grapheme/pre-context protocol. Snapshot projection and Unicode segmentation use explicit external contracts. Public batch calls borrow snapshots for the duration of the calculation and return explicit owning result containers. See [provenance](translations/upstream/columnar_selection_upstream.json), [function map](translations/mappings/editor/columnar_selection_translation_map.json), and [adapter guide](translations/mappings/editor/columnar_selection_adapters.md).

Rank 95 is [`crates/editor/src/selection.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/selection.rs): **109,171 bytes and 2,822 lines**, all in production scope. The `editorselection` module covers **67 function bodies and 73 comments**. It translates deferred selection effects and history, remote synchronization, selection gestures, occurrence matching, syntax/bracket navigation, and logical/display cursor groups. Logical column selection calls the rank-93 implementation. Missing GPUI, CRDT, display and persistence services use typed snapshots, requests and completion boundaries. See [provenance](translations/upstream/editor_selection_upstream.json), [function map](translations/mappings/editor/editor_selection_translation_map.json), and [adapter guide](translations/mappings/editor/editor_selection_adapters.md).

Ranks 69, 71 and 100 add three previously untranslated sources from the same pinned revision:

| Rank | Rust source | V module | Production bodies / native declarations | Indexed comments |
| --- | --- | --- | --- | --- |
| 69 | `crates/gpui/src/profiler/journal.rs` | `gpuijournal` | 90 / 3 | 281 |
| 71 | `crates/action_log/src/action_log.rs` | `actionlog` | 43 / 0 | 56 |
| 100 | `crates/agent_ui/src/buffer_codegen.rs` | `buffercodegen` | 43 / 0 | 26 |

Their production sections end at Rust lines **1,513**, **1,305** and **1,640** respectively. The trailing inline test modules and eight test-only helpers are excluded under the ranking policy. The function, macro, closure, derive and async mappings identify the translated implementations; original indexed comment ledgers are accompanied by adapted explanations in V. See the [journal source record](translations/upstream/journal_upstream.json), [action-log source record](translations/upstream/action_log_upstream.json), [buffer-codegen source record](translations/upstream/buffer_codegen_upstream.json), and [batch validation record](translations/validation/ranks_69_71_100_validation.json).

Rank 29 is [`crates/editor/src/inlays/inlay_hints.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/inlays/inlay_hints.rs): **310,265 bytes and 7,424 lines**. The `inlayhints` module translates **39 production function bodies and 55 comments** through line **1,723**. It covers settings and modifier overrides, hint caching, refresh debouncing and cancellation, ordered async results, version checks, bias normalization and cross-server deduplication, hint acceptance, text edits and hover/link/command decisions. Native editor, CRDT, LSP, timers and GPUI services have typed adapters. See [provenance](translations/upstream/inlay_hints_upstream.json), [function map](translations/mappings/editor/inlay_hints_translation_map.json), and [adapter guide](translations/mappings/editor/inlay_hints_adapters.md).

Rank 31 is [`crates/project/src/project.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/project.rs): **265,745 bytes and 7,524 lines**. The `projectcore` module translates **342 production function bodies, four interface declarations and 244 comments** through line **7,483**, excluding **12 test-support helpers**. It includes local, remote and collaborative project construction, store routing, worktree and path decisions, collaborator and buffer ordering, file transfers, completion metadata, debugger hover/inline values, and release/retention behavior. Native models use explicit owned leases with Arc/Weak sharing; mutable state uses exclusive borrows. Missing sibling stores, transport, filesystem, syntax/Unicode primitives and GPUI services have typed contracts. See [provenance](translations/upstream/project_core_upstream.json), [function map](translations/mappings/project/project_core_translation_map.json), and [adapter guide](translations/mappings/project/project_core_adapters.md).

Rank 33 is [`crates/git/src/repository.rs` at the pinned revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git/src/repository.rs): **249,671 bytes and 7,183 lines**. The `gitrepository` module translates **152 production function bodies, 62 trait declarations and 222 comments** through line **4,275**, excluding **two test-support helpers**. It covers repository/worktree discovery, command and environment construction, trust and credential prompting rules, branch/remote/status parsing, index and checkpoint operations, graph/history streams and batched commit reads. Shared paths and host handles use Arc ownership; process, channel, task and askpass handles have explicit cleanup. Process/filesystem/executor and sibling Git primitives are injected dependencies. See [provenance](translations/upstream/git_repository_upstream.json), [function map](translations/mappings/git/git_repository_translation_map.json), and [adapter guide](translations/mappings/git/git_repository_adapters.md).

Ranks 39, 41 and 43 add three previously untranslated sources at the same pinned revision:

| Rank | Rust source | V module | Production function bodies | Comments |
| --- | --- | --- | ---: | ---: |
| 39 | `crates/agent_ui/src/message_editor.rs` | `messageeditor` | 85 | 74 |
| 41 | `crates/git_ui_core/src/worktree_picker.rs` | `worktreepicker` | 67 | 8 |
| 43 | `crates/editor/src/hover_links.rs` | `hoverlinks` | 21 | 84 |

`messageeditor` translates shared session capabilities and completion delegates, slash-command validation, draft/content assembly, mention parsing and serialization, clipboard precedence, image and selection insertion, message editing and render decisions. It preserves the distinction between validation snapshots taken before awaiting and editor snapshots read after mention resolution. Native editor, mention-store, clipboard, project and UI calls have typed placeholders. See [provenance](translations/upstream/message_editor_upstream.json), [function map](translations/mappings/agent/message_editor_translation_map.json) and [adapter guide](translations/mappings/agent/message_editor_adapters.md).

`worktreepicker` translates worktree discovery, source-checkout validation, bounded branch lookups, fuzzy filtering, selection retention, deletion and force-delete prompts, local and remote opening, subscriptions and render/action plans. Native resources have owning leases, and detached work can transfer to the foreground executor before the picker is destroyed. See [provenance](translations/upstream/worktree_picker_upstream.json), [function map](translations/mappings/git/worktree_picker_translation_map.json) and [adapter guide](translations/mappings/git/worktree_picker_adapters.md).

`hoverlinks` translates hover caching and request precedence, definition actions, click and navigation continuations, URL and filename scanning, punctuation candidates, lazy file resolution and row/column routing. Definition actions preserve Arc pointer identity; detached operations belong to an owning foreground executor and retain weak editor targets. Native CRDT, linkify, URI, LSP, project and GPUI primitives have explicit typed placeholders. See [provenance](translations/upstream/hover_links_upstream.json), [function map](translations/mappings/editor/hover_links_translation_map.json) and [adapter guide](translations/mappings/editor/hover_links_adapters.md).

All **173 production function bodies and 166 comments** are mapped to V. The production sections end at lines **2,344**, **2,820** and **1,199** respectively. The trailing inline test modules and two rank-39 test-only helpers are excluded under `top 200.txt`'s scope policy. Original comments remain in indexed V ledgers, with adapted explanations beside the translated logic.

Run `python3 scripts/check_translation.py` to verify all 105 complete function inventories against the V declarations and check the indexed comment ledgers, including all **736 comments** from ranks 26, 28 and 30 and **696 comments** from ranks 23, 25 and 27. The checker distinguishes Rust trait signatures from function bodies, including semicolons inside array return types, and excludes standalone `test-support` feature helpers and functions inside embedded test modules. The opt-in qualified-function inventory also covers native unsafe/ABI callbacks without changing earlier source inventories. Test-only interface declarations do not contribute to production counts. For the settings catalogue, `python3 scripts/check_page_data.py /path/to/zed/crates/settings_ui/src/page_data.rs .` also compares the actual V settings, dynamic field groups, headers, links, metadata, and callback mappings with the pinned Rust source. These are source coverage checks, not behavioral test suites.


## Build

### Use the latest V

Always use the latest unmodified compiler from the default branch of
[vlang/v](https://github.com/vlang/v). This repository follows current V syntax,
including apostrophe lifetimes: `'a`, `&'a T`, and `Type['a]`.

For CI or focused scripts that use the repository-managed compiler, refresh it
before building or testing:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check .
```

The update script fetches the current upstream default branch, builds V in
production mode, and prints its exact source revision and version. It stores
the checkout under ignored build output. Pass `-ownership` to enable ownership
checking when compiling the project.

For an installed compiler, run `v up` and `v -prod -d ownership self` before
building or testing. `make` prefers that installation from `PATH` and falls
back to the managed compiler if it cannot find the upstream `unicode` module.
An explicit `V_COMPILER` selects one installation. The legacy `scripts/build.sh`
refreshes the managed compiler when `V_COMPILER` is unset.

[Latest V CI](.github/workflows/latest-v.yml) checks the combined application,
all nine modules migrated to current lifetimes and their native regressions, and public ownership boundaries
on pushes to `main` and pull requests. The focused ownership workflows also
fetch the latest compiler on every run. None restore a compiler pinned to an old
revision.

The [latest-V migration validation](translations/validation/latest_v_validation.md) records 277
passing native tests and all nine successful module checks. It also records two
borrow-escape probes accepted by that upstream compiler and the local memory
limit encountered by the combined application check. The strict ownership probes
remain enabled in CI.

The module sections below preserve previous validation results and their exact
compiler records. Compiler hashes, patches and toolchain manifests in those
records describe historical runs; they do not select the compiler for current
builds. Rust source revisions remain pinned for translation provenance.

Ranks 89 and 97 completed the first **100 sources**. Their [combined validation record](translations/validation/ranks_89_97_validation.json) records the separate main commits, exact source/toolchain hashes, **29 behavior checks**, **11 ownership rejection fixtures**, two positive controls and native sanitizer results. Only those two ranks were untranslated when that batch began; the ranking has since been expanded to 200 entries.

### Rank 89: SSH transport

The `remotessh` module translates **75 production function bodies and 108 comments** from [`crates/remote/src/transport/ssh.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/remote/src/transport/ssh.rs). Its source audit also maps **115 macros, 17 closures, two derives and three separate async blocks**. Host parsing, SSH/SCP/SFTP command construction, platform probes, ControlMaster reuse, authentication/cancellation, server download and installation, proxy startup and task lifetime execute in V. Missing process, filesystem, password, executor and RPC services have typed placeholders with explicit errors.

The original validation used the same unmodified V `58cece9` ownership compiler as rank 97. Options, commands, processes and channels have explicit move ownership; receiver and string loans use `&` and `mut`; independent values clone explicitly; shared contexts use `sync.arc.Arc`. `to_cow()` returns a direct named-lifetime host reference so the compiler rejects both moving a host with a live view and returning a view of a local host. The [adapter guide](translations/mappings/shared/ssh_adapters.md) explains the canonical IP text representation, transfer contracts and source adaptations for compiler cleanup limitations.

```sh
export V_COMPILER=/absolute/path/to/latest/v
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
python3 scripts/audit_ranks_89_97.py /path/to/pinned/zed --module remotessh
bash scripts/build_ranks_89_97.sh remotessh
bash scripts/test_ssh.sh
python3 scripts/check_ssh_ownership.py
bash scripts/sanitize_ranks_89_97.sh remotessh
```

The full build checks every production declaration with `-ownership -W -gc none -no-skip-unused`. Behavior checks cover parsing, shell construction, fallback/error ordering, constructor teardown, cancellation, shared-context destruction and process/channel cleanup. Seven negative fixtures require the intended ownership diagnostic; a positive clone/borrow control compiles and runs. AddressSanitizer and explicit destructor counters check the native-owner lifetime paths. These deterministic adapter tests do not establish a live SSH connection. See the [source map](translations/mappings/remote/ssh_translation_map.json), [ownership checks](translations/validation/ssh_ownership_validation.json) and [validation record](translations/validation/ssh_validation.json).

### Rank 97: WGPU renderer

The `wgpurenderer` module translates **61 production function bodies and 141 comments** from [`crates/gpui_wgpu/src/wgpu_renderer.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_wgpu/src/wgpu_renderer.rs), including the headless renderer enabled by `bench-support`. Its source audit also maps **62 macros, 41 closures and four derives**. Surface selection and recovery, pipeline descriptors, both instance transports, atlas generations, render ordering and image readback execute in V. Missing GPU, native-window, atlas and primitive services have typed placeholders. The four WGSL assets retain their exact pinned source bytes.

The original validation used unmodified V [`58cece9`](https://github.com/vlang/v/commit/58cece9a8099580f3df35101b5d5208a4a884497) with `-ownership`. The [toolchain manifest](translations/compiler_limitations/ranks_89_97_toolchain.json) records the compiler and bootstrap sources. Thirty public methods forward to private free-function bodies to preserve automatic cleanup on this compiler; the [cleanup explanation](translations/validation/ranks_89_97_ownership_cleanup.md) includes a minimal reproducer. Scalar Rust owners use `Owned`, shared native resources use `sync.arc.Arc`, and dependencies keep buffers, textures and devices alive until their last owner is released.

```sh
export V_COMPILER=/absolute/path/to/latest/v
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
python3 scripts/audit_ranks_89_97.py /path/to/pinned/zed --module wgpurenderer
bash scripts/build_ranks_89_97.sh wgpurenderer
bash scripts/test_wgpu_renderer.sh
python3 scripts/check_wgpu_renderer_ownership.py
bash scripts/sanitize_ranks_89_97.sh wgpurenderer
```

The full build checks every production declaration with `-ownership -W -gc none -no-skip-unused`. Nine behavior groups, four compiler rejection fixtures and a positive borrow/clone control pass. AddressSanitizer checks invalid memory access and frees; explicit counters require every native reference to return to zero after each scenario. Validation uses a recording backend, with native GPU integration remaining an adapter boundary. See the [source map](translations/mappings/platform/wgpu_renderer_translation_map.json), [adapter guide](translations/mappings/platform/wgpu_renderer_adapters.md) and [validation record](translations/validation/wgpu_renderer_validation.json).

### Ranks 81, 83 and 85

The `completionprovider`, `geometry` and `visualtestrunner` modules translate **368 production function bodies, eight interface declarations and 1,994 comments** from the pinned Zed revision. That batch brought the repository to **98 source inventories in 97 modules**. Ranks **89** and **97** are now included above, bringing coverage to all of the first 100 entries. See the [batch validation record](translations/validation/ranks_81_83_85_validation.json) for the incremental main commits and observed checks.

The original validation used unmodified V [`746c313`](https://github.com/vlang/v/commit/746c313888017163e002437f9982744d1e89bb7e). The [toolchain manifest](translations/compiler_limitations/ranks_81_83_85_toolchain.json) pins the compiler, bootstrap sources and ownership documentation, with a reproducible build recipe for `v_ownership`. All production declarations compile with `-ownership -W -gc none -no-skip-unused`; the combined example imports and exercises all three ports.

```sh
export V_COMPILER=/absolute/path/to/latest/v
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
python3 scripts/audit_ranks_81_83_85.py /path/to/pinned/zed
bash scripts/build_ranks_81_83_85.sh
bash scripts/test_completion_provider.sh
bash scripts/test_geometry.sh
bash scripts/test_visual_test_runner.sh
python3 scripts/check_completion_provider_ownership.py
python3 scripts/check_geometry_ownership.py
python3 scripts/check_geometry_numeric.py
python3 scripts/check_visual_test_runner_ownership.py
bash scripts/sanitize_ranks_81_83_85.sh
python3 scripts/check_translation.py
```

The batch build and sanitizer scripts accept individual module names. The source audit accepts `--module MODULE`, allowing each completed port to be verified before its incremental push. Runtime checks cover native resource release and cancellation, deferred callback ownership, Unicode parsing and search order, owning generic geometry, numeric edge cases, image comparison and scenario sequencing. Negative fixtures must fail at their intended ownership violations; valid ownership controls must compile and execute. Sanitizer checks cover invalid memory access and frees, and do not claim that all V standard-library allocations are leak-free under `-gc none`.

Rust borrows become `&` or `mut`, unique owners move, and independent snapshots clone explicitly. Shared resources use real Arc owners; native weak leases preserve identity across independently retained native owners. Concrete owning continuations retain asynchronous captures. The geometry parser uses the platform's single-precision parsing primitive with a scoped C numeric locale to avoid double rounding through `f64`.

Missing editor, project, GPUI, fuzzy-match, image-codec and native rendering services remain explicit typed contracts. These checks validate the translated modules and their boundaries. A complete graphical-editor build and real macOS visual-regression execution require the native adapters described in the module guides. Inline unit tests are excluded under the ranking policy; the visual runner's scenarios are retained as production behavior.

### Ranks 75, 78 and 79

The `editoritems`, `recentprojects` and `editorinput` modules translate **199 production function bodies and 221 comments** from the pinned source revision. The [batch validation record](translations/validation/ranks_75_78_79_validation.json) records the three incremental main commits, source audits, behavior results and compiler checks. That batch brought the repository to 95 translated source inventories in 94 modules.

The original validation used unmodified V [`4309b14`](https://github.com/vlang/v/commit/4309b14acf57bfd2acbff8e1329acf11a3ee33f0). The [toolchain manifest](translations/compiler_limitations/ranks_75_78_79_toolchain.json) pins V, its bootstrap sources and the ownership documentation, and includes the command for building the ownership-enabled compiler. Every production declaration is compiled with `-ownership -W -gc none -no-skip-unused`; the combined example imports and executes decisions from all three modules.

```sh
export V_COMPILER=/absolute/path/to/latest/v
python3 scripts/audit_ranks_75_78_79.py /path/to/pinned/zed
bash scripts/build_ranks_75_78_79.sh
python3 scripts/check_editor_items_ownership.py
python3 scripts/check_recent_projects_ownership.py
python3 scripts/check_editor_input_ownership.py
python3 scripts/check_translation.py
```

The build script accepts individual module names for incremental verification. With no arguments it builds all three shared libraries and runs `examples/ranks_75_78_79`. The ownership scripts check **49 behavioral groups**, require **13 negative fixtures** to fail at their intended ownership violations, and execute three valid ownership controls. Tests include task completion and abandonment, native resource release, deferred workspace selection, search ordering, restoration failures, repeated linked editing and IME updates.

Actual `sync.arc` allocations retain shared text, queries, host contexts and native entity leases. Unique continuations own their captures, and native weak leases must preserve generation identity. The current compiler accepts a method-returned-borrow pattern that should constrain a later owner move, so public shared text/query getters return independently owned snapshots. These accepted probes are documented separately in the [editor-item](translations/compiler_limitations/editor_items_compiler_limitations.md) and [editor-input](translations/compiler_limitations/editor_input_compiler_limitations.md) notes; they are not counted as successful negative checks.

Native GPUI, project, database, filesystem, CRDT and executor services remain typed external contracts whose missing defaults fail explicitly. The [editor-item](translations/mappings/editor/editor_items_adapters.md), [recent-project](translations/mappings/project/recent_projects_adapters.md) and [editor-input](translations/mappings/editor/editor_input_adapters.md) guides describe the required host behavior. This batch verifies the translated production modules and their contracts; it does not establish a complete graphical-editor integration. Inline Rust tests and two test-only helpers remain excluded under the existing ranking policy.

### Ranks 77, 87 and 99

The original validation used unmodified V [`1c628f9`](https://github.com/vlang/v/commit/1c628f974fe710dfee5afe7712f96834e50b2dfe) with `-ownership` and `-gc none`; the [toolchain manifest](translations/compiler_limitations/ranks_77_87_99_toolchain.json) pins its compiler, bootstrap and ownership documentation. Each module's standalone script compiles every production declaration with `-no-skip-unused -shared` before running behavior checks. Separate ownership scripts require every negative diagnostic to match the intended source line and also execute valid controls.

```sh
export V_COMPILER=/absolute/path/to/v/v
bash scripts/test_branch_picker.sh
bash scripts/check_branch_picker_ownership.sh
bash scripts/test_settings_store.sh
bash scripts/check_settings_store_ownership.sh
bash scripts/test_agent_server_store.sh
bash scripts/check_agent_server_store_ownership.sh
python3 scripts/audit_ranks_77_87_99.py /path/to/pinned/zed
python3 scripts/check_translation.py
bash scripts/sanitize_ranks_77_87_99.sh
```

For the standalone shared-library builds and a combined example importing all three modules, run `bash scripts/build_ranks_77_87_99.sh`. The batch build and sanitizer scripts accept individual module names; the combined example runs when the build script receives no arguments.

`Entry.as_branch` returns an owning snapshot because this compiler accepts an escaping optional field reference even with an explicit lifetime; the [measured compiler gap](translations/validation/branch_picker_ownership_gap.md) is recorded separately from passing rejection checks.

Settings readers consume retained value owners, and update callbacks consume the unique store and return it together with their result; the [documented callback probes](translations/mappings/settings/settings_store_adapters.md) show why generic borrowed-result APIs were replaced. Agent IDs expose owned strings instead of a raw borrowed field. This compiler erases named lifetime annotations before checking, so these adaptations use measured ownership behavior.

Stateful callback captures are concrete owners. Native callback tables use capture-free function pointers whose state belongs to an explicitly retained host context. Custom destructors dispose all owning fields, and task/lock cleanup stays explicit on cancellation and error paths. None of these translations patches the compiler or disables ownership checking.

The sanitizer suite checks invalid accesses and frees with leak detection disabled. Native resource lifetimes have separate balance assertions; these results do not claim general leak freedom or a complete graphical Zed host. See the [batch validation record](translations/validation/ranks_77_87_99_validation.json), the [branch-picker](translations/validation/branch_picker_validation.json), [settings-store](translations/validation/settings_store_validation.json) and [agent-server-store](translations/validation/agent_server_store_validation.json) records, and the module adapter guides for exact coverage and integration contracts.

### Ranks 35, 37 and 73

The original validation used unmodified V **`1c628f974fe710dfee5afe7712f96834e50b2dfe`** with `-ownership`. For current builds, select the latest V compiler as described above, then run:

```sh
export V_COMPILER=/absolute/path/to/latest/v
python3 scripts/audit_ranks_35_37_73.py /path/to/zed
bash scripts/build_ranks_35_37_73.sh
python3 scripts/check_terminal_core_ownership.py
python3 scripts/check_gpui_div_ownership.py
python3 scripts/check_text_buffer_ownership.py
python3 scripts/check_translation.py
```

The build compiles every declaration in `terminalcore`, `gpuidiv` and `textbuffer` with `-ownership -W -gc none -no-skip-unused`. Warnings are errors in the supported build because the originally validated compiler diagnosed unchecked static-trampoline registration only as a warning. The checks execute behavior fixtures and require negative ownership fixtures to fail at their intended source lines. Source audits independently verify the pinned Rust and Cargo hashes, **639 function bodies, seven interface declarations, 1,038 comments, 112 macro sites, 265 closures, 69 derive attributes and nine separate async blocks**. These coverage counts do not establish full behavioral equivalence by themselves.

Ownership is explicit in consuming builders, cloned Arc/Weak resources, retained asynchronous state and destructor paths. Borrow-return and closure-capture cases accepted incorrectly by that checker are documented; the public adapters use owned snapshots and explicit static callback registrations to avoid relying on those gaps. Missing native dependencies are typed integration boundaries. The text port's Rope/SumTree substitutes preserve ordered content operations using UTF-8 strings and arrays, with different allocation sharing and complexity. See the per-module adapter guides, [toolchain record](translations/compiler_limitations/ranks_35_37_73_toolchain.json), [validation record](translations/validation/ranks_35_37_73_validation.json), and [CI workflow](.github/workflows/ownership-ranks-35-37-73.yml).

Remaining allocation limits under `-gc none` are internal `shared` lock wrappers and empty map headers created by reset-based destructor cleanup. Stored payloads and native resources have explicit release; complete allocator-level reclamation is not claimed for this backend.

### Ranks 39, 41 and 43

The original validation used the unmodified ownership compiler recorded in [the toolchain manifest](translations/compiler_limitations/ranks_39_41_43_toolchain.json), pinned to V [`1d0a334`](https://github.com/vlang/v/commit/1d0a3348e75283bc7075de89fc8ea617294266e8). Owning values move, synchronous access borrows, shared state uses Arc/Weak identity, and native resources and tasks have explicit destruction. No ownership checker bypasses or compiler patches are used.

The recorded checker did not reliably track some returned field references. These ports use independent owning catalog/path snapshots and a scalar Copy anchor for those APIs. The adapter guides document the measured compiler limitations and cleanup adaptations; accepted compiler-gap probes are recorded separately from the expected ownership rejections.

```sh
export V_COMPILER=/absolute/path/to/latest/v
bash scripts/build_ranks_39_41_43.sh
python3 scripts/audit_ranks_39_41_43.py /path/to/pinned/zed
python3 scripts/check_translation.py
python3 scripts/check_message_editor_ownership.py
python3 scripts/check_worktree_picker_ownership.py
python3 scripts/check_hover_links_ownership.py
```

The build includes every production declaration using `-ownership -gc none -no-skip-unused -shared`. The source audit checks pinned file hashes, production boundaries, functions, original and adapted comments, macros, closures, derives and async blocks. The separate ownership suites execute behavior/resource-lifetime checks and require invalid move or borrow fixtures to fail at their intended diagnostics. [Validation results](translations/validation/ranks_39_41_43_validation.json) record these checks; [CI](.github/workflows/ownership-ranks-39-41-43.yml) repeats them with the pinned Rust source and latest V compiler.

These modules compile independently with placeholders for missing sibling and native APIs. Their examples provide deterministic adapters. Connecting a native Zed application still requires implementing the documented host and foreground-executor contracts.

### Ranks 69, 71 and 100

The original validation used the unmodified V ownership compiler at
[`1d0a334`](https://github.com/vlang/v/commit/1d0a3348e75283bc7075de89fc8ea617294266e8),
following its [ownership documentation](https://github.com/vlang/v/blob/1d0a3348e75283bc7075de89fc8ea617294266e8/doc/ownership.md).
The [toolchain record](translations/compiler_limitations/ranks_69_71_100_toolchain.json) identifies the exact source and bootstrap revisions.
The build checks all production declarations with `-ownership -gc none -no-skip-unused`, then compiles and runs a combined example.

```sh
export V_COMPILER=/absolute/path/to/latest/v
bash scripts/build_ranks_69_71_100.sh
python3 scripts/audit_ranks_69_71_100.py /path/to/pinned/zed
python3 scripts/check_translation.py
bash scripts/test_gpuijournal.sh
bash scripts/test_actionlog.sh
bash scripts/test_buffercodegen.sh
python3 scripts/check_journal_ownership.py
python3 scripts/check_action_log_ownership.py
python3 scripts/check_buffer_codegen_ownership.py
bash scripts/sanitize_ranks_69_71_100.sh
```

The foreground journal retains bounded event collection, poll summaries, explicit frame boundaries and shared ring ownership. The action log retains buffer tracking, review/reject/undo decisions and edit rebasing. Buffer code generation retains alternative selection, request construction, streaming completion state, edits and transactions. Native editor, scheduler, filesystem, clock and provider operations use the typed contracts in the [journal adapter guide](translations/mappings/shared/journal_adapters.md), [action-log adapter guide](translations/mappings/text/action_log_adapters.md) and [buffer-codegen adapter guide](translations/mappings/agent/buffer_codegen_adapters.md).

### Ranks 29, 31 and 33

These three files were the next untranslated entries in the ranking at the
start of this batch. Ranks **69, 71 and 100** were explicitly skipped by this
batch; their independently added upstream ports are preserved. The original translations were validated with the unmodified V compiler at
[`1d0a334`](https://github.com/vlang/v/commit/1d0a3348e75283bc7075de89fc8ea617294266e8)
and its [ownership rules](https://github.com/vlang/v/blob/1d0a3348e75283bc7075de89fc8ea617294266e8/doc/ownership.md).
The [toolchain record](translations/compiler_limitations/ranks_29_31_33_toolchain.json) pins the compiler,
bootstrap sources and flags. All production declarations, including those unused
by examples, are built with `-ownership -gc none -no-skip-unused -shared`.

```sh
export V_COMPILER=/absolute/path/to/latest/v
bash scripts/build_ranks_29_31_33.sh
python3 scripts/audit_ranks_29_31_33.py /path/to/pinned/zed
python3 scripts/check_translation.py
python3 scripts/check_inlay_hints_ownership.py
python3 scripts/check_project_core_ownership.py
python3 scripts/check_git_repository_ownership.py
```

The exact-source audit covers **533 production function bodies, 66 interface
declarations, 521 comment entries and 14 excluded test helpers**, as well as the
source's macros, closures, derives and async blocks. Original comments remain in
indexed ledgers; adapted explanations sit beside the V implementation. Source
coverage is checked separately from behavior and ownership. The
[validation record](translations/validation/ranks_29_31_33_validation.json) records the commands and
results, and the [CI workflow](.github/workflows/ownership-ranks-29-31-33.yml)
repeats those checks with pinned sources.

The modules compile independently with typed placeholders for native services
and other untranslated modules. The validation fixtures supply deterministic
adapters; they do not instantiate a complete native Zed application. The adapter
guides specify ownership, scheduling, cancellation and error contracts required
when connecting those dependencies.

The path helper checks run **307 cases**, including the pinned Unix and Windows
path tables, relative-path normalization, invalid UTF-8 and embedded NUL. The
debugger checks cover hover selection, Unicode predicates, scope tracking and
deduplication. Current compiler gaps are recorded separately from enforced
ownership errors: public getters use owned snapshots where returned references
cannot be checked reliably, and native resource boundaries use explicit,
idempotent cleanup where automatic cleanup was observed to be missing.

### Ranks 91, 93 and 95

The original validation used the unmodified V ownership compiler at
[`951e940`](https://github.com/vlang/v/commit/951e94037d43e542dceacd81c915e51c9a70d8c9),
following its [ownership documentation](https://github.com/vlang/v/blob/951e94037d43e542dceacd81c915e51c9a70d8c9/doc/ownership.md).
The [compiler record](translations/compiler_limitations/ranks_91_93_95_toolchain.json) records exact bootstrap
revisions and the direct ownership binary. All production declarations, including
those unused by the example, compile with `-ownership -gc none -no-skip-unused`.

```sh
export V_COMPILER=/absolute/path/to/latest/v
bash scripts/build_ranks_91_93_95.sh
python3 scripts/audit_ranks_91_93_95.py /path/to/pinned/zed
python3 scripts/check_translation.py
bash scripts/test_cloud_models.sh
bash scripts/test_columnar_selection.sh
bash scripts/test_editor_selection.sh
python3 scripts/check_cloud_models_ownership.py
python3 scripts/check_columnar_selection_ownership.py
python3 scripts/check_editor_selection_ownership.py
```

The exact-source audit covers **124 production bodies, four interface declarations,
124 comments and three excluded test helpers**, together with macro, closure, derive
and async-block sites. Indexed comments preserve the original explanations;
adapted explanations accompany the V implementation. Source inventories establish
coverage, while behavioral and ownership probes check the executable port.
The [batch validation record](translations/validation/ranks_91_93_95_validation.json) identifies the
checked files, compiler, commands, results and limits.

The compiler does not reject every move or reassignment of an owner behind a
returned aggregate borrow. The columnar-selection API therefore keeps borrowed
row carriers private and performs each public calculation within a scoped
snapshot borrow. It returns explicit owning result containers with scalar accessors.
Cloud model access returns retained Arc handles or independent configuration snapshots.
Compile-fail ownership checks,
API visibility checks and known compiler limitations are reported separately.
External native services remain typed placeholders; the combined example does not
contact the cloud or instantiate a native editor.

### Ranks 94, 96 and 98

These ports use V's actual `-ownership` mode. The original validation's source reference was
[`doc/ownership.md`](https://github.com/vlang/v/blob/79cad14ce7e4a03655a83452f41f3b1eb48254f6/doc/ownership.md)
at V commit `79cad14ce7e4a03655a83452f41f3b1eb48254f6`.

```sh
export V_COMPILER=/absolute/path/to/latest/v
bash scripts/build_ranks_94_96_98.sh
python3 scripts/audit_ranks_94_96_98.py /path/to/pinned/zed
bash scripts/test_open_listener.sh
bash scripts/test_hyperlinks.sh
bash scripts/test_oauth.sh
bash scripts/check_open_listener_ownership.sh
python3 scripts/check_hyperlinks_ownership.py
python3 scripts/check_oauth_ownership.py
```

The exact-source audit verifies **74 production bodies, two interface declarations,
272 comments, 88 macro invocations, 95 closures, 19 derive sites and three separate
async blocks**. Each inline Rust test module is excluded, following `top 200.txt`.
New V regressions check translated behavior and native-resource ownership; negative
fixtures must fail with the intended ownership diagnostic. The [batch validation
record](translations/validation/ranks_94_96_98_validation.json) identifies the actual checked source
hashes, compiler and commands. The three modules compile together in
`examples/ranks_94_96_98`.

Native placeholders do not perform real editor, terminal or OAuth network work.
Their typed host contracts are documented per module; a host must supply those
services. HTTP and other blocking completion adapters return actual results, while
callback polling preserves pending, completed and failed states.

### Ranks 63, 65 and 67

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and its pinned [`-ownership` rules](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
Compile every production body, run the combined example, and audit the exact sources:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_63_65_67.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_63_65_67.py /path/to/pinned/zed
```

The exact-source audit covers **175 function bodies, 383 comments and 188 macro
invocations**, plus **218 closure sites, 17 derive sites and 15 separate async
blocks**. Inline test modules are excluded under `top 200.txt`'s scope policy.
The source inventories and comment ledgers check coverage; focused regressions
exercise translated behavior and ownership lifetime rules.

```sh
export V_COMPILER=/absolute/path/to/latest/v
./scripts/test_terminal_tool.sh
./scripts/test_pythonlang.sh
./scripts/test_vim_object.sh
./scripts/check_terminal_tool_ownership.sh
./scripts/check_pythonlang_ownership.sh
./scripts/check_vim_object_ownership.sh
./scripts/sanitize_ranks_63_65_67.sh
```

The [batch validation record](translations/validation/ranks_63_65_67_validation.json) records exact
source and compiler hashes, compilation results, behavior and ownership gates.
The [compiler record](translations/compiler_limitations/ranks_63_65_67_toolchain.json) pins the ownership
reference. Per-module adapter guides describe the missing native services and
how the V ownership boundaries represent the original Rust values.

### Ranks 88, 90 and 92

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and its pinned [`-ownership` rules](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
Compile every production body, run the combined example, and audit the exact sources:

```sh
VFLAGS='-cc tcc' V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_88_90_92.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_88_90_92.py /path/to/pinned/zed
```

The exact-source audit covers **274 function bodies, four interface declarations,
193 comments and 91 macro invocations**, plus **387 production closure sites,
24 derive sites and 13 separate async blocks**. The closure ledger also records
two excluded test-only sites. The lexical ledgers check source coverage; source
review and focused regressions assess behavior. Three explicitly test-only helpers
and rank 92's inline test module are excluded.

The source audit also verifies **187 production comments beside the translated V
implementation**. The six comments inside excluded rank 90 test helpers remain in
the complete source ledger. The follow-up source review restores the Git helper's
explicit project and consumed buffer iterator, its unconditional expand-all
operation, console-task errors after session release, and unit-returning breakpoint
removal. Semantic-token modifier names are borrowed as `&string`.

```sh
export V_COMPILER=/absolute/path/to/latest/v
./scripts/test_debugger_session.sh
./scripts/test_editor_git.sh
./scripts/test_semantic_tokens.sh
./scripts/check_debugger_session_ownership.sh
./scripts/check_editor_git_ownership.sh
./scripts/check_semantic_tokens_ownership.sh
./scripts/sanitize_ranks_88_90_92.sh
```

The [batch validation record](translations/validation/ranks_88_90_92_validation.json) records compiled
source and binary hashes, behavior and ownership gates, native symbol coverage
and measured resource release. The [toolchain record](translations/compiler_limitations/ranks_88_90_92_toolchain.json)
pins the compiler, ownership reference and sanitizer flags. Per-module adapter
and compiler limitation guides explain native integration boundaries and
supported ownership lowerings.

The [follow-up validation record](translations/validation/ranks_88_90_92_revalidation.json) identifies
the current source hashes and actual compiler used for the corrected modules.
Earlier validation and freeze records remain historical evidence for their recorded
source hashes; they do not certify later source changes. The follow-up built every
production body with TCC, ran the three behavioral suites and 21 negative ownership
fixtures, and passed the same suites under GCC AddressSanitizer. The sanitizer runner
uses `-pipe` to avoid intermediate assembly files on storage-constrained systems.

### Ranks 82, 84 and 86

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and its pinned [`-ownership` rules](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
Compile every production body, run the combined example, and audit the exact sources:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_82_84_86.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_82_84_86.py /path/to/pinned/zed
```

The exact-source audit covers **145 function bodies, two interface declarations,
290 comments and 61 macro invocations**, plus **125 closure sites and 14
derived-trait sites**. There are no separate async blocks outside the indexed
functions and closures. The closure ledger checks source coverage; source review
and focused regressions assess behavior. One explicitly test-only helper and the
three files' inline test modules are excluded.

```sh
export V_COMPILER=/absolute/path/to/latest/v
./scripts/test_x11_client.sh
./scripts/test_edit_file_tool.sh
./scripts/test_terminal_element.sh
./scripts/check_x11_client_ownership.sh
./scripts/check_edit_file_tool_ownership.sh
./scripts/check_terminal_element_ownership.sh
./scripts/sanitize_ranks_82_84_86.sh
```

The [batch validation record](translations/validation/ranks_82_84_86_validation.json) records compiled
source and binary hashes, behavior and ownership gates, native symbol coverage
and measured resource release. The [toolchain record](translations/compiler_limitations/ranks_82_84_86_toolchain.json)
pins the compiler, ownership reference and sanitizer flags. Per-module adapter
and compiler limitation guides explain native integration boundaries and
supported ownership lowerings.

The final batch passed **34 focused test functions, 22 rejected ownership-misuse
fixtures and three compiled/executed positive controls**. Complete native builds
verified **377 mapped V function symbols** and the two bodyless interface
signatures. Ordinary and GCC AddressSanitizer runs each recorded **441 native
acquisitions and 441 final releases**; the positive controls separately recorded
nine of each. These are native resource lifetime checks. ASan leak detection is
disabled, and live X11, GPUI and agent edit-session integrations still require
the documented native adapters.

### Ranks 57, 59 and 61

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and its pinned [`-ownership` rules](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
Check all production declarations, compile the native modules, run the combined example, and audit the exact sources:

```sh
V_COMPILER=/absolute/path/to/v ./scripts/build_ranks_57_59_61.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_57_59_61.py /path/to/pinned/zed
```

Run the focused behavior, imported-module cleanup, ownership rejection and sanitizer gates:

```sh
export V_COMPILER=/absolute/path/to/v
./scripts/test_ranks_57_59_61.sh
python3 scripts/check_gpuiapp_ownership.py
python3 scripts/check_gpuiapp_callback_ownership.py
python3 scripts/check_collabrpc_ownership.py
python3 scripts/check_gpuiplatform_ownership.py
./scripts/sanitize_ranks_57_59_61.sh
```

The independent exact-source audit covers **661 function bodies, 138 interface declarations,
1,594 comments and 144 production macro invocations**, plus **269 closure sites, 73 derive sites
and 15 async blocks**. Production declarations remain distinct from external adapter contracts.
The [ownership guide](translations/validation/ranks_57_59_61_ownership.md) describes the Rust-to-V lifetime choices.
The [toolchain record](translations/compiler_limitations/ranks_57_59_61_toolchain.json) and
[validation record](translations/validation/ranks_57_59_61_validation.json) identify the compiler, tested source
hashes, build results and ownership checks.

### Ranks 74, 76 and 80

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and its pinned [`-ownership` rules](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
Compile every production body, run the combined example, and audit the exact sources:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_74_76_80.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_74_76_80.py /path/to/pinned/zed
```

The exact-source audit covers **268 function bodies, 262 comments and 49 macro
invocations**, plus **438 closure sites, 30 derived-trait sites and two separate
async blocks**. The closure ledger is a lexical coverage check; source review and
focused regressions assess behavior. Nine explicitly test-only helpers and three
files' inline test modules are excluded. The GPUI benchmark-support algorithms
remain part of the production translation.

```sh
export V_COMPILER=/absolute/path/to/latest/v
./scripts/test_terminal_panel.sh
./scripts/test_randomized_element_tree.sh
./scripts/test_remote_servers.sh
./scripts/check_terminal_panel_ownership.sh
./scripts/check_randomized_element_tree_ownership.sh
./scripts/check_remote_servers_ownership.sh
./scripts/sanitize_ranks_74_76_80.sh
```

The [batch validation record](translations/validation/ranks_74_76_80_validation.json) records the
compiled source and binary hashes, behavior and ownership gates, native symbol
coverage and measured resource release. The [toolchain record](translations/compiler_limitations/ranks_74_76_80_toolchain.json)
pins the compiler, ownership reference and sanitizer flags. Per-module adapter
and compiler limitation guides explain the native integration boundaries and
supported ownership lowerings.

Final validation passes **63 behavior tests, 21 exact-location ownership
rejections and three compiled/executed positive controls**. Complete native
libraries contain all **580 mapped symbols**. The behavior suites balance
**641 native acquisitions and 641 final releases**, with callback service
liveness checked during release. All three suites also pass GCC AddressSanitizer
for invalid accesses and frees; allocation leak detection is disabled as
documented in the validation record.

### Ranks 68, 70 and 72

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4).
Compile every production body with `-ownership -no-skip-unused -shared`, then run
the combined example and exact-source audit:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_68_70_72.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_68_70_72.py /path/to/pinned/zed
```

The exact-source audit covers **208 function bodies, 10 interface declarations,
426 comments and 105 production macro invocations**, plus 255 closure sites and
eight derived-trait sites. Inline upstream test modules
are excluded from the implementation inventory; focused V regression suites
exercise the translated algorithms, continuations and owner lifetimes.

```sh
export V_COMPILER=/absolute/path/to/latest/v
./scripts/test_util_paths.sh
./scripts/test_vim_command.sh
./scripts/test_wayland_client.sh
./scripts/check_util_paths_ownership.sh
./scripts/check_vim_command_ownership.sh
./scripts/check_wayland_client_ownership.sh
./scripts/sanitize_ranks_68_70_72.sh
```

The [batch validation record](translations/validation/ranks_68_70_72_validation.json) identifies the
compiled source hashes, runtime tests, ownership diagnostics and native symbol
checks. The [toolchain record](translations/compiler_limitations/ranks_68_70_72_toolchain.json) pins the compiler
and ownership reference. Module adapter guides describe the native integration
boundaries; compiler limitation guides record measured ownership lowerings.

### Ranks 62, 64 and 66

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4).
Build every production body with `-ownership -no-skip-unused -shared`, then run
the combined example:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_62_64_66.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_62_64_66.py /path/to/pinned/zed
```

The exact-source audit covers **292 function bodies, 42 interface declarations,
362 comments and 101 production macro invocations**. The per-module adapter
guides include behavior and ownership checks. To run the shared sanitizer gate:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/sanitize_ranks_62_64_66.sh
```

The [batch validation record](translations/validation/ranks_62_64_66_validation.json) identifies the
compiled source hashes, focused runtime tests, ownership diagnostics and native
symbol checks. The [toolchain record](translations/compiler_limitations/ranks_62_64_66_toolchain.json) pins the
compiler and ownership reference. Native service boundaries and measured
compiler lowerings are documented in each module's adapter and limitation guides.

### Ranks 51, 53 and 55

The original validation used the ownership-enabled V compiler recorded in
[the toolchain record](translations/compiler_limitations/ranks_51_53_55_toolchain.json). Compile every production
body and run the combined example with:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_51_53_55.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_51_53_55.py /path/to/pinned/zed
```

The independent audit compares **268 production function bodies, 103 comments
and 129 macro sites** against the exact pinned Rust files. It also checks
the keymap-editor SQL schema/queries and the migration engine's exact registry
order and lazy-query definitions. One collaboration-panel test-support helper
and the keymap-editor/migrator inline test modules are excluded.

```sh
export V_COMPILER=/absolute/path/to/latest/v
for module in keymapeditor migrator collabpanel; do
  ./scripts/test_${module}.sh
  python3 scripts/check_${module}_ownership.py
done
./scripts/sanitize_ranks_51_53_55.sh
```

The [ownership guide](translations/validation/ranks_51_53_55_ownership.md) describes the translated
lifetimes and adapter contracts; the [validation record](translations/validation/ranks_51_53_55_validation.json)
records native builds, focused behavior checks, rejected ownership misuse and
sanitizer results. Native services and dated migration implementations remain
explicit host dependencies. The recorded toolchains preserve earlier validation history.

The recorded batch passes **38 behavior scenarios**, **23 ownership rejection
fixtures plus three valid controls**, and AddressSanitizer for all three suites.
Native handle accounting balances **802 acquisitions and 802 final releases**.

### Ranks 45, 47 and 49

The original validation used the ownership-enabled V compiler recorded in
[the toolchain record](translations/compiler_limitations/ranks_45_47_49_toolchain.json), the same compiler
artifact as ranks 44/46/48 and 50/52/54. They use the current `'a` lifetime
syntax. Build every production declaration and the combined example with:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_45_47_49.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_45_47_49.py /path/to/pinned/zed
```

The independent source audit checks **286 function bodies, one trait declaration,
232 comments and 40 macro invocations** against the exact pinned Rust files.
It also compares the preview migration and queries with Rust and exercises their
SQLite behavior, including replacement, workspace isolation and cleanup.
The focused behavior and ownership runners use the same compiler:

```sh
export V_COMPILER=/absolute/path/to/latest/v
for module in displaymap markdownpreview hoverpopover; do
  ./scripts/test_${module}.sh
  python3 scripts/check_${module}_ownership.py
done
./scripts/sanitize_ranks_45_47_49.sh
```

See [ownership mapping](translations/validation/ranks_45_47_49_ownership.md) and
[validation results](translations/validation/ranks_45_47_49_validation.json) for the tested scope.
The sanitizer run uses `-gc none` and AddressSanitizer to check invalid accesses
and frees. Leak detection is disabled; the regression suites separately account
for every native resource's final release.
Missing native or sibling functionality is isolated in each module's typed
adapter contracts. The earlier toolchains remain recorded as validation history; all modules now use the current lifetime syntax.

### Ranks 56, 58 and 60

The original validation used the unmodified ownership compiler from V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4).
Build every production body with `-ownership -no-skip-unused -shared`, then run
the combined example:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_56_58_60.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_56_58_60.py /path/to/pinned/zed
```

The pinned-source audit covers **254 function bodies, three interface
declarations, 356 comments and 44 production macro invocations**. The separate
behavior and ownership checks exercise translated algorithms and resource
lifetimes:

```sh
export V_COMPILER=/absolute/path/to/latest/v
export V_FORMATTER=/absolute/path/to/v
for module in bufferdiff contextmenu gpuilist; do
  ./scripts/test_${module}.sh
done
python3 scripts/check_bufferdiff_ownership.py
./scripts/sanitize_ranks_56_58_60.sh
```

The context-menu and list test runners include their ownership fixtures; the
buffer-diff ownership fixtures are invoked separately above.

The [batch validation record](translations/validation/ranks_56_58_60_validation.json) identifies the
compiled sources, tests, ownership diagnostics and sanitizer scope. The
[toolchain record](translations/compiler_limitations/ranks_56_58_60_toolchain.json) contains the exact compiler
pin and flags. The module adapter guides describe external services and the
ownership representations used at those boundaries. The earlier
[ownership lowering guide](translations/validation/ranks_44_46_48_ownership.md) and
[observed compiler limitations](translations/compiler_limitations/macos_window_compiler_limitations.md)
explain the supported source forms used by this compiler.

### Ranks 50, 52 and 54

The original validation used unmodified V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and the same validated ownership compiler as ranks 44/46/48. Build all three
complete modules with `-no-skip-unused -shared` and run their combined production
example with:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_50_52_54.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_50_52_54.py /path/to/pinned/zed
```

The source audit checks all 334 production functions, 550 comments and 452
macro invocations in this batch. It also independently compares all 12 complete
thread-metadata SQL migrations and 13 runtime queries with the pinned Rust
source. The metadata test runner executes the migrations and queries against
SQLite, including historical thread-ID/link migration and draft/orphan cleanup.

Run the focused behavior and ownership checks with the same compiler:

```sh
export V_COMPILER=/absolute/path/to/latest/v
for module in vimhelix macoswindow threadmetadatastore; do
  ./scripts/test_${module}.sh
  python3 scripts/check_${module}_ownership.py
done
```

The [batch validation record](translations/validation/ranks_50_52_54_validation.json) records source
coverage, native compilation, behavior, ownership and sanitizer results. The
[toolchain record](translations/compiler_limitations/ranks_50_52_54_toolchain.json) identifies the exact
compiler and flags. The [ownership guide for the compiler](translations/validation/ranks_44_46_48_ownership.md)
and each module's adapter guide explain the supported source lowerings and host
boundaries. Focused memory checks can be repeated with
`V_COMPILER=/absolute/path/to/latest/v ./scripts/sanitize_ranks_50_52_54.sh`.

### Ranks 44, 46 and 48

The original validation used unmodified V commit
[`bcc7f9b`](https://github.com/vlang/v/commit/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4)
and its current [`-ownership` rules](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
Borrowed lifetimes use the current `'a` spelling. Use the latest V compiler
prepared by `scripts/update_v.sh` for current builds.
Compile their standalone libraries and run the combined production example with:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_44_46_48.sh
python3 scripts/check_translation.py
python3 scripts/audit_ranks_44_46_48.py /path/to/pinned/zed
```

The [batch validation record](translations/validation/ranks_44_46_48_validation.json) records the
compiler/source hashes, module and combined builds, regression results and
ownership rejection checks. Each module also has a `test_*` runner and an
ownership-check script. Native adapters are explicitly described in the three
adapter guides above. The [compiler behavior and translation guide](translations/validation/ranks_44_46_48_ownership.md)
records the tested ownership representations, including explicit receiver
functions where current V method metadata does not preserve cleanup.

### Earlier modules

The earlier compiler and validation history are preserved in
[docs/toolchain.json](translations/compiler_limitations/toolchain.json). These modules now use the same latest
upstream V and apostrophe lifetime syntax as the rest of the repository. The
historical compiler patches are not part of the current build.

Bedrock, Zeta Prompt and BlockMap each passed native compilation, shared-library compilation and their regression and ownership checks. The previous 31-module native build hit this workspace's memory limit: the validated preallocated compiler exited **137** at **5,039,364 KiB** peak RSS. That result belongs to ranks 32, 34 and 36. The ranks 38/40/42 batch brought the repository to 34 modules, and ranks 44/46/48 brought it to 37. Ranks 50/52/54 bring it to 40; each batch has a separate focused build. The new batch does not claim a successful full-repository native build.

```sh
./scripts/build.sh
# Or select the compiler explicitly:
V_COMPILER=/absolute/path/to/latest/v ./scripts/build.sh
# Run only after the combined build succeeds:
./build/zed_acp_thread
```

The legacy script checks the earlier thirty-four whole modules and builds a shared library for each module, including `liblanguagebuffer.so`, `liblspcommand.so`, and `libeditorsplit.so`, then attempts a combined example with **`-ownership -enable-globals`**. The executable and ownership-sensitive constructors reject compilation without ownership checking. Globals retain atomic identity/version counters, the process-wide quit guard, and the native terminal final-release queue. The example uses production operations only; the earlier project-search self-test invocation has been replaced with glob splitting and Unicode smart-case output.

The imported modules use `-nocache`, and the larger module builds use
`-no-parallel`, as recorded in the build script. Ownership and generic-instance
checks remain enabled. Use the latest unmodified V compiler described above;
patches under `scripts/toolchain/` apply only to the historical revisions named
in their filenames.

### Project Panel, Sidebar and MultiBuffer regression suites

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_projectpanel.sh
V_COMPILER=/absolute/path/to/v ./scripts/test_sidebar.sh
V_COMPILER=/absolute/path/to/v ./scripts/test_multibuffer.sh
```

These runners compile regression executables directly with `-ownership -enable-globals -nocache -no-parallel`. They exercise the translated production behavior with explicit native fixtures. Source inventories and indexed comment ledgers are audited separately; external Rust test modules and guarded test-support functions remain excluded. The [batch validation record](translations/validation/ranks_23_25_27_validation.md) records the pinned compiler, source digests, native build and regression results, and combined application validation.

The ownership follow-up for ranks 23, 25 and 27 uses V's `sync.arc.Arc` and
`sync.arc.Weak` for shared resources and weak captures, `Drop` for scope cleanup,
and `&'a` / `['a]` for borrowed state and iterators. Sidebar thread rows and
Project Panel selection captures share immutable allocations. MultiBuffer
strong handles move by value and must be cloned explicitly to retain another
owner. Native IDs remain routing labels; they do not replace V ownership.
See the [ownership mapping and validation](translations/validation/ranks_23_25_27_ownership.md)
for host lifecycle contracts and API changes.

The compiler rejection checks verify that invalid moves and escaping borrows
are rejected at the public API boundary:

```sh
V_COMPILER=/absolute/path/to/latest/v python3 scripts/check_ownership.py
V_COMPILER=/absolute/path/to/latest/v ./scripts/test_ownership_asan.sh
```

The sanitizer runner compiles all three modules' regression suites with
`-ownership -gc none` and AddressSanitizer. It checks invalid memory accesses
and double frees; native lifetime assertions count final releases separately.
Select another compatible C compiler with `OWNERSHIP_CC=clang` if needed.

### Agent thread, Markdown and project search regression suites

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_agentthread.sh
V_COMPILER=/absolute/path/to/v ./scripts/test_markdownview.sh
V_COMPILER=/absolute/path/to/v ./scripts/test_projectsearch.sh
```

These runners compile the regression executables directly with `-ownership -enable-globals -nocache -no-parallel`. They exercise local production behavior using explicit native-service fixtures, including authorization races and shared grants, Markdown source mapping and rendering, and asynchronous project-search state. The source's inline Rust test modules remain outside the translation scope. The [combined validation record](translations/validation/parallel_ports_validation.md) reports **161 passing native regressions**, all three standalone libraries, and the successful twenty-two-module application build and execution.

### GPUI window regression suite

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_gpuiwindow.sh
```

The runner compiles every window suite directly with `-ownership -enable-globals -nocache -no-parallel`. Regressions cover focus leases and weak handles, nested arena scopes, callback lifetimes, frame throttling and forced-render retention, window placement and native events, frame reuse, pixel geometry, atlas misses, input propagation, deferred work and missing adapters. Native services are supplied by explicit fixtures; these checks do not open a native GPUI window. The original inline Rust test modules remain outside the translation scope.

### Outline panel regression suite

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_outlinepanel.sh
```

The runner compiles all five suites directly with `-ownership -enable-globals -nocache -no-parallel`. Regressions exercise overlapping and nested outlines, UTF-8 search context and native anchor biases, retained shared caches, editor/settings events, filesystem generation, fuzzy continuations, selection and folding, persistence, native UI callbacks, icon completion, and cancellation. The combined example constructs and renders an empty outline panel. Native services remain explicit placeholders; requests wait for actual completions. The upstream inline Rust tests are outside the translation scope.

### Git store regression suite

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_gitstore.sh
```

Each suite compiles directly with `-ownership -enable-globals -nocache -no-parallel`. Focused regressions exercise typed native completions, repository and path state, staged index patches, captured worker state, snapshot updates, RPC argument validation, streaming chunk boundaries, shared-session generations, blame, and permalinks. Native Git, filesystem, encoding, diff, crypto, and transport dependencies remain explicit adapter requests. A request remains pending until its actual result is supplied. The source's inline Rust tests are excluded from the port.

### Editor element regression suite

```sh
./scripts/test_editorelement.sh
# Or select the compiler explicitly:
V_COMPILER=/absolute/path/to/v ./scripts/test_editorelement.sh
```

This directly compiles and runs every editor regression suite with `-ownership -enable-globals -nocache`. The tests cover supplied native measurements, Unicode byte positions, selection and block layout, clipping, scrolling, paint paths, action continuations, frame retries and retained ownership. The combined example renders an empty editor using explicitly supplied fixture font metrics and indicator shapes. A real graphical host must supply native measurements and execute the emitted paint/effect records. The original Rust inline test module remains outside the translation scope.

### Existing Git panel regression suite

The separate fifth-port implementation includes a focused translation regression runner:

```sh
./scripts/test_gitpanel.sh
# Or select the compiler explicitly:
V_COMPILER=/absolute/path/to/v ./scripts/test_gitpanel.sh
```

The runner compiles and runs each test file with `-ownership -enable-globals -nocache`. Direct compilation also avoids the earlier compiler pin's bundled test-driver bootstrap issue. The fifth-port validation record reports 41 tests of the translated model and host continuations; the upstream inline test module is excluded. These are existing tests and prior results. No tests were added or run for the sixth ThreadView or eighth AgentPanel ports. The fourth LSP port and the earlier integration also skipped tests.

### Compiler bootstrap

The shared bootstrap used locally and in CI always fetches the latest upstream V:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
"$V_COMPILER" -version
```

For a separately managed installation, use the standard upstream setup and
update commands:

```sh
git clone --depth 1 https://github.com/vlang/v.git /your/path/v
cd /your/path/v
make
./v up
```

Then set `V_COMPILER=/your/path/v/v` when running this repository's scripts.
Keep `-ownership` enabled. Compiler and bootstrap revisions in
[docs/toolchain.json](translations/compiler_limitations/toolchain.json), the earlier batch manifests and
`scripts/toolchain/` are historical reproduction metadata; do not apply their
patches to the current compiler.

Run `python3 scripts/check_ownership.py` for the existing public-API rejection
cases and `python3 scripts/check_toolchain_borrowed_fields.py` for borrowed-field
escape and caller-owned-view probes. Record the actual current compiler version
alongside new validation results.

## Language buffers, LSP commands and split editors

Ranks 38, 40 and 42 were translated in parallel from the pinned source files.
The batch covers **649 production function bodies, 21 interface declarations and
615 preserved source-prefix comments**. The prefix ledgers also retain comments
inside excluded test-support helpers; the function maps explicitly mark those
helpers as excluded.

The [focused example](examples/ranks_38_40_42/main.v) combines all three modules
with their existing dependencies. After the compiler bootstrap above, run:

```sh
export V_COMPILER=/absolute/path/to/latest/v
./scripts/build_ranks_38_40_42.sh
python3 scripts/check_translation.py
./scripts/test_languagebuffer.sh
./scripts/test_lspcommand.sh
./scripts/test_editorsplit.sh
python3 scripts/check_languagebuffer_ownership.py
python3 scripts/check_lspcommand_ownership.py
python3 scripts/check_editorsplit_ownership.py
```

Each module also has a corresponding `test_<module>_asan.sh` runner. All targets
retain `-ownership -enable-globals -nocache -no-parallel`. The new ports use owning
values, real Arc/Weak resources, scoped borrows and named lifetimes. Native host
registration and asynchronous completion contracts are described in their adapter
guides.

Buffer character classification and lowercase conversion use the exact Unicode
tables from the Rust 1.100.0 toolchain pinned by Zed. The
[Unicode provenance](translations/reports/language_buffer_unicode.json) records the data source,
generator and exhaustive reference digests, including combining alphabetic
characters and lowercase expansion. See the
[batch validation report](translations/validation/ranks_38_40_42_validation.md) for measured build,
behavior, lifetime and ownership-check results and the remaining host boundaries.

## Bedrock, Zeta prompt and editor block map

Ranks 32, 34 and 36 were translated in parallel from the pinned Zed sources.
Their ownership boundaries use V owning values and explicit moves, shared
`sync.arc` owners, borrowed references and named lifetimes. Read-only input
views borrow their source; retained independent snapshots are cloned. Missing
sibling and native functions have typed adapters, with missing work reported
explicitly rather than completed implicitly.

The [combined example](examples/ranks_32_34_36/main.v) compiles these three modules
and their MultiBuffer dependency together in one V program, then prints examples
of their translated logic. It built and ran successfully with the validated
`v_ownership_serial` compiler. The [build-and-run script](scripts/build_ranks_32_34_36.sh)
uses `-ownership -enable-globals -nocache -no-parallel`:

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/build_ranks_32_34_36.sh
```

This successful three-module example is separate from the full 31-module build
whose memory limit is documented in [Build](#build).

```sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/test_bedrock.sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/test_zetaprompt.sh
V_COMPILER=/absolute/path/to/latest/v ./scripts/test_blockmap.sh
V_COMPILER=/absolute/path/to/latest/v python3 scripts/check_bedrock_ownership.py
V_COMPILER=/absolute/path/to/latest/v python3 scripts/check_zetaprompt_ownership.py
V_COMPILER=/absolute/path/to/latest/v python3 scripts/check_blockmap_ownership.py
V_COMPILER=/absolute/path/to/latest/v python3 scripts/check_toolchain_borrowed_fields.py
```

The runners exercise translated production behavior and ownership boundaries.
The source coverage checker audits all **302 production function mappings and 557 comments**
in these ports. The original Rust inline tests remain outside the translation
scope. See the [batch validation record](translations/validation/ranks_32_34_36_validation.md) for
the exact compiler, commands, results and external integration boundaries.

## Worktree, settings UI and workspace persistence

These three modules were translated in parallel against the existing pinned ranking. Regenerate their source records with:

```sh
python3 scripts/record_worktree_translation.py /path/to/zed/crates/worktree/src/worktree.rs
python3 scripts/record_settings_ui_translation.py /path/to/zed/crates/settings_ui/src/settings_ui.rs
python3 scripts/record_workspace_persistence_translation.py /path/to/zed/crates/workspace/src/persistence.rs
```

Each port has a function map, an exact comment ledger, explicit ownership/lifetime contracts and a native adapter guide. The combined example calls each module's `example_summary()` on local production state. [Batch validation](translations/validation/ranks_26_28_30_validation.md) records coverage, full-module native compilation and the combined application build without running tests.

## Workspace pane, ACP v2 and Git graph

The three modules have independent owned state and native boundaries. Regenerate their source records with:

```sh
python3 scripts/record_workspace_pane_translation.py /path/to/zed/crates/workspace/src/pane.rs
python3 scripts/record_acpv2_translation.py /path/to/zed/crates/agent_servers/src/acp/v2.rs
python3 scripts/record_git_graph_translation.py /path/to/zed/crates/git_ui/src/git_graph.rs
```

`workspacepane` retains pane and item state across save/close continuations; `acpv2` owns its distinct session and RPC state; `gitgraph` retains graph, search, selection and presentation state. Their adapter guides describe required native data, ownership and completion contracts. The combined example invokes each module's `example_summary()` using production model operations. These examples do not run test suites or fabricate external operation success.

## ACP v1 connection code layout

| Files in `acpv1/` | Responsibility |
| --- | --- |
| `rpc*.v`, `protocol_*.v`, `root_*.v` | Owned requests, typed errors, response ordering and foreground drains, exact JSON integers, task continuation registry |
| `stdio*.v`, `capabilities.v`, `auth.v`, `prompt.v` | Native startup/shutdown contracts, client handlers, negotiation, authentication/status, prompt conversion and cancellation handling |
| `session*.v` | Canonical session/thread owners, shared pending operations, weak references, abandonment and replacement, session list |
| `config*.v`, `directories.v`, `mcp.v` | Shared configuration cells, settings observation, dependent default retries, mode rollback, directory and MCP conversion |
| `handlers*.v`, `permission_handlers.v`, `terminal_handlers.v` | Foreground client dispatch, permissions, elicitations, file access, subagent updates, terminal state and resource disposal |
| `source_comments.v` | All 55 indexed production source comments |

Regenerate the records with `python3 scripts/record_acpv1_translation.py /path/to/zed/crates/agent_servers/src/acp/v1.rs`. Run the focused native regression executables with `V_COMPILER=/absolute/path/to/latest/v ./scripts/test_acpv1.sh`. Every test is compiled directly with `-ownership -enable-globals -nocache -no-parallel`.

## Zed application code layout

| Files in `zedapp/` | Responsibility |
| --- | --- |
| `types.v`, `host.v` | Owned entity snapshots, task results, typed native requests/completions, ordered effects and continuation pumping |
| `workspace_*.v` | Application initialization, platform window options, workspace/pane observers, file-watcher errors, panels and widgets |
| `actions_*.v` | Action definitions, all workspace action callbacks, About window UI, process-wide quit confirmation and parallel log loading |
| `settings_*.v` | Settings errors, notification callbacks, settings/AGENTS watchers, keymap migration and priorities, AI filtering and theme barriers |
| `files.v`, `files_runtime.v`, `files_types.v`, `files_example.v` | New windows, remote projects, project/global configuration files, bundled editors, filesystem continuations and the exact worktree task example |
| `source_comments.v` | All 89 indexed production source comments |

Regenerate rank-18 records with `python3 scripts/record_zed_app_translation.py /path/to/zed/crates/zed/src/zed.rs`. The balanced-module scanner excludes the inline test module at lines 2,885–10,686. Coverage includes the native `puts` declaration and all three action macros.

## GPUI window code layout

| Files in `gpuiwindow/` | Responsibility |
| --- | --- |
| `core_*.v`, `support.v` | Placement and construction, native callbacks, frame demand and pacing, observers, focus, retained native snapshots and deferred continuations |
| `models_*.v`, `focus_handles.v`, `arena.v`, `frame.v`, `timing.v`, `handles.v`, `ids.v` | Shared invalidators, strong/weak focus leases, nested UI-thread arenas, frame state, timeout ownership, window handles and element identities |
| `render_*.v`, `paint_*.v`, `layout_*.v`, `element_state.v` | Scoped styles and IDs, frame/root/tooltip/deferred rendering, owned state, native layout and atlas contracts, snapping and paint geometry |
| `input_*.v`, `action_*.v`, `prompts.v`, `a11y.v`, `inspector.v` | Callback registry ownership, capture/bubble traversal, pending key chords, touch and momentum, action bindings, prompt completions, accessibility and inspector behavior |
| `source_comments.v` | All 1,124 indexed production-prefix source comments |

Regenerate the records with `python3 scripts/record_window_translation.py /path/to/zed/crates/gpui/src/window.rs`. The inventory explicitly includes `const fn` so the test-only `HitboxId::placeholder` is recorded and excluded correctly.

## Dev container code layout

| Files in `devcontainer/` | Responsibility |
| --- | --- |
| `types.v`, `core.v`, `entrypoints.v` | Configuration, owned values, variable substitution, identity, image selection, read/spawn entry points |
| `features_*.v` | Local and OCI features, feature ordering, Dockerfile/install-wrapper generation, metadata and resource merging |
| `compose_*.v` | Compose loading and extension, runtime overrides, volume/env/mount precedence, service startup and project naming |
| `lifecycle_*.v` | Dockerfile expansion, image builds, platform UID updates, Docker run construction and lifecycle commands |
| `host.v`, `json_helpers.v` | Typed external adapter requests, service identities, explicit errors, owned JSON cloning |
| `paths.v`, `hash.v`, `helpers.v`, `post_start.v`, `unicode.v` | Path components, Rust-compatible identity hashing, metadata, shell construction and Unicode identifiers |
| `source_comments.v` | All 158 indexed production source comments |

Regenerate rank-16 records with `python3 scripts/record_devcontainer_translation.py /path/to/zed/crates/dev_container/src/devcontainer_manifest.rs`. The source's singular `mod test` block is excluded by the balanced-module scanner.

## Native agent code layout

| Files in `nativeagent/` | Responsibility |
| --- | --- |
| `types.v`, `core.v`, `commands.v` | Owned protocol values, agent identity, task registry, construction/release, jitter, slash-command parsing and dispatch precedence, MCP conversions |
| `catalog_*.v` | Skill discovery, scoped overrides, byte budgets, global scan/watch, project context, rules, trust, command publication, typed filesystem completions |
| `execution_*.v` | Session lifecycle, save workers, receipt/execution separation, command preparation, cancellation, retry timing, event streams and asynchronous continuations |
| `protocol_*.v` | Model selection, session traits, telemetry, subagents, sibling hosts, terminal creation/output/wait/kill and ownership release |
| `source_comments.v` | All 342 indexed source comments from both production sections |

Regenerate the rank-14 source records with `python3 scripts/record_native_agent_translation.py /path/to/zed/crates/agent/src/agent.rs`. The script deliberately includes production code after the inline test module; the external `mod tests;` declaration near the top is not treated as the end of the source.

## Editor core code layout

| Files in `editorcore/` | Responsibility |
| --- | --- |
| `types.v`, `buffer.v`, `foundation.v`, `history.v` | Shared owned data, UTF-8 buffer/anchor adapter, visibility and selection history |
| `state_*.v` | Construction, settings accessors, source callbacks, gutters, snippets and context menus |
| `editing_*.v` | Line and selection edits, indentation, transformations, undo/redo, breakpoints, rename and formatting |
| `events_*.v` | Blocks, minimap, highlights, buffer/settings events, LSP tasks, metadata, focus and actions |
| `snapshot.v`, `completion.v`, `semantics.v` | Source-local display calculations, completion edits, label styling and project semantic adapters |
| `render.v` | EditorElement bridge, erased input handles, subscriptions and prompt controls |
| `*_comments.v` | All 349 source comments with original line markers |

## Outline panel code layout

| Files in `outlinepanel/` | Responsibility |
| --- | --- |
| `panel_core.v`, `panel_types.v`, `runtime.v` | Construction, loading, persistence, workspace actions, owned continuations and cancellation |
| `navigation.v`, `folding.v`, `path_actions.v` | Selection, editor activation and scrolling, directory/buffer folding, menus and path actions |
| `models_types.v`, `outline_models.v`, `search_models.v` | Tagged model identity, nested/overlapping outline algorithms, UTF-8 search context and shared highlighting |
| `contents_*.v`, `generation_*.v` | Filesystem sections, outline requests, search/fuzzy generation, filtering, selection recovery and coalesced updates |
| `events.v`, `panel_traits.v` | Editor/settings/theme callbacks, lifecycle, docking and settings mutations |
| `render_*.v`, `ui_types.v` | UI hierarchy, callbacks, native icons, lazy lists, indent guides and rendering descriptors |
| `support.v`, `snapshots.v` | Explicit native request/effect contracts, captured snapshot projections and shared GitStore types |
| `source_comments.v` | Complete indexed preservation of all production comments |

## Git store code layout

| Files in `gitstore/` | Responsibility |
| --- | --- |
| `store_core.v`, `store_repositories.v`, `store_events.v` | Local/remote store construction, worktree routing, repository discovery/parking, settings, trust and buffer events |
| `store_sharing.v`, `store_operations.v`, `store_runtime.v` | Downstream snapshots, captured asynchronous work, blame/permalink and filesystem continuations |
| `repository_*.v` | Repository lifecycle, serial jobs, object-read limits, operation pipelines, two-phase scans, graph/search/commit readers, fetch timers and askpass |
| `models_*.v`, `snapshots.v`, `protocol.v`, `paths_*.v` | Owning domain/protocol values, status aggregates and deltas, path conversions, permalink metadata, worktree cleanup |
| `diff_*.v`, `buffer_*.v`, `index_file.v` | Native diff contracts, shared bases, pending index edits, staging, recalculation, conflict parsing and display diffs |
| `rpc_*.v`, `support.v`, `store_types.v` | All source RPC handlers, typed host requests/completions and stored continuations |
| `source_comments.v` | Complete source-indexed comment preservation, including production code after the test module |

## ACP thread code layout

| Files | Responsibility |
| --- | --- |
| `models.v` | Metadata, message identities, elicitation lifecycle, compaction, entry helpers |
| `content.v` | Source blocks, rendering decisions, versions, Markdown, resources, images, audio |
| `plans.v`, `thread_plans.v` | Plan replacement, entry reuse, visibility, fallback, usage and retry metadata |
| `tool_calls.v`, `tool_call_content.v`, `thread_tools.v` | v1/v2 patches, status authority, permissions, content preparation, locations |
| `thread_types.v`, `thread_base.v`, `thread_state.v` | Sessions, subagents, activity, notifications, usage, retention |
| `thread_messages.v`, `thread_streaming.v` | Upserts, chunk merging, message links, compaction, UTF-8 streaming |
| `thread_submission.v`, `thread_cancel.v` | Settlement, turn generations, cancellation, refusal cleanup, rewind |
| `thread_legacy.v` | v1 update dispatch |
| `thread_files.v`, `thread_terminals.v` | File-operation sequencing, terminal registration and provider events |
| `*_support.v` | Explicit external dependency placeholders and data contracts |

## Conversation view code layout

| Files in `conversation/` | Responsibility |
| --- | --- |
| `model.v`, `model_support.v`, `profile_support.v` | Error classification, native profiles, ordered permission queues and selection |
| `server.v`, `server_types.v`, `server_support.v` | View state, sessions, connection startup, authentication and external contracts |
| `events.v`, `event_support.v` | Thread event handling, activity completion, draft persistence and editor operations |
| `input.v` | Selection buffering, file drops, native accessors, reauthentication and logout |
| `ui.v`, `ui_support.v`, `render.v` | Typed element trees, event callbacks, request forms, error states and plan labels |
| `notifications.v` | Visibility, sounds, notification windows, font and Mermaid invalidation |
| `code_spans.v` | Worktree snapshots, path candidates and resolution cache |
| `support.v` | Host effects, event context and external selection payloads |

## ThreadView code layout

`ThreadView` shares the `conversation/` module with the second source and calls the existing ACP thread and conversation implementations directly.

| Files in `conversation/` | Responsibility |
| --- | --- |
| `thread_core*.v`, `thread_recovery_json.v`, `thread_send.v`, `thread_queue.v` | Recovery serialization, submission and cancellation continuations, protected drafts, queue processing, turn timing, title editing and editor transitions |
| `thread_controls*.v`, `thread_settings.v` | Activity and permission cards, edited files, plans and compaction, queued-message controls, context menus, token usage, model speed and thinking effort |
| `thread_status*.v`, `thread_errors.v` | Sandbox snapshots, skill warnings, session notices, model/provider error decisions and retry-after-completion logic |
| `thread_entries*.v`, `thread_navigation.v`, `thread_tools.v`, `thread_output.v` | Transcript layout, subagent and tool-call cards, selection and search, output blocks, terminal/diff/read-file render decisions and captured actions |
| `thread_feedback.v`, `thread_helpers.v`, `thread_runtime_types.v`, other `thread_*.v` | Construction and final rendering, parent-view routing, feedback, retained spinners, numbered code, Markdown and link host contracts |
| `thread_*_comments.v` | Exact source-indexed comment ledgers for the sixth file |

## AgentPanel code layout

The `agentpanel` module calls the translated conversation, ThreadView, and ACP thread code. The unported GPUI services use typed snapshots, request records, and completion methods.

| Files in `agentpanel/` | Responsibility |
| --- | --- |
| `types.v`, `panel.v`, `helpers.v` | Shared panel state, project/workspace snapshots, workspace actions, rules, selection mentions, conflict prompts, account labels |
| `persistence.v`, `sibling.v` | Compatible saved panel JSON, restoration continuations, native model overrides and sibling worktree creation |
| `drafts.v`, `retention.v`, `threads*.v` | Draft lifecycle, retained conversations, title regeneration, native thread callbacks and metadata |
| `terminal*.v` | Terminal identity, startup, title editing, metadata, bell notifications and visibility |
| `panel_traits.v`, `ui*.v`, `rendering*.v`, `imports_exports.v` | Dock behavior, menu callbacks, font settings, clipboard/JSON/drop continuations, onboarding and element trees |
| `*_comments.v` | Exact source-indexed comment ledgers |

## Settings-page code layout

| Files in `settingspage/` | Responsibility |
| --- | --- |
| `types.v`, `runtime.v`, `pages.v` | Owned settings values, executable field lenses, host/window contracts, language inheritance, mode exclusion, page order, and enum discriminants |
| `general_*`, `appearance_*`, `editor_*` | General, Developer, Appearance, Keymap, and Editor pages; theme, font, autosave, gutter, and keymap callbacks |
| `languages_*`, `search_*`, `layout_*`, `panels_*`, `debugger_*` | Language navigation, files/search, window layout, panel controls, debugger settings, and specialized field callbacks |
| `terminal*`, `version_control*`, `collaboration*`, `ai*`, `network.v` | Terminal enums, Git controls, audio settings/actions, AI configuration, sidebar migration, and network settings |
| `language_data.v`, `language_behavior.v` | Language/editor sections, global-only controls, LSP/Prettier settings, semantic-token descriptions, and edit-prediction policy |
| `*_comments.v` | Exact production-prefix source comments, indexed by Rust line number |

The `emit_settings_*.py` scripts preserve declarative literals and record the source closures. Nontrivial callbacks remain explicit V code. The module does not execute Rust or require a Rust compiler.

## Workspace code layout

| Files in `workspace/` | Responsibility |
| --- | --- |
| `core*.v`, `registry.v` | Construction, title templates, actions, registries, providers, initial local opening, dock sizes |
| `items*.v`, `paths.v` | Navigation histories, save/close sequences, typed item/project contracts, path opening and asynchronous completions |
| `panes.v`, `panels.v`, `move_helpers.v` | Pane splitting and movement, panel activation, zoom, focus, item transfer and cloning |
| `persistence*.v`, `restore.v` | Serialized pane/dock/workspace records, saved bounds, restoration, actions, quit preparation and write completion |
| `open*.v`, `store.v` | Window matching and reuse, local/remote projects, room/channel joining, retained open continuations, collaboration routing |
| `follow*.v` | Participant locations, follower view construction, deduplication, ordered updates, agent following and screens |
| `window_state.v`, `ui_actions.v`, `ui_focus.v`, `render.v` | Title/edited ownership, modals, trust decisions, region navigation, resizing and typed element trees |
| `window_decorations.v`, `window_helpers.v`, `support.v` | Platform decoration decisions, resize hit testing, open-item continuation, legacy migrations and host context |
| `*_comments.v`, `items_source_comments.v` | Complete source-indexed production-comment preservation |

## LSP store code layout

| Files in `lspstore/` | Responsibility |
| --- | --- |
| `store*.v`, `capabilit*.v`, `selectors.v` | Unified local/remote access, language selection, dynamic registrations, document selectors, bounded Unicode glob matching |
| `server*.v`, `local_types.v`, `adapters.v` | Server identity, binary lookup/download, trust and environment gates, startup, protocol callback dispatch, SSH and language-adapter contracts |
| `local_buffers.v`, `local_edits.v`, `local_code_actions.v` | Buffer registrations, snapshot coordinates, diagnostics adjustment, text diffs, ordered workspace edits, code-action execution |
| `format*.v`, `request_formatting.v` | Save/manual formatting, selection ranges, formatter sequencing, LSP overlap handling, external commands, undo transactions and cancellation |
| `diagnostic*.v`, `progress.v`, `lifecycle*.v` | Diagnostic conversion and summaries, pull/retrigger/backoff logic, progress throttling, stop/restart, filesystem and rename events |
| `request*.v`, `completion_requests.v`, `hints_requests.v`, `navigation*.v` | Pending request fanout, cancellation, completion resolution, chunk caches, navigation, symbols and asynchronous buffer opening |
| `rpc*.v` | Wire conversions, routed request handlers, response serialization and completion delivery |
| `cache_helpers.v`, `path_helpers.v`, `watcher_helpers.v`, `presentation_helpers.v` | Server/version invalidation, path normalization, watches, hover deduplication, prompt responses, labels and UTF-8 offset repair |
| `support.v`, `*_comments.v` | Typed external snapshots and host requests; complete source-indexed comment preservation |

## Git panel code layout

| Files in `gitpanel/` | Responsibility |
| --- | --- |
| `types.v`, `core.v`, `open.v` | Panel state, construction, subscriptions, settings changes, asynchronous loading, diff/file opening and clipboard actions |
| `model.v`, `model_types.v`, `tree.v` | Section-aware row identity, stage/discard intent, tree construction and compacted directory chains |
| `selection.v`, `navigation.v`, `entries.v`, `state.v` | Marks, shift ranges, keyboard navigation, projections and counts, draft restoration, co-authors and serialization |
| `staging.v`, `discard.v`, `commit.v`, `ops_types.v` | Staging, checkout/trash sequencing, stashes, commits/amend/uncommit and typed pending operations |
| `patch.v`, `remote.v`, `generation.v`, `notifications.v` | Diff compression, prompt construction, fetch/pull/push and initialization, AI streaming, errors and output |
| `menus.v`, `ui.v`, `render.v`, `ui_types.v`, `history.v` | Declarative UI trees, menus, callbacks, history loading and navigation, tooltips and footer previews |
| `support.v`, `branch_support.v` | Explicit external-module snapshots, effect requests and sibling branch-mode placeholders |
| `source_comments.v`, `*_test.v` | Complete source-comment ledger and focused behavior regressions |

## Editor element code layout

| Files in `editorelement/` | Responsibility |
| --- | --- |
| `core.v`, `actions.v`, `action_registrations.v` | Construction, wrapping, measured layout, bounded prepaint guards, action availability, dispatch and key callbacks |
| `prepaint.v`, `prepaint_support.v`, `element_paint.v`, `paint.v` | Frame orchestration and retries, coherent geometry, paint order, gutters, highlights, native paint continuations |
| `text_*.v` | UTF-8 line construction, styling, invisible characters, replacement elements, text painting, diagnostic placement and native text contracts |
| `layout_*.v` | Selection groups, blocks, line numbers, blame, cursors, inline controls, navigation, popovers and deferred UI elements |
| `geometry_*.v` | Position maps, scrolling, minimap, markers, cursor and highlight paths, retained mouse callbacks |
| `types.v`, `frame_types.v`, `debug_ranges.v` | Shared values, explicit external snapshots/effects, debug buffer-range clipping and native projection contracts |
| `source_comments.v`, `*_test.v` | Complete indexed source-comment ledger and focused translation regressions |

## Ownership and integration boundaries

Owned Rust strings/collections become owning V values. Read-only methods borrow through reference receivers; updates use exclusive mutable borrows or explicitly transfer and return a unique owner. Retained independent snapshots are explicitly cloned. Enum payloads become tagged structs, and `Patch[T]` retains ACP's omitted/null/value distinction. GPUI entities and oneshot channels use shared heap handles with identity and cancellation state. No `unsafe` blocks suppress ownership errors.

The support files expose the remaining integration work:

- GPUI event loops, subscriptions, timers, activity guards and transport operations are pending task records. A host must dispatch them and invoke completion methods.
- Async closures with thread logic become dispatch/completion pairs. Generation guards and stale-location checks remain in translated code; streaming ticks and cancellation are explicit.
- Markdown source and identity are retained. Graphical rendering, Markdown AST parsing, image dimension codecs and mention resolution are external.
- Project reads work for explicitly supplied in-memory buffers. Disk persistence, anchored collaborative edits, formatting and rejecting action-log edits return missing-adapter errors.
- Terminal launch descriptors retain environment, shell, sandbox and process inputs. Placeholders launch no processes; external completions supply terminal backends.
- Wire parsing and conversions belonging to other Rust modules remain adapter responsibilities.
- Conversation rendering produces a typed `UiElement` tree retaining conditional children, styles and callback data. A GPUI-compatible host must render it and route actions through `dispatch_ui_action`.
- `ViewContext.effects` records calls into external modules; the host supplies connection, authentication, terminal-login, form-validation, draft-persistence, sandbox, model-selection, settings and notification completions. Thread continuations retain task identities and captured values across those waits. Settings-based retry waits until the in-memory settings change is complete; model fallback retry waits for selection to succeed.
- `ThreadView` now executes its source-local construction, recovery, queues, submissions, permissions, rendering decisions and callbacks in V. `dispatch_thread_event` delivers ACP events to the translated conversation subscriptions. Editor widgets, native model services, project paths and GPUI retain typed host contracts; queue and editor snapshots preserve the state required by the translated source.
- Workspace entity identities become `u64` handles with owned snapshots. A `WorkspaceContext` retains workspaces and windows while asynchronous operations wait; completed requests resume the existing workspace and preserve each original result position.
- Workspace filesystem, database, project, call transport, item-specific behavior and GPUI APIs use typed external snapshots and `HostEffect` requests. The translated registries, window-matching routines, save/close logic, navigation and collaboration functions call one another directly. Missing external completions stay pending or return explicit errors.
- Workspace rendering produces an `Element` tree with styles, landmarks and callback identifiers. `handle_render_event`, focus-navigation functions, decoration callbacks and modal/trust completion functions retain the corresponding source decisions. A graphical host must render the tree and deliver those events.
- LSP buffers, worktrees, language servers, capabilities and protocol results use owned snapshots. Numeric generations identify snapshots; causal version vectors retain Rust `clock::Global` observation checks. UTF-16 positions and edit histories preserve coordinate rebasing at the external Buffer boundary.
- `LspContext.requests` records external work and its explicit completion. Async continuations return `!Pending[T]`, keeping failure, pending work and completed values distinct. Filesystem/process execution, protocol transport, language loading/styling, Prettier and collaboration serialization require host adapters. Source-local routing, selection, conversion, retry, invalidation, and formatting logic execute in V.
- Formatting retains the source's per-buffer exclusion, formatter order, selection bounds, response-overlap rules, and transaction guard. A buffer edit outside the formatting transaction aborts further application. External formatter output is checked before it can replace text, including the source rule that empty stdout must not erase a nonempty buffer.
- Git-panel Rust-owned values become owning V records and collections. Read methods borrow through `&GitPanel`, mutations borrow through `mut`, and retained snapshots explicitly clone. Recursive tree ownership is represented by an arena of owned nodes and integer child indices.
- Git-panel operations use typed `OperationContinuation` records and `complete_*` methods. Dispatching an effect does not complete it. Checkout waits for both HEAD/index jobs before reporting errors; commit stages tracked files before committing; remote operations retain their single-operation lock; streaming and prompts retain cancellation and request identity.
- `gitpanel/support.v` declares the missing repository, filesystem, editor, GPUI, collaboration, settings and language-model APIs. `branch_support.v` isolates methods from the separate `git_panel/branch_mode.rs` file. The host supplies snapshots and responses, renders `UiElement`, and routes events through `dispatch_ui_action`. See the adapter guide for concrete completion contracts.
- Editor-element arrays, strings and captured frame snapshots are owning V values in `implements IClone` records. Read helpers borrow; native elements that Rust takes during prepaint/paint are explicitly consumed. Retained actions, mouse listeners and paint completions keep independent snapshots and request identities.
- `ElementContext` receives native editor/display-map, font, layout, theme and geometry snapshots. Missing shaping, measurement and predicate results emit typed requests and keep the frame pending. Reflow uses fresh snapshots and a five-level recursion guard. Only a complete candidate frame may publish paint commands and listeners; native deferred draws retain their original priorities. See the [editor adapter guide](translations/mappings/editor/editor_element_adapters.md) for frame, callback and completion contracts.

- Settings-page field readers borrow `SettingsContent`; writes use `mut` and own their replacement values. `None` removes an optional field, while an explicit enum `None` remains present. Nested updates clone a map child before replacing its previous owned entry. Per-language keys remain whole strings, including names containing dots. Source-local callbacks run in V; native settings serialization/schema validation, GPUI rendering, provider setup pages, and platform window/audio actions use the documented host contracts.

- Native-agent entities use a weak-handle registry and owned session snapshots. Receipt and execution completion have separate identities; cancellation fences queued receipts and drains model events before Idle. Skill loading, database persistence, native Thread operations and terminal creation use typed requests/completions. Terminal and subagent handles release retained resources through ownership destructors and an event-loop drain. See the [native-agent adapter guide](translations/mappings/agent/native_agent_adapters.md).

- ACP v1 connections own canonical session, thread, configuration, and mode registries. Ordered RPC response gates preserve foreground handling and replay order; cancellation and abandoned sessions retain cleanup continuations. Native SDK transport, processes, settings, terminal authentication, files, and client handlers use typed requests and explicit completion boundaries. See the [ACP v1 adapter guide](translations/mappings/agent/acpv1_adapters.md).

- Dev-container startup retains local orchestration and error handling in V. Typed `Host` calls block for real native results; an unconnected host returns an error. Optional configuration distinguishes absent values from empty or false values. External integration contracts and synchronous scheduling are documented in the [dev-container adapter guide](translations/mappings/project/devcontainer_adapters.md).

- Zed application setup uses owned snapshots and task continuations. Native requests remain pending until an explicit result is supplied; requests and effects share an operation sequence. Source-local observers, UI callbacks, keymap priorities, panel/theme joins, quit exclusion, log truncation and file-opening branches execute in V. Strong project/worktree captures have explicit leases, while weak workspace/window handles are checked at the corresponding source callback. Native GUI, filesystem, parsing, image, process and platform services require the contracts in the [Zed application adapter guide](translations/mappings/application/zed_app_adapters.md).

- Agent threads own message, completion, tool, permission and persistence state. Provider streams, timers and tools advance through typed completions; cancellation keeps the old prompt identity until its cleanup finishes. Permission decisions retain the source's response-before-settings priority, shared sandbox grants and weak-thread lifetimes. See the [agent-thread adapter guide](translations/mappings/agent/agent_thread_adapters.md).

- Markdown owns parser continuations, rendered/source mappings and selection state. Native layout callbacks supply actual shaped coordinates and prepaint measurements; retained frames and actions keep explicit leases. External parser, language, HTML and Mermaid results enter through the [Markdown adapter contracts](translations/mappings/shared/markdown_adapters.md).

- Project search owns shared buffers, views, pending search generations and result batches. Exact Rust Unicode data drives smart case, and stale search completions cannot update replacement views. Query compilation, native buffer anchors, editor transactions and GUI actions use the [project-search adapter contracts](translations/mappings/search/project_search_adapters.md).

- Worktrees own their entry snapshots, ordered traversal state and scanner updates. Native filesystem and watcher resources carry explicit leases, and asynchronous local/remote continuations retain or weakly reference their source objects. See the [worktree adapter guide](translations/mappings/project/worktree_adapters.md).

- Settings UI fields reuse the existing settings catalogue's executable reads and writes. Search, render callbacks, navigation and project-settings queues retain owned values with explicit weak view identities and strong native resource leases. See the [settings UI adapter guide](translations/mappings/settings/settings_ui_adapters.md).

- Workspace persistence owns query bindings, decoded row data and recursive pane groups. Native transactions, filesystem access and window state remain typed adapter boundaries; local ordering and persistence decisions execute in V. See the [workspace persistence adapter guide](translations/mappings/workspace/workspace_persistence_adapters.md).

A successful ownership compile does not prove equivalence to Zed's full GUI or asynchronous runtime. Pending tasks are never represented as completed remote operations.

See [validation results](translations/validation/validation.md) for current editor build/regression results, source-coverage checks and the separately identified prior port records. Upstream test suites are excluded. The fourth LSP port, its earlier merge, and the sixth ThreadView port were completed without adding or running tests; the seventh-port work adds focused V regressions. Existing Git panel tests and their prior results are retained.

## Attribution

Except for the Apache-2.0 modules described below, these translations derive from Zed, copyright its contributors, under **GPL-3.0-or-later**, as specified by `crates/acp_thread/Cargo.toml`, `crates/agent_ui/Cargo.toml`, `crates/workspace/Cargo.toml`, `crates/worktree/Cargo.toml`, `crates/project/Cargo.toml`, `crates/git_ui/Cargo.toml`, `crates/editor/Cargo.toml`, `crates/settings_ui/Cargo.toml`, `crates/settings/Cargo.toml`, `crates/outline_panel/Cargo.toml`, `crates/agent/Cargo.toml`, `crates/agent_servers/Cargo.toml`, `crates/zed/Cargo.toml`, `crates/markdown/Cargo.toml`, `crates/markdown_preview/Cargo.toml`, `crates/keymap_editor/Cargo.toml`, `crates/migrator/Cargo.toml`, `crates/collab_ui/Cargo.toml`, `crates/search/Cargo.toml`, `crates/vim/Cargo.toml`, `crates/open_ai/Cargo.toml`, `crates/fs/Cargo.toml`, `crates/edit_prediction/Cargo.toml`, `crates/terminal_view/Cargo.toml`, `crates/terminal/Cargo.toml`, `crates/context_server/Cargo.toml`, `crates/recent_projects/Cargo.toml`, `crates/collab/Cargo.toml`, `crates/languages/Cargo.toml`, `crates/text/Cargo.toml`, `crates/action_log/Cargo.toml`, `crates/sandbox/Cargo.toml`, and `crates/remote/Cargo.toml`. This modified V derivative is not an upstream Zed release. See [LICENSE](LICENSE).

The dev-container source has no crate-specific license override and follows the upstream README’s GPL-3.0-or-later default. The adapted shlex helper retains its MIT notice, and generated Unicode tables retain Rust/Unicode attribution in their source and provenance record.

The `gpuiwindow/`, `macoswindow/`, `gpuilist/`, `utilpaths/`, `waylandclient/`, `randomizedelementtree/`, `x11client/`, `gpuiapp/`, `gpuiplatform/`, `gpuijournal/`, `gpuidiv/`, `wgpurenderer/`, `gpuigestures/`, `linewrapper/`, `textline/`, `hangdetector/` and `gpuiprofiler/` translations are derived from Zed GPUI and utilities, copyright its contributors, under **Apache-2.0**, as specified by `crates/gpui/Cargo.toml`, `crates/gpui_macos/Cargo.toml`, `crates/util/Cargo.toml`, `crates/gpui_linux/Cargo.toml` and `crates/gpui_wgpu/Cargo.toml`. Their files carry Apache SPDX headers and retain the pinned crate license in [LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt). All source comments within their production scope are preserved in the indexed ledgers. These are modified V translations, not upstream Zed releases.

The configuration-menu grapheme implementation retains the selected **MIT** permission for `unicode-segmentation` 1.13.3, including its Unicode 17 algorithm, property tables and official test data. Its exact [MIT notice](modules/agent/agentconfigoptions/unicode_data/LICENSE-MIT), [copyright notice](modules/agent/agentconfigoptions/unicode_data/COPYRIGHT), and [source provenance](modules/agent/agentconfigoptions/unicode_data/provenance.json) are retained.

The `modules/search/nucleomatcher/` module is a modified V translation of **nucleo-matcher 0.3.1** (Pascal Kuthe), the fuzzy matcher Zed 1.31.0's `fuzzy_nucleo` crate ranks the command palette, file finder, tab switcher and outline with. It stays under the **Mozilla Public License 2.0**, file by file, as each of its files states; the license text is in [LICENSES/MPL-2.0.txt](LICENSES/MPL-2.0.txt). MPL-2.0 permits combining it with the GPL-3.0-or-later code that uses it.

The `gpuiplatform` hash helpers preserve the contracts of **rustc-hash 2.1.3** (The Rust Project Developers, Apache-2.0 OR MIT) and **SeaHash 4.1.0** (ticki and Tom Almeida, MIT). Dependency source hashes and independent compatibility vectors are recorded in [the hash contract record](translations/reports/gpui_platform_hash_vectors.json); the additional permission notice is retained in [LICENSES/MIT.txt](LICENSES/MIT.txt).

## Ten additional translations after rank 300

The [after-300 batch](translations/reports/top400_after300.md) translates ten previously untranslated sources at ranks 302, 306, 307, 312, 323, 331, 334, 358, 383, and 400. Its source inventory maps 192 production functions and preserves all 578 indexed production comment tokens. The first 300 entries are outside this batch's translation scope.

All ten modules compile with unmodified upstream V in `-ownership` mode. The [recorded validation](translations/validation/top400_after300_validation.json) covers 97 behavior groups, 16 expected ownership rejections, and a [combined executable](examples/top400_after300/main.v), with GCC AddressSanitizer and UndefinedBehaviorSanitizer. Native text, GUI, scheduling, platform formatting, and external diff engines use the typed adapter contracts described in the guide. The GPUI bounds-tree translation retains its Apache-2.0 license; the guide records the other source and Unicode attributions.

## Twenty-source ownership batch after rank 400 (batch 13)

This parallel batch translates **20 previously untranslated sources** from
`top800.txt`, at ranks **421–624**, with ranks 1–400 excluded. Selection was
checked against prior translations, completion claims and reservations at an
immutable baseline. Complete production mappings cover **481 Rust functions**,
**1,029 original production comment tokens**, and the full **1,363-entry Vim
digraph table**, including its source order.

| Rank | V module |
| ---: | --- |
| 421 | `tabularparser` |
| 426 | `themecolors` |
| 430 | `keymapcontext` |
| 432 | `vimdigraph` |
| 485 | `relpath` |
| 489 | `extensionmanifest` |
| 493 | `gpuispring` |
| 501 | `remotetransport` |
| 514 | `languagemodelrequest` |
| 518 | `devcontainerapi` |
| 533 | `gpuisvg` |
| 549 | `uibutton` |
| 555 | `settingsinput` |
| 556 | `themeselector` |
| 560 | `contexttoolregistry` |
| 567 | `lspcodelens` |
| 570 | `lspdocumentlinks` |
| 575 | `uilistitem` |
| 596 | `wasmhostv010` |
| 624 | `sandboxsettingspage` |

Validation uses production-built, unmodified **V 0.5.3 de05a774**
(`de05a774137c75386d2bac3ea7ada2a53b23bea6`) through its documented
`v_ownership` entry point, with `-ownership -gc none -no-skip-unused`.
The [aggregate validation report](translations/validation/top800_after400_batch13_validation.json)
passes all **20 production modules**, **160 behavior groups** with normal and
ASAN/UBSAN execution, **28 expected ownership rejections**, and **20 imported
positive controls** with normal and sanitizer execution. The combined example
also passes normal and sanitizer builds and execution. Collection verifies every
module gate's current source/dependency/compiler fingerprints before its fresh
combined run.

The [committed-tree coverage audit](translations/reports/top800_after400_batch13_coverage.json)
accepts all twenty additions and records **665/800** ranked sources completed
(**83.125%**). No existing V source file was modified.

Owned moves, named borrows, explicit snapshots, real Arc/Weak handles and Drop
cleanup retain ownership and resource lifetimes. Missing native and sibling
services use typed placeholders and adapter contracts for GPUI, process I/O,
LSP/MCP, Wasmtime, HTTP and archive operations. Native GUI integration remains
separate. The guide records the current compiler's borrowed-view loan and owned-field
extraction limitations;
leak detection is disabled, with resource checks using exact owner counts,
native-release counters and Weak expiry.

See the [batch guide and source mappings](translations/reports/top800_after400_batch13.md),
[selection manifest](translations/reports/top800_after400_batch13_selection.json),
[selection proof](translations/validation/top800_after400_batch13_selection_proof.json),
[toolchain record](translations/compiler_limitations/top800_after400_batch13_toolchain.md), and
[combined example](examples/top800_after400_batch13/main.v).

## Twenty incomplete top1000 sources completed with V ownership

The announced ranks **620, 674, 779, 815, 818, 822, 823, 824, 826, 830, 832,
835, 836, 837, 839, 841, 876, 884, 886, and 959** now have primary V modules,
complete production function/comment maps, behavior tests, and typed native
adapter boundaries. Thirteen had reservations without primary modules; seven
had incomplete supporting fragments. The
[selection proof](translations/validation/top1000_gaps20_selection_proof.json) records that distinction.

The batch maps **344 production function/trait declarations**, **482 original
comment tokens**, and all **19 query macro arms**. Its checked ownership builds
use unmodified **V 0.5.3 c5e0272**, built with `-prod -d ownership`, and compile
with `-ownership -gc none -no-skip-unused -W`. Real Arc/Weak handles, consuming
values, borrowed parameters, explicit cloning, and resource release contracts
translate Rust ownership. UI behavior uses UI2 contracts and owned render data.

The [validation report](translations/validation/top1000_gaps20_validation.json) records **20**
production modules, **89** behavior groups, **21** accepted ownership programs,
**28** expected ownership rejections, and a combined 20-module compile/run.
The collector rechecks every reused report against exact current source,
dependency, compiler, mapping, and script fingerprints. Native UI2, Windows,
Scap, AWS, project, ACP and database services remain explicit external adapters.

See the [batch guide](translations/reports/top1000_gaps20.md),
[selection manifest](translations/reports/top1000_gaps20_selection.json),
[toolchain record](translations/compiler_limitations/top1000_gaps20_toolchain.json), and
[combined example](examples/top1000_gaps20/main.v) for scope, reproduction,
ownership adaptations, and remaining integration boundaries.
