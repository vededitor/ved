# Rank 96: terminal hyperlinks

The `hyperlinks` module translates every production body in `crates/terminal/src/alacritty/hyperlinks.rs` at Zed `1ee5d079e0c70319134f3579db345be210b808bb`: 11 functions, 21 synchronous closures, nine macro invocations and four derived trait operations. All 28 original production comment entries occur both in the indexed comment ledger and beside the relevant V logic. The Rust test module (lines 482–2010) is excluded; the V regression suite exercises the translation and its native contracts independently.

## Executable source-local behavior

`new_searches` compiles the fixed URL expression and ordered configured path expressions. It drops failed path compilations after emitting the source warning and silently disables a failed URL compilation. `default_searches` passes no path expressions and a zero timeout. The exact URL regex bytes are retained in `regex.v`.

`find_from_grid_point` gives an existing OSC8 cell hyperlink priority, extending its range left and right while URI and hyperlink identifier match. Cursor-boundary clamping and wrapped-grid behavior are delegated to Alacritty. Otherwise it finds the first URL match containing the hover point, sanitizes punctuation and normalizes file URLs. The source checks containment **before** removing punctuation; hovering a removed delimiter can consequently return a range which no longer contains that point. The V code preserves that decision.

`path_match` reconstructs the line one terminal cell at a time, preserving the first cell verbatim, expanding later tab cells to spaces, ignoring both wide-character spacer flags, trimming ASCII whitespace and tracking the hover's UTF-8 byte offset. It uses native regex capture offsets for the whole match and optional `path`, `link`, `line` and `column` groups. Optional unsigned coordinates parse exactly as Rust `u32`, including a leading plus and overflow rejection. Prefixes ending at an unbalanced opening parenthesis are removed; balanced parentheses remain. Byte ranges become terminal cell positions through the source's wide-character expansion and adjustment sequence. The returned grid range includes both endpoints.

A path expression matching anywhere blocks all subsequent expressions, even when none of its matches cover the hover point. The timeout is checked only after an expression has no matches; it uses saturating monotonic elapsed time and strict `elapsed > timeout`. A duration below one millisecond disables path matching, matching `Duration::as_millis() == 0`.

`normalize_hyperlink_match` treats successful `file://` conversion as a path, with URL parsing and `UrlExt::to_file_path_ext` supplied by native adapters. The POSIX OSC8 fallback locally reproduces the pinned source's `path_segments().skip(1).flat_map(percent_decode)` sequence. In particular, it does not insert separators between segments. Invalid UTF-8 fails this fallback. The final fallback strips the seven-byte `file://` prefix. The observable behavior is retained even where the pinned fallback is surprising.

## Native boundary and placeholders

Create a `Host` with `new_host(id, HostCallbacks{ ... })`. Its request callback receives typed `Request` operations and returns an owning `Reply` or an error. `new_term(&host, native_id)` transfers a real terminal handle to V. `new_searches(&host, &patterns, timeout_ns)` returns a unique owning search set. `find_from_grid_point(&term, point, mut searches, style)` borrows both resources and returns `!FindResult`; `present` preserves Rust `Option` independently from an adapter failure. Both resources must use the same host identity.

The host supplies only missing dependency methods: Alacritty dimensions/cell/movement/line bounds/grid iteration/wide expansion/URL matching/string extraction, `regex::Regex` compilation and captures, `url::Url` parsing and the sibling `util::paths::UrlExt` conversion. No source-local selection, punctuation, path reconstruction, timeout, capture handling or normalization branch is stubbed. See `hyperlinks_dependency_contracts.json` for exact operation fields and results.

The `iterate_after`, `url_matches` and `captures` operations create unique native iterator handles. Their `next_cell`, `next_match` and `next_capture` operations advance once and return `present=false` at the end. They must not eagerly collect the remaining grid or all regex matches. The V loops stop immediately on the source's end or hovered-match condition. Each private cursor releases before its borrowed terminal/regex scope ends; the grid cursor releases before capture matching starts, and each capture cursor releases before testing its regex priority or timeout.

`iterate_after` begins strictly after its supplied point and may cap traversal at the supplied end. The terminal must remain stable for the entire synchronous call. Cells normalize `LEADING_WIDE_CHAR_SPACER` to bit 1 and `WIDE_CHAR_SPACER` to bit 2; no other flag is tested by the translated source. URL and capture iterators retain native order. Capture byte ranges describe the input UTF-8 string, including optional named groups; invalid adapter byte ranges are rejected explicitly. A native capture iterator must retain an independent copy of the supplied request text until it is released because the callback's Request borrow ends when it returns.

`new_missing_host()` is a compilable placeholder. Its request callback returns `missing hyperlinks native adapter: <operation>`. The source's normal regex-compilation and URL-conversion fallback branches still apply. It does not implement a terminal engine, arbitrary regular expressions or a URL library. A native caller must provide all required release callbacks and appropriate request implementations before connecting real resources.

## Ownership

The module requires V's actual `-ownership` mode. Strings, capture snapshots, parsed URLs, search collections and match results are owned values. Read-only inputs borrow through `&`; the top-level search set uses the source's mutable borrow. Retained independent snapshots explicitly clone. `HyperlinkMatch` clones its string, compares all fields for Eq/PartialEq and uses V's structural formatter for diagnostic Debug presentation.

Each compiled regex, terminal or iterator handle is unique and has a `Drop` implementation. Its release callback runs while a strong `sync.arc.Arc` lease keeps the host alive, then that lease is dropped. Cloning `Host` shares the same native context, not a copy of its state. Neither a terminal nor a search set is clonable. The negative ownership fixtures require move/reuse and live-borrow/reassignment failures. The positive fixture checks independent match clones, scoped borrows and a terminal retaining its host after its construction scope exits. The behavior suite counts native iterator advances to prove that a first hovered match avoids traversing later matches. It also checks cursor release before borrowed resources and final host release after all resources.

## Verification commands

```sh
python3 scripts/record_hyperlinks_translation.py /path/to/pinned/hyperlinks.rs
V_COMPILER=/path/to/v bash scripts/test_hyperlinks.sh
V_COMPILER=/path/to/v python3 scripts/check_hyperlinks_ownership.py
v -ownership -enable-globals -nocache -no-parallel -no-skip-unused \
  -path "$PWD|@vlib|@vmodules" -shared -o build/libhyperlinks.so hyperlinks
```

The last command forces compilation of every production declaration. These native-contract tests do not substitute for testing with an actual Alacritty terminal and the pinned Rust regex/URL dependencies.
