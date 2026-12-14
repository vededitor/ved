# Vim search translation

`vimsearch` translates rank 206, `crates/vim/src/normal/search.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, Git blob
`0bd50498df1d6e408a7f9de7f4952b47e0579f65`. Its production range is lines 1–853:
15 functions and 59 exact Rust comment tokens. The trailing inline test module
is excluded. The function map includes local helpers and async continuations;
`source_comments.v` retains every source comment with its original line number.

## Executable local behavior

The port registers all ten source action handlers and implements the four word
search actions, next/previous-match actions, search deployment, search submission,
find commands, replacement commands and the replacement parser. The six explicit
serde action structures have executable JSON decoders with their required fields,
boolean defaults and unknown-field rejection. ReplaceCommand retains its source
`no_json` restriction. Unit action registration stays a typed GPUI boundary.

Search setup preserves the mode/operator/count/selections and owns its dismissal
subscription. Dismissal restores the saved ranges once. Submission adjusts the
count only when the selected head differs, saturates at zero, handles Helix's
select-all branch, validates saved anchors against the current editor, restores
the prior mode/operator, writes the search register and constructs the resulting
motion. Command-F state is reset in the same order before subsequent Vim search.

The cursor query scan remains local: a word later on the current line wins over
earlier punctuation; otherwise the first punctuation run is used. The scan stops
at a newline, records the UTF-8 offset after the selected character, asks the
imported buffer for its surrounding range, and optionally moves the cursor there
without scrolling. A nonempty selection or absent word falls back to the search
bar's selection suggestion. Regex escaping runs even when regex search is off,
as in the source. A missing suggestion clears the search and drops its task.

Replacement range construction, smartcase precedence, explicit i/I overrides,
global editor fallback, gdefault inversion, confirmation/count-only branches,
selection order, range clearing, final search refresh and removal of the
one-match-per-line flag are all local. The parser preserves Vim's grouping and
repetition escape conversion, numeric capture conversion, literal dollar
escaping, phase transitions, repeated-g toggling and last-i/I precedence.

## Typed native and sibling boundaries

`Host` supplies the APIs that belong to GPUI, Editor, BufferSearchBar, settings,
the command-range resolver and the scheduler. Unlinked operations fail explicitly
instead of pretending to provide an editor or completed task.

| Boundary | Imported responsibility |
| --- | --- |
| Entity and toolbar lookup | Return actual owned entity handles, or absence, for pane/workspace/editor/search bar. |
| Settings, counts and forced motions | Read the imported global settings and consume pending Vim count/motion state. |
| Editor selection and snapshot methods | Produce anchors/snapshots/characters, classify a rune, resolve a surrounding word, read buffer text and perform selection changes. |
| Search-bar primitives | Show/focus the bar, get a query or selection suggestion, set options/replacement, create a search future and select/replace matches. |
| Command-range and anchor methods | Resolve the imported CommandRange, read the end-line length and construct before/after anchors. |
| Vim commands and motion dispatch | Perform imported mode/operator/editor effects, visual marks, register writes and the completed search motion. |
| Subscription and task execution | Retain the provided callback/job owner, deliver dismissal events, poll native search futures and log/notify errors. |

`Anchor` is an imported value representation with offset, revision, buffer,
identity and bias fields. A binding must preserve the original anchor's full
equality identity and validity; `identity` can represent remaining opaque source
anchor identity. The local count adjustment compares the complete represented
anchor. `Operator` carries an owned name/payload representation for the imported
operator type. Local mode/operator-stack updates accompany the native effect
callbacks; a binding should treat those callbacks as execution effects rather
than applying the same local update twice.

The query snapshot owns its native snapshot handle and complete character
iterator result. Classification and surrounding-word resolution remain imported
buffer algorithms; the source's choice of which character/range/query to use is
performed locally. Host primitives preserve GPUI's entity-update borrowing and
event-delivery contract. In particular, `schedule` enqueues its job and must not
run it synchronously inside an action update, and subscription delivery follows
the host's event queue.

## Ownership and continuations

Vim and editor entities use actual `sync.arc.Arc`/`Weak` owners. `VimCell` owns an
ordinary data payload and an address-stable mutex initialized after Arc
allocation. Its private lifetime-bound guard controls mutation and unlocks in
Drop. No owning `shared` payload is used. `native_resource['a]` returns an
explicit borrow tied to the owning Arc.

The dismissed subscription owns a callback containing only a weak Vim entity.
Replacing/resetting search state releases the subscription and its callback.
The cursor-motion async job retains Vim strongly, exactly as `cx.entity()` does
in the source. Find-command jobs retain only a weak search bar. Replacement jobs
retain their editor strongly and Vim/search bar weakly. Their native futures,
saved selections and captures stay owned until completion or cancellation.

`poll_job` implements the continuation after `search.await`. A pending poll keeps
every capture alive. Once ready, the future is consumed, the weak search bar is
upgraded, and the appropriate local continuation executes. Weak-bar failure and
native search failure log an error; replacement deliberately ignores a missing
Vim during its final cursor movement, while still completing its other effects.
Dropping a queued job cancels/releases its future and all captured owners.
Concrete Drop methods release actual fields in place and are kept reachable with
the standard `@[markused]` attribute. The compiler remains unmodified.

## Unicode and verification

The delimiter predicate is Rust's Unicode Alphabetic union N, including
Other_Alphabetic marks and non-ASCII numeric characters. `unicode.v` copies the
already verified 858-interval Rust 1.100 / Unicode 18 table and binary-search helper
from `devcontainer/unicode.v`; its provenance and reproducible source hash are in
`docs/devcontainer_unicode.json`. The Rust MIT notice remains at
`docs/licenses/rust_unicode_MIT.txt`. The generated table has no Rust/Python or
network dependency at runtime.

The focused fixtures cover parsing/serde, search setup and early returns,
selection/mode restoration, Helix and saturating counts, command-F reset,
Unicode scanning and fallback, async captures and cancellation, smartcase,
replacement flags/ranges/order, native errors and exact native-owner release.
Actual compiler, sanitizer and source-audit results are recorded in the
translation metadata when validation finishes. These are module fixtures;
they do not claim a running complete Zed editor.
