# Vim digraph and literal input, rank 840

All seven source functions are translated. The port preserves custom/default lookup precedence in both key orders, multi-codepoint strings, literal octal/hexadecimal/Unicode/decimal input, replacement characters and overflow values, newline-to-NUL conversion, prefix-stack transitions, and deferred key redispatch. The source intentionally admits hexadecimal digits while accumulating decimal literals; the resulting decimal parse failure still inserts byte 255.

`Ui2EditorHost` is the typed boundary for editor insertion, ignored input, keystroke parsing, deferred dispatch, action registration, and error logging. These methods must be connected to the UI2 editor host. The local `Vim` operator stack implements the same push/pop transitions; nonliteral operators use the `other` variant because their behavior belongs to the surrounding Vim module.

The separate `digraph/default` data module is supplied as `[]Digraph`; `default_digraphs` constructs its map through an exclusive mutable borrow. It does not substitute a reduced default table. `Digraphs` stores `sync.arc.Arc[string]` values so lookups clone shared ownership rather than copying or stealing map entries. Direct membership checks plus borrowed `clone()` calls avoid copying a temporary owning Arc out of a map lookup. Incoming Rust `&str` arguments remain borrowed; Rust `String` prefixes move through the state machine.

Tests cover lookup precedence/reversal, shared lookup reuse, disabled input, numeric forms and error cases, deferred keystrokes, and empty-operator errors. Imported ownership fixtures exercise the public action type.
