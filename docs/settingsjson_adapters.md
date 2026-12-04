# Settings JSON ownership translation

Rank **150**, `crates/settings_json/src/settings_json.rs`, is translated at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All **13 production
functions** and **31 production comment entries** have exact source mappings.
The Rust inline tests are outside the production scope; focused V suites
exercise the edit and ownership contracts.

## Preserved editing logic

The module updates object values recursively, preserving unchanged comments
and formatting; finds exact key ranges; replaces, removes and renames keys;
constructs missing nested objects/arrays; follows `#index` array paths;
replaces/removes/appends array entries; handles adjacent commas and whitespace;
infers indentation; formats JSON with a prefix indentation; and rejects
trailing content when parsing JSON with comments. Edits retain byte ranges and
owned replacements and are applied sequentially, matching the source's
mutating update algorithm.

`Text` is the unique owner of the editable string. V does not permit a `mut
string` parameter, so source `&mut String` operations use `mut Text` and rebind
its owned `value`. Its `Drop` implementation destroys that unique string through
V's `drop_owned` intrinsic; `Text.as_str()` provides an explicit-lifetime
borrowed view. Explicit destruction is necessary because the current compiler
accepts escaping references from an ordinary struct with a string field; the
real `Drop` owner makes that invalid escape a checked error.
`JsonValue` is an owned recursive JSON tree with ordered keys, exact scalar
text and byte ranges. `put` consumes its inserted value; `clone` makes an
independent tree. Returned `Edit` values and parsed trees transfer ownership.

## Parser and sibling boundaries

The external serde/tree-sitter crates are represented by a self-contained
JSONC syntax adapter. It supports comments, trailing commas, strings and
Unicode surrogate escapes, strict scalar parsing, ordered object values,
array children and byte ranges. Editing retains duplicate object pairs in
source order and matches the first exact serialized key spelling; decoding
retains serde's last-value behavior for repeated decoded keys. The owning JSON parser derives from the
repository's existing `keymapfile` compatibility parser and adds source-range
tracking. The editing parser tolerates Unicode whitespace; the deserializer
still validates JSON whitespace and complete input consumption.

`SyntaxCursor` retains the source error-child check and restores the cursor
position after inspection. Full tree-sitter recovery for arbitrarily damaged
documents remains an external-parser integration concern. The built-in
adapter supplies valid JSONC trees and the tested punctuation/recovery surface;
it is not a replacement for every tree-sitter error-tree shape. Wiring the
native parser means replacing the `syntax_tree`/`next_token` adapter functions
with native syntax projections while retaining the edit policy.

The source's generic serde deserializer is represented by the owned JSON value
boundary. Callers perform their typed schema conversion after the parser has
validated the entire input. This boundary avoids a placeholder that silently
returns an empty decoded object.

## Validation

Validation uses latest unmodified V **0.5.2**, source
`23a9611d80cba890032708cc9743e115eca3b13e`, with `-ownership -W -gc none` and GCC.
All production declarations are compiled using `-no-skip-unused -shared`.
Seven behavior groups passed AddressSanitizer and UndefinedBehaviorSanitizer
with leak detection disabled: comment-preserving object edits, array
replacement/append/removal, recursive update diffs, range/rename/indent
behavior, JSONC/surrogate parsing and nested construction, and error-cursor
restoration, and duplicate syntactic key ordering. Ownership fixtures require moved JSON values and escaped text
references to be rejected, with a compiled and executed positive control.
