# Rank 44 validation

The rank-44 translation covers **71 production function bodies and 24 comment
entries** from lines 1–1914 of pinned Zed `buffer_search.rs`. The full source
is 189,164 bytes and its SHA-256 is
`cd79da82b70b9c0d8635d03a4855e1d104e4498bee38fad3aac40ca06441bf6a`.
The recorder requires this exact hash before regenerating the inventory,
function map and comment ledger. It accounts for the registration and
rendering macros as well as named function bodies.

## Executed checks

| Check | Result |
| --- | --- |
| Exact-source inventory and symbol mapping | 71/71 production functions mapped |
| Exact-source comment preservation | 24/24 comment entries preserved |
| Focused native behavior suite | 9 tests passed |
| Invalid ownership compile fixtures | 4/4 rejected at the intended source line and diagnostic |
| Valid borrowing/cloning control | Compiled successfully |
| GCC AddressSanitizer, complete focused suite | Compilation exit 0; runtime exit 0; empty sanitizer log |

The compiler is the unmodified revision recorded in
[the toolchain metadata](ranks_44_46_48_toolchain.json). All compiler commands
use `-ownership -enable-globals -nocache -no-parallel`. The reproducible source
records are generated with:

```sh
python3 scripts/record_buffer_search_translation.py /path/to/pinned/buffer_search.rs
```

The shared `scripts/audit_ranks_44_46_48.py` independently regenerates source
inventories and validates symbols, source sections and preserved comments.
Its results belong to the batch validation record.

## Behavior and lifetime suite

```sh
V_COMPILER=/path/to/v_ownership bash scripts/test_buffersearch.sh
```

The nine tests exercise the following production decisions:

1. Replacing a pending search closes its receiver; stale completion is
   rejected; query errors cancel; empty queries complete ready; active cached
   matches remain available while a replacement is pending; successful
   completion updates history.
2. Suggested regex queries are escaped and wait for results before activation;
   dismissing during the search prevents the guarded activation.
3. Editing a query preserves the activation and macOS pasteboard continuations.
4. Navigation honors the wrap guard and direction; replacement preserves the
   opaque match data, token and next-match behavior.
5. Settings refresh only at the source-defined point; selection filtering,
   field cycling, history draft handling and Unicode uppercase cases work.
6. Deferred macOS pasteboard reads respect focus and external selection state.
7. Rendering changes with item capabilities and available width, and callbacks
   invoke the translated actions through their retained/weak identities.
8. Cloning a native owner increments its strong count, final scope exit releases
   it once, weak handles expire and abandoning a pending bar cancels its receiver.
9. An owned request keeps the native item alive until the host starts/consumes
   it; releasing that request allows weak expiry, and a completion whose weak
   item is gone closes its receiver without committing results.

These are focused V regression tests. They are not a claim that the excluded
upstream inline test module was translated or executed.

## Ownership compiler checks

```sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_buffersearch_ownership.py
```

[The machine-readable result](buffer_search_ownership_validation.json) records
the actual exit status, expected source line and compiler diagnostics for
each fixture. The rejected operations are reuse of a moved bar, native owner
or receiver, and moving a directly borrowed bar. The independent positive
fixture uses valid borrowing and explicit cloning. A compilation error for
an unrelated cause does not count as a passing negative case.

## AddressSanitizer

The final sanitizer pass compiled `buffersearch/buffer_search_test.v` and ran
all nine tests using the following command shape from the repository root:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -gc none -cc gcc -g \
  -cflags '-fsanitize=address -fno-omit-frame-pointer -fno-pie' \
  -ldflags '-fsanitize=address -no-pie' \
  -path "$PWD|@vlib|@vmodules" \
  -o build/buffersearch/regressions_asan buffersearch/buffer_search_test.v
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 build/buffersearch/regressions_asan
```

Both exit codes were zero. The final `build/buffersearch/asan_run.log` was
empty. The shared `scripts/sanitize_ranks_44_46_48.sh buffersearch` reproduces
the same flags. Leak detection is disabled because V documents that
non-builtin standard-library allocations rely on its garbage collector. This
check detects invalid accesses and frees; exact native resource release is
checked separately through strong counts and release callbacks.

The sanitizer initially exposed an owning-map optional-extraction defect,
and resource-count checks exposed imported-method and optional-owner cleanup
defects. The supported lowering and historical reproductions are recorded in
[the compiler limitations note](buffer_search_compiler_limitations.md).

## Integration scope

The checked code compiles and executes the translated local behavior. Native
GPUI, editor/searchable operations, search compilation, asynchronous execution,
history, pasteboard and rendering remain external adapter responsibilities
described in [the adapter guide](buffer_search_adapters.md). These checks do
not establish a fully integrated Zed GUI or runtime equivalence for every
untranslated sibling service.
