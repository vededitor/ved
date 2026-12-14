# Ten-file ownership translation batch

All ten selected production modules compile with ownership enabled. The batch
accounts for **291 Rust production functions and 325 production comments**,
and **67 V behavior test groups pass**. All **13 intentional ownership
violations are rejected**, while all **13 corrected controls compile**.

The exact-source manifest is [source_manifest.json](source_manifest.json),
the audited result is [source_audit.json](source_audit.json), and the complete
build/test record is [validation.json](validation.json). The
[ownership report](ownership_validation.json) includes production fingerprints,
fixture hashes, expected lines and actual diagnostics.

## Source and compiler

- Zed source: `1ee5d079e0c70319134f3579db345be210b808bb`.
- Selection baseline in this repository: `2a572724539e9129eb959e489e47b6968f717732`.
- Compiler: **V 0.5.2 94e0969**, upstream revision
  `94e0969dbedad6922644123ceaf18ee55919e719`.
- The compiler was built with `scripts/update_v.sh`; its tracked source tree
  is unmodified. Ownership documentation blob:
  `42cf38146d33891b9186f8207150b1a1f8a9ec37`.
- Native flags: `-ownership -W -gc none -no-parallel -cc gcc`.
  Production builds also use `-no-skip-unused -shared`, so unused public
  declarations are checked rather than omitted by the compiler.

## Results

| Rank | Module | Production functions | Source comments | Passing behavior groups |
| ---: | --- | ---: | ---: | ---: |
| 161 | `golang` | 23 | 15 | 3 |
| 173 | `linewrapper` | 18 | 64 | 8 |
| 174 | `editreversal` | 26 | 13 | 7 |
| 178 | `typescriptlang` | 23 | 3 | 5 |
| 179 | `textline` | 19 | 67 | 7 |
| 181 | `shellcommandparser` | 51 | 31 | 6 |
| 185 | `defaultcolors` | 39 | 10 | 5 |
| 192 | `acpmention` | 28 | 47 | 6 |
| 193 | `vscodeimport` | 46 | 25 | 6 |
| 200 | `formatprompt` | 18 | 50 | 14 |
| **Total** | **10 modules** | **291** | **325** | **67** |

The central ownership gate exercises a real moved owner from every module and
three borrowed views that must not escape local owners: a line-wrapper text
fragment, a shaped-line cursor and an ACP mention path. Each negative case must
fail at the marked line for the intended ownership reason. Its corrected
positive control prevents unrelated syntax or type failures from counting as
successful ownership enforcement. Default colors also has an independently
checked local palette-borrow escape case.

AddressSanitizer passed all **25 groups** across `defaultcolors` (5),
`acpmention` (6), and `formatprompt` (14), with empty runtime output. Leak
detection was disabled; these results do not establish leak freedom. All other
listed behavior suites also completed without cleanup diagnostics. The shared
build script fails on V's duplicate-free diagnostics even if a binary exits 0.

Default-color data received an independent comparison against the pinned Rust
tables: **1,584 palette literals, 288 theme assignments and 1,875 HSLA values**.
The maximum absolute channel error was `5.066e-6`, within the `2e-5` tolerance
for the Rust/V `f32` calculations versus Python's double-precision reference.
See [default_colors_validation.json](../default_colors_validation.json).

## Ownership and dependency scope

Owning strings, arrays, task payloads and returned values move through the V
APIs. Borrowed views use explicit lifetime parameters where they escape a
call. Shared layouts, task hosts, paths, caches and application state use real
`sync.arc.Arc` owners where specified by the module guides. Custom `Drop`
implementations release their fields; no empty destructor is used to label an
otherwise unmanaged value as an owner.

The current compiler needed a few source-level adaptations: flattening nested
returns that emitted duplicate cleanup, hoisting owning branch locals, typing
optional callback arguments explicitly, and materializing scalar values before
wrapping them in options. These changes retain enabled ownership checks and do
not modify or downgrade the compiler. The ACP path-escape check prompted a real
destructor for the mention's seven owned strings.

All source-local production algorithms are implemented. Typed adapters remain
for external font measurement and painting, Unicode/ICU services, shell AST
parsing, Histogram/diff libraries, language-server/process execution, native
settings schemas, project services and prompt backends. Tests use deterministic
fixtures for these boundaries. The line wrapper materializes the Rust lazy
iterator eagerly and represents its standalone `SharedString` adapter as owned
UTF-8; its guide records those choices.

This validation covers the ten modules and their adapter contracts. It does not
claim a complete native editor build or revalidation of older modules. Inline
Rust test modules are excluded from the production-source audit; the V behavior
suites listed above exercise the translated behavior.

## Reproduce

From the repository root, with a Zed checkout containing the pinned revision:

```sh
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"

bash scripts/build_top200_batch_161_200.sh
python3 scripts/audit_top200_batch_161_200.py /path/to/pinned/zed
python3 scripts/check_top200_batch_ownership.py --positive-controls
bash scripts/test_default_colors.sh /path/to/pinned/zed
```

The build script accepts module names for focused runs. The ownership script
accepts `--modules MODULE...` and retains earlier results only when the compiler,
flags, fixtures and production fingerprints still match. Its report sets
`complete_batch` only when all 13 current cases have passed.

The source-coverage ledger [coverage.json](coverage.json) reconciles concurrent
publications. A second rank-200 translation was published in `promptformat`
while this batch was in progress; the unique-source total counts rank 200 once.
