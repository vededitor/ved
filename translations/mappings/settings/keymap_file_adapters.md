# Rank 104: keymap file

`keymapfile` translates `crates/settings/src/keymap_file.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. It includes all 54 production function
bodies and the two validator trait declarations. The two test-support helpers and
the inline test module are excluded. The source inventory, function map and
original/adapted comment ledger account for all 98 production-prefix comments.
The source map separately indexes the async `load_keymap_file` function at line
871 and its existing `KeymapLoadTask`/`wait` implementation. It is included in the
54 production bodies. There are no explicit async blocks or async closures in
this source's production section.

## Executed logic

The module implements JSONC keymap parsing with insertion-ordered bindings,
per-section context validation, partial loading, unbind-before-binding precedence,
action input parsing, validator dispatch, nested action sequences, action/schema
metadata, alias-aware binding matching, all Add/Replace/Remove branches, telemetry
and filesystem fallback ordering. Editing a default writes a user binding and,
when its keys change, a suppression unbind. Removing a user binding removes only
the first matching entry, including when duplicate sections exist. A context
change updates a one-entry section in place or removes its old entry and appends
a new section while retaining its key-equivalent setting.

The JSON compatibility implementation accepts comments and trailing commas for
keymap content, strict JSON for action-argument strings, and preserves object
insertion order. It rejects invalid shape/escape syntax, duplicate typed section
fields and non-finite numbers. JSON action equality ignores object key order and
retains integer-versus-floating number distinctions. It replaces the missing
serde_json/settings_json parsing dependencies without altering source-local load
or editing decisions.

## Typed external boundaries

`Host` contains static typed callbacks for GPUI action construction, native action
comparison/cloning, predicate parsing, keybinding construction, keyboard mapping,
keystroke matching/unparsing, native action registration, SettingsAssets access,
and the settings_content ActionName schema builder. Default missing services
return explicit errors or panic where the original API cannot return an error.
A native adapter supplies each registered action's own schema and any referenced
schema definitions. `sequence_registration()` provides metadata for registering
the source's special `action::Sequence` action. Its factory must still use the
special keymap parser path rather than the deliberately failing direct builder.

A native `Action` is an owning descriptor with type identity, input and opaque
owned payload bytes. `Host.build_action`, `actions_equal` and `clone_action` are
the dynamic GPUI integration contracts. Descriptors for NoAction, Unbind and
Sequence are implemented locally. Their children are independent owning values.
The default descriptor comparison/clone operates on the represented value; an
adapter for richer native actions supplies its corresponding dynamic operations.

The two settings_json text-editing callbacks receive the original text, exact
array index/key path, replacement value, optional replacement key and indentation
width. They return one checked byte-range replacement. They remain explicit
placeholders so an integration can preserve comments and whitespace exactly as
the upstream text editor does. Behavior fixtures use a deterministic JSON tree
adapter to check edit decisions; they do not claim to reproduce those missing
text-editing routines or native platform keyboard behavior.

`FileSystem` contains the loading operation and initial-content supplier. An
owning `KeymapLoadTask` retains a real `sync.arc.Arc[FileSystem]`; running it calls
the load service and falls back only for the typed NotFound result. The native
executor can schedule the task without losing its captured filesystem owner.
Filesystem failures other than NotFound propagate unchanged. This does not
perform live disk I/O until a filesystem adapter is installed.

## Ownership representation

Owned strings, JSON trees, actions, arrays, schema state and output text move.
Mutation uses `mut`; reads use `&`; retained independent values clone explicitly.
Shared context predicates, the validator registry and the filesystem use real
`sync.arc` ownership. Optional predicate/validator owners use zero-or-one-element
owning arrays: unwrapping a borrowed optional Arc caused the compiler to drop an
unretained alias. Array projections borrow explicitly, and cloned bindings retain
additional strong references; sanitizer and reference-count checks cover this
adaptation. `KeybindUpdateTarget['a]` borrows its context, keystrokes,
action name and arguments for synchronous use. A named target binding retains a
compiler-checked source loan. Inline construction of Add, Replace and Remove
operations, however, let source strings move while the returned operation still
stored their borrowed targets. The historical probes and compiler outcomes are
recorded in `keymap_file_retained_operation_probes.json`.

All operation constructors now create independent `OwnedKeybindUpdateTarget`
snapshots for the stored source, target and from slots. These snapshots own their
context, action name, action arguments, and deep-cloned keystroke array, including
each keystroke's strings. `KeybindUpdateOperation` has no lifetime parameter;
`update_keybinding` consumes it, and its explicit `clone` method makes independent
snapshots. Telemetry and target formatting borrow their owned receiver only for
the call. Their ordinary helper implementations ensure automatic cleanup on the
unmodified compiler. Three regressions execute Add, Replace and Remove after all
input scopes have exited, using nonempty arguments and keystrokes; the Add case
also uses an operation clone after the original is consumed.

The public `sections()` and `bindings()` accessors return a named-lifetime
reference to their complete owner. Callers inspect `section_entries` or
`binding_entries` on that borrowed owner. This is a representation adaptation:
the current compiler accepted a moved owner when only a returned reference to
its array projection remained live. Borrowing the complete owner makes both
use-after-move and escaping-local-view probes fail at the intended diagnostics.
The binding-location search helpers now return an owned key string alongside
their scalar section index and binding kind. Their original call sites keep the
parsed keymap in scope, and the owned snapshot also remains valid after that
scope exits, as checked by an additional regression.

`parse_action_value` returns a copyable validated shape selector. The caller
borrows names and input directly from its existing JSON owner inside the same
function. The private `action_name_ref` and `action_input_ref` helpers are used
only in immediate comparisons, serialization, cloning and synchronous native
build calls while that JSON owner remains alive. The compiler accepted references returned through the former Result
view, so no such reference is exposed by this API. This retains source borrowing
without creating escaping views or allocating duplicate action inputs.

The consumed `KeymapLoadTask.wait()` receiver forwards to the ordinary
`wait_keymap_load` function. This ensures automatic destruction of its Arc owner
on the compiler observed during validation; a direct method body left that owner alive in a runtime
strong-count regression. No compiler changes, ownership suppression, raw pointer
escape, manual free, or unsafe block is used.

## Validation

Refresh the latest unmodified upstream V compiler with
`bash scripts/update_v.sh`, then run
`V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/test_keymap_file.sh`. It compiles every
production declaration with `-ownership -W -gc none -no-skip-unused -shared`,
compiles and executes the test file directly, and runs five negative ownership
fixtures plus a positive clone/borrow control. Direct test compilation avoids
rebuilding V's unrelated `vtest` utility under ownership mode.

Regenerate the source audit with
`python3 scripts/record_keymap_file_translation.py /path/to/zed/crates/settings/src/keymap_file.rs`.
The focused tests cover JSONC order/shapes, partial-load precedence/errors,
sequence errors/clones, default suppression, alias/duplicate/context edits,
schema exclusions/deprecations, filesystem owner release/fallback, duplicate
validator registration, JSON numeric/duplicate-field behavior, and retained
operation/location lifetimes. Run
`V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/sanitize_keymap_file.sh`
for the same suite under AddressSanitizer. It checks invalid
memory access and frees with leak detection disabled; it does not claim complete
V standard-library allocation reclamation under `-gc none`.

Recorded compiler revisions describe observed validation snapshots. They are
not required toolchain pins; future checks should refresh and use current V.
