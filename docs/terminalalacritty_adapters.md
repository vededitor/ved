# Alacritty terminal adapter translation

`terminalalacritty` translates all 98 production functions and 34 source comment
tokens in lines 1–1162 of `crates/terminal/src/alacritty.rs`, pinned to Rust commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Test-only source functions and the final
Rust test module are excluded from the production inventory. The translation map
records exact source ownership, source lines, target symbols and comment text.

## Native integration boundary

The original file wraps the third-party Alacritty terminal, OS PTY functions,
regex engines, event loop, and the neighboring hyperlink module. `NativeApi`
provides typed placeholders for exactly those imported operations. An unconnected
entry fails explicitly. The V module does not claim to implement the Alacritty
emulator, native PTY, native selection semantics or regex engine.

`Term`, `Grid`, `RenderableContent`, native cells, native selections and options
are the adapter's typed mirrors of the corresponding imported objects. The
native implementation must synchronize the mirrors while it owns the terminal
lock, including when an event loop processes terminal input. A row is addressed
by its signed native line minus `Grid.topmost`. The rows contain the entire
addressable history and visible grid; dimensions and cursor metadata must remain
consistent. `TermLock` uses an actual Arc around a shared mutex-protected terminal,
and its `read` and `update` callbacks scope access to the lock. Native owners are
reference-counted leases whose final destruction invokes the configured release
callback; event-loop creation takes ownership of the PTY and terminal lock.

Native mode and cell flags are symbolic typed-mirror constants. They are not
numeric ABI constants: the integration translates each named native flag into
its corresponding mirror bit. Every source mode conversion is explicit and
unknown mode bits are omitted. Native config defaults remain owned opaque leases
in `TermConfig.native_defaults`; configuration construction replaces only the
source fields and appends the tree-branch character to the native semantic
escape set. Display-only terminals disable OSC 52. PTY terminals retain the
native default.

Native callback contracts preserve ownership. Event senders receive an owned
`PtyEvent`; failures are ignored at the same boundary as the source. PTY input
bytes are owned, while resize and shutdown retain separate error/debug logging.
Size-request callbacks are stored in a real Arc and translate the public bounds
to the native `WindowSize` on invocation. Windows PID fallback uses the supplied
native process-ID lookup and requires a nonzero live PID. Unix signal masks and
Windows argument-escaping settings are both represented in the cross-platform
options structure; the OS adapter uses the matching platform field.

Imported grid operations retain their original boundaries: `clear_saved_screen`
first delegates the native saved-screen clear, passes the original unbounded
reset ranges to `reset_region`, copies the current row to row zero, moves the
cursor to that row, and resets following rows. Native row-clear checks and grid
truncation remain imported methods. Native hyperlink lookup first applies the
source grid clamp. Native regex iteration receives the full signed grid range
and rightward direction; the private helper collects that iterator eagerly
because its only production caller immediately collects the entire result.

## Locally implemented behavior

All source control flow surrounding those dependencies is implemented: PTY and
config construction, every event conversion, selection updates and side
conversion, character/color/style access, all mode and cursor mappings, saved
screen row handling, used-line calculation, checked viewport deltas and hover
range shifts, content snapshots and bottom-row occupancy, full-content bounds,
wrapped-line reconstruction, and task-summary character/newline iteration.
`process_line` implements Rust's Unicode whitespace trimming, preserving leading
whitespace and skipping empty logical lines. UTF-8 is reconstructed from Unicode
scalar values. Float-to-window dimensions retain Rust's saturating float casts;
integer line/column casts retain their 16-bit truncation.

The source's task-summary safety comment is retained verbatim. The host must call
`append_text_to_term` only after the PTY is no longer alive, because the native
low-level input/newline methods deliberately leave parts of grid state
unsynchronized. No unsafe block is needed in the V translation.

## Ownership and validation

Native hyperlinks retain their original shared storage when converted to the
public wrapper and back. Public owned hyperlink IDs/URIs use Arc ownership.
`AlacCell.clone` explicitly shares the entire `CellExtra` Arc, including combining
marks and hyperlink metadata; it does not duplicate the shared extra buffer.
Borrowed getters and renderable iterators use apostrophe lifetimes and scoped
Drop guards tied to their root owner. Iterator output owns its cloned cell and
therefore remains valid after the borrowed iterator and terminal go out of
scope. PTY messages, searches, event payloads and options move by value.

The focused V tests cover native request release and Weak expiry, shared cell
storage, iterator output lifetime, all mode/conversion families, config policy,
selection branch behavior, event callback payloads, saved-screen preservation,
hover shifts and overflow, wrapped logical lines, Unicode whitespace,
bottom-row occupancy, full-grid regex bounds, and task-summary call ordering.
The imported positive fixture exercises valid shared ownership; three negative
fixtures require precise move, borrow and escaping-reference diagnostics.
