# Ranks 32, 34 and 36: translation and validation

This batch adds the three requested production translations to the existing
repository. All sources are pinned to Zed commit
[`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/commit/1ee5d079e0c70319134f3579db345be210b808bb).
The resulting repository covers 32 ranked source files in 31 V modules.

The three requested modules compile and run together with their existing
dependencies. Their 71 focused V regressions pass both natively and under
AddressSanitizer. The separate full 31-module native build was terminated by the
workspace memory limit; its failure is recorded below. A separate compiler
probe also records an accepted invalid borrow, so these results do not claim
that every ownership-checker case is sound.

## Source coverage

| Rank | Rust source | V module | Production functions | Exact comments |
| --- | --- | --- | ---: | ---: |
| 32 | `crates/language_models/src/provider/bedrock.rs` | `bedrock` | 101 | 190 |
| 34 | `crates/zeta_prompt/src/zeta_prompt.rs` | `zetaprompt` | 104 | 284 |
| 36 | `crates/editor/src/display_map/block_map.rs` | `blockmap` | 97 | 83 |
| Total | | | 302 | 557 |

The production function maps resolve to V declarations. The comment ledgers
preserve the exact Rust comments with source locations, and adapted explanations
accompany the executable logic. Fresh inventories regenerated from the pinned
Rust files match the recorded inventories and SHA-256 digests. The shared
coverage checker also passes for every earlier translated source.

The original inline Rust test modules are excluded under the repository's
ranking scope. Zeta production sections after embedded test modules are included.
The block-map `BlockSnapshot::text` helper at line 2209 is excluded because its
`#[cfg(test)]` guard remains effective across the intervening tracing attribute.
The inventory parser now recognizes that attribute sequence.

## Recorded results

All passing gates in this table use the canonical compiler recorded below.
The 71 native tests and 71 sanitizer tests are the same test functions run in
two configurations.

| Gate | Result |
| --- | --- |
| Bedrock native / AddressSanitizer regressions | 18 / 18 passed |
| Zeta prompt native / AddressSanitizer regressions | 31 / 31 passed |
| Block map native / AddressSanitizer regressions | 22 / 22 passed |
| Total native / AddressSanitizer regressions | 71 / 71 passed |
| New public API checks | 17 passed: 15 required rejections and 2 valid cases accepted |
| Existing public ownership checks | 7 required rejections passed |
| Compiler field/loan regressions | 35 passed, including valid and invalid cases |
| New standalone shared libraries | `libbedrock.so`, `libzetaprompt.so`, and `libblockmap.so` built |
| Three-module integration example | Build and run both exited 0 |
| Full 31-module native application build | Failed: exit 137, peak RSS 5,039,364 KiB, elapsed 95.02 seconds |
| Separate optional-pointer loop probe | Failed safety expectation: compiler accepted the invalid return; program not executed |

The 17 new public checks comprise Bedrock's four required rejections and one
valid clone/borrow case, Zeta's six required rejections, and Blockmap's five
required rejections and one valid scoped writer/cursor case. Their individual
reports retain diagnostics. The existing seven checks cover earlier Arc,
multibuffer, project-panel and sidebar ownership boundaries.

The three-module example is
[`examples/ranks_32_34_36/main.v`](../examples/ranks_32_34_36/main.v), built and
run by [`scripts/build_ranks_32_34_36.sh`](../scripts/build_ranks_32_34_36.sh).
It imports all three requested modules together, including the existing
multibuffer dependencies. Its observed output is:

```text
Bedrock: 1 Converse message; credential and transport adapters explicit
Zeta prompt: 19 formats; 138 bytes; 46 estimated tokens
Block map: 1 display row, ownership-checked transforms
```

The executable `build/ranks_32_34_36` has SHA-256
`8c93d2c69870017a49dfda30867adb5500c4a4e6cd83ded2edc5d75b52ec4169`.
This passing integration gate is separate from the full repository application.
The latter attempt is recorded in `build/combined_native_build.json`; it did not
produce a validated current 31-module native executable.

The machine-readable batch record is
[ranks_32_34_36_validation.json](ranks_32_34_36_validation.json). Detailed module
results are in [bedrock_validation.json](bedrock_validation.json),
[zeta_prompt_validation.json](zeta_prompt_validation.json), and
[block_map_validation.json](block_map_validation.json).

## Ownership implementation

Owned Rust strings, arrays, maps and enum payloads become V owning values.
Read operations borrow; mutations use `mut`; independently retained snapshots
clone their owned data. Named lifetimes tie views, cursors, command parsers and
writer guards to their sources. `sync.arc.Arc` and `Weak` retain actual shared
allocations; routing IDs do not replace ownership.

Bedrock shares synchronized state and host resources through Arc owners. Its
pending tasks own cancellation leases, and asynchronous native completions use
weak tickets. Only the module-private state helper performs the scoped interior
mutation needed to access a locked Arc payload; no borrowed state is returned
through its public interface. Zeta and blockmap contain no unsafe blocks.

Mutable owning options are taken only for state transitions. Read helpers avoid
accidentally consuming their payloads. Block-map iteration borrows retained
custom blocks, and renderer replacement transfers an explicitly owning map.
Final-owner tests verify cancellation and exactly-once native resource release.

## Compiler

The compiler is V 0.5.2 at
[`947109a59b33200ab5e6e1c9f9a9eebba63628be`](https://github.com/vlang/v/commit/947109a59b33200ab5e6e1c9f9a9eebba63628be).
The canonical binary is `v_ownership_serial`, with SHA-256
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
The compiler matrix and full-build record retain the observed executable name
`v_ownership_complete`; that executable was verified to have the identical
SHA-256. These records therefore identify the same compiler bytes.
The bootstrap, dependency pins and patch commands are in
[toolchain.json](toolchain.json) and the repository README.

The build-stability patch preserves map metadata during rehashing and completes
the same generic-instance checks before transformation under `-no-parallel`.
The supplemental ownership patch retains field provenance and active loans
through returned borrowed aggregates. Its regression gate checks invalid escapes
and owner moves together with valid caller-backed views, shared owners and
owned/scalar copies. No ownership, generic-instance or library checks are disabled.
The 35-case canonical record is
[toolchain_borrowed_fields_validation.json](toolchain_borrowed_fields_validation.json),
restored from `build/toolchain_prealloc_validation.json` after the compiler-host
experiments. Results from experimental compiler binaries do not replace it.

A separate probe records an existing checker limitation: an optional pointer
copied through a `for` element can escape its local string owner. The invalid
program is only checked, never executed, and its acceptance is recorded as a
failure rather than counted as a passing regression. See
[toolchain_known_gaps_validation.json](toolchain_known_gaps_validation.json) and
`scripts/probe_toolchain_known_gaps.py`; the compiler exits 0 on the invalid
fixture, and the probe script exits 1 to report the failed safety expectation.
The canonical report is restored from `build/toolchain_prealloc_known_gap.json`.
The module gates and compiler regression matrix are bounded checks, not a claim
that V's ownership checker is sound for every program.

## Reproduction

After following the pinned compiler bootstrap, set `V_COMPILER` to the resulting
ownership-enabled binary:

```sh
export V_COMPILER=/absolute/path/to/v_ownership_serial
python3 scripts/check_translation.py
python3 scripts/check_zetaprompt.py --source /path/to/pinned/zeta_prompt.rs
python3 scripts/check_ownership.py
python3 scripts/check_toolchain_borrowed_fields.py
python3 scripts/check_bedrock_ownership.py
python3 scripts/check_zetaprompt_ownership.py
python3 scripts/check_blockmap_ownership.py
./scripts/test_bedrock.sh
./scripts/test_zetaprompt.sh
./scripts/test_blockmap.sh
./scripts/test_bedrock_asan.sh
./scripts/test_zetaprompt_asan.sh
./scripts/test_blockmap_asan.sh
./scripts/build_ranks_32_34_36.sh
```

The full `scripts/build.sh` target includes the separate 31-module native build
that exceeded the recorded workspace memory limit. Its failure is not a passing
gate. The three-module script above is the passing build-and-run command for
this requested batch.

The known-gap probe is intentionally separate from the passing command sequence:

```sh
python3 scripts/probe_toolchain_known_gaps.py
```

Its expected current script status is 1 because the compiler accepts the invalid
optional-pointer return. The script never executes that program.

The native and sanitizer runners compile production code directly with
`-ownership -enable-globals -nocache -no-parallel`. Sanitizer builds also use
`-gc none`, GCC and AddressSanitizer. The runners reject memory-error diagnostics
even when a process exits zero. The sanitizer setting is
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`; successful leak detection is not
claimed. Explicit native ownership counters separately verify the resource-release
paths exercised by the tests.

## Integration boundaries

The modules compile with typed placeholders for dependencies in other Rust
modules. Bedrock needs native AWS/signing, credentials, filesystem, catalog,
OpenAI mapper, rate-limiter, transport and GUI services. Zeta needs its external
multi-region, hashed-region and diff helpers for the formats that use them.
Blockmap needs native wrap/fold/tab/inlay projections, companion diff data and
render callbacks. Missing required adapters report an error or fail explicitly;
pending external operations are not presented as completed results.

Blockmap uses ordered arrays and an ID map in place of the external SumTree and
TreeMap. It preserves ordering, summaries and coordinate behavior, but linear
seeks have higher asymptotic costs than Zed's balanced trees. The combined example
uses an explicitly selected unwrapped buffer adapter.

These checks exercise translated local behavior and ownership boundaries. They
do not establish complete native GPUI/AWS integration or equivalence to the full
upstream Rust test suite. Detailed native contracts are in
[bedrock_adapters.md](bedrock_adapters.md),
[zeta_prompt_adapters.md](zeta_prompt_adapters.md), and
[block_map_adapters.md](block_map_adapters.md).
