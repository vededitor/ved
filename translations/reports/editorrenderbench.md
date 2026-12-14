# Editor rendering benchmarks — rank 788

This is the V ownership translation of all 20 production functions and all 461
lines of `crates/benchmarks/benches/editor_render.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The source contains no comment tokens.
The function map is `docs/editorrenderbench_translation.json`.

## Preserved behavior

The six benchmark registrations retain their names, ordering, multi-cursor input
sizes, group, input label, and sample size. Initialization installs test settings,
loads test fonts, initializes the base theme, then initializes the editor.

Multi-cursor setup selects all text, splits selections while keeping them, and
focuses the editor. Each iteration inserts `hello world` and deletes the previous
word twice with both ignore flags false. The long-line benchmark creates a fresh
buffer, window, and editor on each iteration. Rendering retains seed 1, the
exclusive 10000–90000 size range, the branch between simple and random buffers,
and alternating downward/upward movements.

The EditorConfig case retains the four nested configurations, worktree 0, local
read/write buffer, relative file path, and insertion/backspace toggle followed by
downward/upward movement. The content helpers preserve all literal text and loop
bounds: 3000 requested lines generate 3300 actual newline-terminated lines, as in
Rust. The generated configuration contains all 24 sections and 3960 generated
properties. Independent evaluation of the pinned Rust literals verifies the
entire resulting code and configuration via SHA-256, including whitespace.

Highlighted rendering retains the Rust-language/theme setup, full probe range,
assertion that highlighting produces a span, local buffer/language attachment,
idle wait, syntax-style sharing, and renderer callback. The minimap variant sets
Always/AllEditors before this setup. `ZED_BENCH_HUGE` being present, even with an
empty value, enables the third multi-cursor input.

## Ownership and external adapters

`BenchFile` owns an `Arc[RelativePath]`; its clones share the same allocation.
`path` and `file_name` return explicit named-lifetime borrows. Native handles own
an `Arc` whose final destructor calls the backend-supplied release operation and
destroys that operation's captured owner. The `native` constructor is an explicit unsafe adapter boundary: its release
payload must own captures or retain external storage through the final native
release. Current V interface erasure cannot enforce that obligation.
Borrowed handles cannot be retained by
a backend without explicitly cloning them. Iteration and renderer values own the
native entities and text captured by the corresponding Rust closures.

`Host` is the typed placeholder boundary for the missing GPUI, editor, language,
settings, random generator, and benchmark harness implementations. It receives
owned buffers, text, and callback captures where Rust transfers ownership.
Source-local ordering, branches, strings, callback actions, toggles, and checks
are implemented in V. The random generator adapter must implement the source
StdRng/RandomCharIter/random_rust_file behavior; this port does not substitute a
different pseudo-random algorithm. Buffer creation must assign its native entity
ID just as the Rust `cx.new` callback does. `BenchFile.to_proto` intentionally
panics, matching the source's `unimplemented!()`.

The current compiler omits some implicit cleanup after calls through mutable
interfaces. Explicit scoped `drop_owned` defers preserve lexical Rust destruction
for the affected non-transferred values. Native release counters check that
callbacks and per-iteration editors release their owned entities exactly once.
The compiler itself is unmodified.

## Validation

The per-module receipt records the actual latest upstream compiler revision,
production declaration build, eight behavioral groups, three rejected ownership
fixtures (use after move, escaping a file-name borrow, and an unmarked unsafe
native factory call), and an imported
positive control. Behavior and positive-control programs also run under ASan and
UBSan. Leak detection is disabled because standard-library allocation cleanup
under `-gc none` is outside this port's guarantee; explicit native release counts
remain checked. These checks do not claim execution against a native GUI backend.

```sh
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/validate_after700_batch2.py build/upstream \
  --module editorrenderbench --sanitizers \
  --output build/editorrenderbench_validation.json
```

## Generated text cleanup

`join_owned_lines` takes ownership of the generated line array through
`OwnedLines`. Its destructor explicitly releases each string and the array
buffer after the join has copied the text. This closes a cleanup omission in the
current compiler's inference for a plain array passed to `join`.

`cleanup_test.v` verifies empty, single-line, and Unicode joins with allocated
input strings. With `-d track_heap`, the official allocation hooks count every
allocation and release inside this focused operation; the scope must finish
with zero live allocations. The fixed-storage tracker does not change allocator
behavior. Both the ordinary and ASan/UBSan instrumented runs check these release
counts, alongside the existing native-handle counters.

```sh
V_SKIP_VVMRC=1 build/toolchain/v/v3_ownership -ownership -nocache -b c \
  -cc gcc -gc none -no-parallel -W -no-skip-unused -d track_heap \
  -o build/editorrenderbench_cleanup_heap editorrenderbench/cleanup_test.v
build/editorrenderbench_cleanup_heap
```
