# macOS keyboard layout and shortcut equivalents

This module translates rank 374, `crates/gpui_macos/src/keyboard.rs`, at Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. All seven production
functions, all 24 comment tokens, and all 59 layout tables containing 1,282
character pairs are represented. The source crate is Apache-2.0; the repository's
`LICENSES/Apache-2.0.txt` applies to these translated files.

## Behavior and ownership

`MacKeyboardLayout` owns copied layout ID and display-name strings. Its accessors
return explicit lifetime-bound borrows. `MacKeyboardMapper` owns its optional
mapping data, and `get_key_equivalents` borrows that map from the mapper. The
`KeyEquivalents` wrapper gives a returned map an explicit owning boundary.
The layout and mapper implement `Drop` with original-field cleanup through empty
replacement values, so their accessors retain the owning receiver's lifetime
even for empty values.

`map_key_equivalent` consumes the incoming keystroke. When enabled and a mapping
exists, it substitutes only a key containing exactly one Unicode scalar value.
Empty keys, named keys, and multi-scalar strings are unchanged. The modifiers and
optional typed character survive the transfer unchanged. The keybinding adapter
implements the pinned GPUI macOS `from_keystroke` behavior: it moves the complete
keystroke into the binding without a second display-key representation.

The numeric rune literals in `key_equivalents.v` preserve the original table
direction and Unicode code points, including punctuation, combining marks, and
non-ASCII outputs. `key_equivalents.tsv` provides a compact readable fixture for
all pairs. Unknown layout IDs return `none`, including IDs that differ only in
case from a known ID.

## Native integration boundary

`NativeKeyboardApi` is the typed boundary for the missing macOS TIS, NSString, and
Objective-C integration. Its copy operation returns an owning `NativeInputSource`;
property reads borrow that handle and return owned UTF-8 copies; `release` consumes
the native retain. `new_layout` performs these operations in the source order:
copy, read ID, read localized name, then release exactly once. A zero handle returns
empty layout strings without property reads or a release call.

`UnboundNativeKeyboardApi` represents an unavailable platform by returning the
source's null-handle result. An actual macOS host must supply the native backend.
The translation does not issue Objective-C calls on non-macOS hosts. The keystroke
and modifier structures are local value adapters for the corresponding GPUI types.

## Validation

Six behavior groups exercise all 1,282 table entries, mapping enable/disable,
modifier and typed-character transfer, Unicode scalar counting, unknown layouts,
native operation ordering, copied-string independence, and the null native path.
Four negative ownership fixtures check consumed keystrokes, consumed native
retains, an escaping layout string borrow, and an escaping mapping borrow.

The table audit independently compares the numeric V tables and the readable
fixture to the pinned Rust tables:

```sh
python3 macoskeyboard/audit_tables.py ../zed-source/crates/gpui_macos/src/keyboard.rs
python3 scripts/audit_top400_after300_batch2.py ../zed-source --module macoskeyboard
```

The module receipt records the current unmodified V compiler and focused
compilation results. The final batch validator supplies the sanitizer results
and fingerprints of the exact files it validates.

The layout and mapper destructors replace their owned string/map fields with empty values, destroying the original storage. This avoids the current upstream compiler behavior where `drop_owned` on a borrowed receiver field can destroy a clone instead. Borrow lifetimes and mapping behavior are unchanged.
