# Rank 15: ACP v1 validation

Validated on **2026-11-29**. The complete machine-readable record, executable hashes and hashes of all 34 V files are in [acpv1_validation.json](acpv1_validation.json).

## Result

- All **93 production functions** are mapped to V declarations.
- All **55 source comments** are preserved, including comments in the production handler section after the inline test modules.
- All **21 `AcpConnection` constructor fields** have recorded V state or explicit adapter identities.
- The standalone module passed `v -ownership` checking and compiled as a native shared library with **zero errors, warnings or notices**.
- All **106 V regression tests** compiled with ownership checking and passed as native executables.
- The combined **15-module** example compiled and ran successfully. It produced **zero errors and warnings**, with **13 existing notices** in earlier translated modules.
- The repository-wide source-map and comment checks passed for all **16 translated Rust sources**.

The source's inline `test_support` and `tests` modules and its test-only `new_for_test` constructor are excluded under `top50.txt`'s translation scope. The V tests below independently verify the translated production logic and ownership adaptations.

## Compiler

The compiler is V **0.5.2**, pinned to `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, using the existing checked-in preallocation map-rehash patch. No compiler source was modified for this translation.

Compiler SHA-256:

```text
fdd32a2e9ce09e36acc3b0a51393fe018256788a572c5e9614ea258a95b6eacd
```

Every check, shared-library build, test build and combined build used:

```text
-ownership -enable-globals -nocache -no-parallel
```

The test runner compiles individual `_test.v` files directly. It does not invoke the pinned compiler's `v test` driver, which does not pass its own ownership checks.

## Regression suites

| Suite | Tests | Principal behavior verified |
| --- | ---: | --- |
| `core_test.v` | 27 | Response gates and foreground drains, cancellation with late replies, deep JSON snapshots, full integer range and negative zero, capability/ingress binding, authentication/status, prompt conversion and Gemini abort handling, startup integration and debug subscriptions |
| `config_test.v` | 21 | Settings observation, typed/sorted initial options, mode/config precedence, conversion metadata, shared watches, optimistic rollback, dependent-default retries and conflict termination, cancellation, list/delete semantics, timestamps, directories and MCP configurations |
| `handlers_test.v` | 24 | Permission cancellation, weak thread lifetime, file read/write differences, subagent replay tri-state, ordered terminal pre/forward/post effects, output bytes, native resource disposal, structured errors and teardown |
| `sessions_test.v` | 18 | Shared callers, abandoned and replaced loads, response application ordering, failed replay drains, late new-session cleanup, default mode rollback, subagent guards and complete SDK error records |
| `stdio_test.v` | 16 | Startup error grace, process-exit drain and timeout, response/status priority, transport closure, OS wait failure, real stderr/error capture, child/lease release and weak store identity |
| **Total** | **106** | **All passed** |

The tests found and drove fixes for destructive map access through an owned JSON smartcast, floating-point conversion of large integer metadata, weak-versus-strong thread retention across native waits, response-gate draining, and missing foreground-owner identity in v2 ingress builders. These fixes use ordinary checked V ownership and borrowing; the module contains no `unsafe` ownership bypass.

## Reproduce

Select the pinned ownership compiler described in the repository README, then run:

```sh
python3 scripts/check_translation.py
V_COMPILER=/absolute/path/to/v_ownership ./scripts/test_acpv1.sh

/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -check -shared acpv1
/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -shared -o build/libacpv1.so acpv1
/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -o build/zed_acp_thread .
./build/zed_acp_thread
```

The combined example's first output line was:

```text
ACP v1: 9 client request handlers; 2 sorted initial config options; transport version 1
```

`scripts/build.sh` also includes the new module alongside the previously translated modules.

## Integration limits

The validation exercises native V executables and explicit fixture completions. It does not establish a connection to a live Zed or external ACP agent. Missing SDK transport, GPUI, project, thread, terminal, settings and process services are the typed adapter boundaries described in [acpv1_adapters.md](acpv1_adapters.md). Adapter calls requiring a result remain pending until a host supplies it, and disabled services report an explicit unavailable error.

The source inventory and comment ledger can be regenerated only from the byte-exact pinned Rust file:

```sh
python3 scripts/record_acpv1_translation.py /path/to/zed/crates/agent_servers/src/acp/v1.rs
```
