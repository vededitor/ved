# Bedrock validation

The final rank-32 module was compiled and exercised with V ownership mode using V `0.5.2 947109a`, including the batch compiler fixes recorded by the repository. Exact source and compiler hashes are in `bedrock_validation.json`. The native, AddressSanitizer, ownership-boundary and shared-library gates were all rerun successfully with the final `v_ownership_serial` binary, SHA-256 `014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`. All 15 V source hashes remained unchanged during this final validation.

| Gate | Result |
| --- | --- |
| Source coverage | All 101 production function entries have executable V mappings |
| Comment coverage | All 190 production comments match the exact indexed ledger |
| Native behavior regressions | 13 passed |
| Native ownership/lifecycle regressions | 5 passed |
| AddressSanitizer | The same 18 regressions passed with `-ownership -gc none`; no memory-error or double-free diagnostics |
| Public ownership boundary checks | 4 invalid examples rejected on their intended fixture lines; 1 valid clone/borrow example accepted |
| Native shared library | `build/libbedrock.so` compiled successfully |

All compilations use `-ownership -enable-globals -nocache -no-parallel`. The sanitizer adds GCC AddressSanitizer instrumentation and disables leak scanning for V standard-library GC-managed allocations; native release counters independently verify exact lifecycle behavior.

Behavior coverage includes credential/environment precedence, serialized keychain operations, stale authentication generations, expiring credential caching and timeouts, retained account listings and public capability fallbacks, hourly cache refresh, authenticated control-plane dispatch, model overlays and Mantle replacement, message merging and whitespace filtering, system thinking/tool text, shared reasoning provenance, signed-history filtering, image ordering and compatibility failures, dummy history tools, cache points, output/thinking budgets and sampling exclusion, Converse tool/reasoning/refusal streams, Mantle cumulative/independent snapshot boundaries, SSE chunk boundaries, signing inputs, unsupported Responses fields and pending native delivery.

Lifecycle regressions verify expired weak handles, configuration views retaining state, pending completion drops cancelling owned work, completed credential tasks releasing their service owner and resolver timeouts invoking native cancellation. Each service bundle is released exactly once. Readonly optional state uses immutable helpers; task inspection returns a weak control rather than extending native work.

The ownership compile fixtures reject reuse of a consumed request, reuse of a consumed state handle, a borrowed settings reference escaping its snapshot and access to the private generic state callback. The positive fixture retains a cloned handle and keeps its borrowed snapshot alive. A rejection is counted only when the expected diagnostic appears on the fixture's own expected error line.

The source's trailing Rust test module is excluded under `top50.txt`'s translation policy. These are focused V regressions, not a port or execution of the upstream test suite. Native AWS, credential-store, filesystem, catalog, OpenAI, rate-limiter and GPUI services remain the explicit adapters described in `bedrock_adapters.md`. No external service success is inferred from dispatch, and no AWS or graphical end-to-end validation is claimed.

## Reproduce

```sh
V_COMPILER=/path/to/v_ownership_serial ./scripts/test_bedrock.sh
V_COMPILER=/path/to/v_ownership_serial ./scripts/test_bedrock_asan.sh
V_COMPILER=/path/to/v_ownership_serial python3 scripts/check_bedrock_ownership.py
/path/to/v_ownership_serial -ownership -enable-globals -nocache -no-parallel \
    -shared -o build/libbedrock.so bedrock
python3 scripts/inventory_bedrock.py /path/to/pinned/bedrock.rs
python3 scripts/check_translation.py
```
