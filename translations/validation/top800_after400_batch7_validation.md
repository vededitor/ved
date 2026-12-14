# Ownership batch seven: twenty sources beyond rank 400

Completed **20 previously untranslated Rust source files** from `top800.txt`, using parallel agents and independent source/ownership review. All source-local production functions and comments are mapped to compiling V modules. The combined executable imports and exercises all twenty modules.

The pinned Rust source revision is `1ee5d079e0c70319134f3579db345be210b808bb`. The [completed selection](top800_after400_batch7_selection.json) records ranks, paths, blobs, licenses and individual validation receipts. Complete production maps cover **283 functions or required declarations**, **647 original comment tokens**, and **6,593 production-section Rust lines**. The inventory includes production code after inline test modules, including both sections of REPL plain output.

## Selection and source coverage

Ranks **1–400 were excluded**. The [historical selection proof](top800_after400_batch7_selection_proof.json) examines immutable baseline commit `4ce03b0cf44de84f2bef1063594f975c2687c7a4` and tree `f4270f8728d7c25ec045997d2e46ddf37999c7c9`. It checks 8,620 Git blobs, 1,575 metadata JSON files, 501 primary source-identity records, 388 manifest module records and three reservations. None of the twenty selected identities had a primary map, manifest claim, reservation or completed translation; all selected module directories were absent.

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 452 | `crates/agent/src/tools/create_directory_tool.rs` | [`createdirectorytool`](../createdirectorytool/) | 6 | 49 | 11 | 1 |
| 471 | `crates/which_key/src/pending_bindings.rs` | [`pendingbindings`](../pendingbindings/) | 9 | 13 | 6 | 1 |
| 495 | `crates/language/src/modeline.rs` | [`modeline`](../modeline/) | 10 | 56 | 12 | 1 |
| 509 | `crates/proxy_handshake/src/handshake.rs` | [`proxyhandshakestate`](../proxyhandshakestate/) | 8 | 44 | 10 | 1 |
| 545 | `crates/sandbox/src/util/host_filesystem_location.rs` | [`hostfilesystemlocation`](../hostfilesystemlocation/) | 16 | 161 | 12 | 1 |
| 553 | `crates/project_symbols/src/project_symbols.rs` | [`projectsymbols`](../projectsymbols/) | 13 | 5 | 9 | 1 |
| 566 | `crates/language_selector/src/language_selector.rs` | [`languageselector`](../languageselector/) | 18 | 1 | 6 | 1 |
| 586 | `crates/fuzzy_nucleo/src/strings.rs` | [`fuzzynucleostrings`](../fuzzynucleostrings/) | 13 | 5 | 13 | 2 |
| 603 | `crates/fuzzy/src/matcher.rs` | [`fuzzymatcher`](../fuzzymatcher/) | 7 | 11 | 10 | 1 |
| 612 | `crates/git_hosting_providers/src/providers/github.rs` | [`githubprovider`](../githubprovider/) | 19 | 5 | 8 | 2 |
| 626 | `crates/git_hosting_providers/src/providers/bitbucket.rs` | [`bitbucketprovider`](../bitbucketprovider/) | 17 | 9 | 6 | 1 |
| 639 | `crates/gpui/src/input.rs` | [`gpuiinput`](../gpuiinput/) | 33 | 39 | 3 | 1 |
| 646 | `crates/gpui_apple/src/metal_atlas.rs` | [`metalatlas`](../metalatlas/) | 16 | 10 | 6 | 1 |
| 654 | `crates/text/src/patch.rs` | [`textpatch`](../textpatch/) | 16 | 8 | 7 | 1 |
| 659 | `crates/reqwest_client/src/reqwest_client.rs` | [`reqwestclient`](../reqwestclient/) | 14 | 38 | 11 | 1 |
| 687 | `crates/gpui_macos/src/pasteboard.rs` | [`macpasteboard`](../macpasteboard/) | 21 | 26 | 6 | 1 |
| 703 | `crates/bedrock/src/bedrock.rs` | [`bedrockclient`](../bedrockclient/) | 5 | 22 | 7 | 1 |
| 732 | `crates/repl/src/outputs/plain.rs` | [`replplainoutput`](../replplainoutput/) | 14 | 86 | 6 | 1 |
| 736 | `crates/gpui_macos/src/system_notifications.rs` | [`systemnotifications`](../systemnotifications/) | 12 | 46 | 8 | 1 |
| 793 | `crates/gpui_windows/src/directx_atlas.rs` | [`directxatlas`](../directxatlas/) | 16 | 13 | 6 | 1 |

Every module has production V, behavior tests, imported ownership fixtures, a `docs/<module>_translation.json` map and `docs/<module>_adapters.md` boundary description. Original comments are preserved inline or in compiling comment archives. Source auditing checks exact function/comment inventories, full production ranges, source blobs and mapped V declarations. These checks support behavioral review; they are not a formal equivalence proof.

## Validation

The [aggregate receipt](top800_after400_batch7_validation.json) verifies all twenty completed module gates against exact module/dependency file sets, source maps, scripts and compiler identity. It regenerates the historical eligibility proof and freshly compiles/runs the [combined executable](../examples/top800_after400_batch7/main.v).

- **20 complete production modules** compile with unused declarations included.
- **163 behavior groups** pass normally and under ASAN/UBSAN.
- **22 negative ownership fixtures** fail at the expected source line with the intended ownership diagnostic.
- **20 imported positive controls** compile and execute normally and under ASAN/UBSAN.
- The combined executable passes normal and sanitized execution.
- The runner treats assertion failures and memory diagnostics as failures even if a generated runner returns status zero.

Compiler: **V 0.5.3 a35accb**, unmodified upstream revision `a35accb759f533730a9bc88cec2f921c88437d80`. The explicitly built `v_ownership` executable, embedded source hash, bootstrap revision and executable SHA-256 are recorded and rechecked. The compiler was refreshed from upstream; no compiler patches or downgrades were used.

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Ambient compiler flags and test filters are cleared. Sanitized execution uses `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Global leak scanning is disabled. Targeted native release counters, descriptor checks and Weak-expiry tests verify the covered lifetimes. Linux is the validation host. Tests use typed doubles for macOS/Windows GPU, clipboard and notification APIs.

## Ownership decisions

Owned task inputs, strings, arrays, bodies and callback captures move into their consumers. Synchronous inputs are borrowed. Shared entities, text, native leases, queues and cancellation state use actual `sync.arc` owners and Weak references. Owning destructors explicitly release their fields, including early-error and cancellation paths.

The current upstream compiler does not enforce every aggregate or returned-reference loan with the same restrictions as Rust. Public values that would expose those gaps use independent snapshots or retained immutable views. GPU views keep native objects alive after cache deletion or atlas destruction. Filesystem descriptor views retain the captured canonical identity; callers bind a retained view before accessing its raw descriptor. These choices preserve storage lifetime while sometimes extending it conservatively beyond the source borrow.

Lifecycle tests exposed omitted cleanup of unnamed retained temporaries, optional Arc projections, partially constructed GPU objects and boxed loop values, plus duplicate cleanup on one notification error path. Local owning guards, indexed borrowed access, explicit cleanup and idempotent destructors resolve these paths with the upstream compiler unchanged. The combined executable checks the published APIs together.

## Preserved behavior and reviewed corrections

**Text and matching.** Modelines preserve Emacs/Vim syntax, filename and language mappings, and Unicode whitespace around captures. Text patches implement source composition/inversion/range transforms; tests include eight source golden cases and 2,160 sequential-edit composition checks. The fuzzy matcher retains reverse subsequence bounds, recursive scoring, slash/word/camel-case bonuses, smart-case penalties and UTF-8 byte positions. Its Unicode lowercase/property tables match Rust 1.100.0 and retain source provenance. Nucleo strings retain shared text, total float ordering, byte ranges, case/length penalties, balanced parallel segments, joined worker lifetimes, cancellation and matcher return order; the external Nucleo engine/query/pool is typed explicitly.

**Tools and filesystem identities.** Directory creation preserves global-skill classification, permission and sensitive-settings order, symlink-prompt precedence, rechecking project membership, cancellation and error messages. Outside-project creation prepares a canonical target, requests approval, then finalizes or discards exactly the created directory through typed sandbox adapters. Host filesystem locations retain the actual canonical/native identity and normalize grants by keeping only input identities. Linux tests cover real descriptors, independent duplication, rename survival and final close. Independent review corrected Rust Path Debug quoting/escaping and lossy display of invalid UTF-8; raw identity/path bytes remain unchanged.

**UI and application services.** Pending bindings preserve dispatch filtering, order and display composition. GPUI entity input forwards all source operations with retained entity/context owners. Language and project-symbol pickers preserve filtering, selection, icons, preview snapshots, highlight offsets, path display and weak task targets. Project symbols keep visible results before external results, descending OrderedFloat scoring including NaNs, label tie breaks and the shared result limit. REPL plain output preserves streaming buffer updates, cache behavior, terminal rendering and owned render resources. Bedrock preserves request options, thinking variants, exact signed/unsigned integer values, error categories and stream items.

**Protocols and platform resources.** Proxy handshake state preserves incremental SOCKS/HTTP exchange planning, partial input, leftovers, size limits and error behavior. Its HTTP parser boundary receives the source header capacity and fails explicitly until a parser is connected. GitHub/Bitbucket preserve links, request construction and PR parsing, including Rust first-line handling and exact u64 validation. The HTTP client preserves shared connection settings, proxy/read-timeout configuration, reader polling, redirect/request timeout propagation, query redaction on both send-start and poll errors, duplicate/raw-byte headers, deep response-batch cleanup and abort-on-drop ownership. Metal and DirectX atlases preserve cache/reference counts, reverse allocation search, slot reuse, formats, upload guards and device-loss handling. Clipboard and notification ports preserve native item/category/callback ordering and retained lifetimes; notification queues remain nonblocking and actual host schedulers run their owned workers.

## Integration boundaries and licensing

Typed adapters cover missing sibling services, native APIs and third-party engines. They expose required inputs and ownership transfers; unavailable operations return errors or the source's defined absence value. Host implementations must connect GPUI/executors, editor/project operations, permissions/sandbox preparation, HTTP/TLS/AWS transports, Nucleo/httparse, Metal/Direct3D and platform clipboard/notification APIs. Tests establish translated local logic and resource contracts, not a complete native Zed application.

The selection records each source license. Seven primary sources use Apache-2.0 and thirteen use GPL-3.0-or-later. Generated Rust Unicode tables retain their original MIT or MIT/Apache notices and provenance. Existing dependency implementations are reused without changing their source licenses.

## Reproduction and publication

Refresh the latest unmodified upstream compiler with `bash scripts/update_v.sh`, then build its explicit ownership driver before new validation:

```sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -d ownership -gc none -prealloc \
  -o build/toolchain/v/v_ownership build/toolchain/v/cmd/v
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch7.py /path/to/zed \
  --sanitizers --output build/top800_after400_batch7_fresh.json
```

`record_top800_after400_batch7.py` records completed module gates. `finalize_top800_after400_batch7.py` verifies frozen receipts and freshly executes the combined example. Changed module/dependency bytes or a different compiler require new receipts.

Completed ports and reviewed corrections were pushed incrementally to `main`, preserving concurrent work through non-forced expected-head updates. The [publication proof](top800_after400_batch7_publication.json) checks complete committed module/dependency file sets and all recorded validation-input hashes against an immutable published tree. Its source commit identifies the exact validated snapshot.

The publication check passed for source snapshot `ba108b60b070f58467b2bbb3c058c3366c7fec7a`: **225 source and validation files**, with exact file-set checks across **25 module/dependency directories**. The final publication commit adds this proof and report text; all validated source and receipt hashes remain unchanged.
