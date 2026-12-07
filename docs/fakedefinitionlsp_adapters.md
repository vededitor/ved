# Fake definition LSP

All source-local indexing, notifications, query capture processing, annotation
heuristics, definition/type lookup and source position helpers are translated.
The registry registration declares the five notifications and both request
handlers, full-document synchronization and the exact fake binary/server name.

Native tree-sitter is represented by `ParseOutline`, which must return ordered
query captures. Missing grammar, outline configuration and parse errors cause
the same early indexing failure after stale definitions have been removed.
`Registry.register` attaches the typed registration and returns the host's server
receiver. `FileSystem` supplies the existing fake project's load/file inventory.
Missing registry/parser/filesystem implementations explicitly fail; they never
fabricate definitions. The native notification executor should retain a cloned
`FakeDefinitionServer` for each asynchronous notification task; each exposed
handler is the source closure's actual work, with I/O outside the index lock.

The index, language and filesystem have real Arc ownership. Shared mutable
state uses an owned mutex; unsafe interior access is restricted to the locked
state. Responses clone locations, and selected words own their string storage.
Reading a stored file takes a text snapshot before extracting a word
because V does not expose immutable map-value references without unsafe code.

The source's coordinate convention is intentionally preserved: byte offsets
convert to Unicode scalar counts, while word lookup treats `character` as a
UTF-8 byte column. Invalid columns inside a UTF-8 code point return `none` instead
of provoking Rust's slicing panic. URI conversion currently targets absolute
POSIX file paths; a Windows host must provide its platform URI normalization.
Character classification uses V's Unicode tables. Original production comments
are retained verbatim alongside the corresponding V implementation.

## Word ownership adaptation

The current unmodified ownership compiler does not reliably constrain an optional
borrowed string slice to its source lifetime across the helper call. A focused
lifetime check exposed invalid storage access with the initial borrowed API.
`word_at_position` therefore returns `?string` with an independent copy of only
the selected word, replacing Rust's `Option<&str>`. The source's byte positions,
selection rules and optional absence are unchanged. This adds a string copy,
and callers may safely retain the result after the input text is destroyed.
Normal and sanitizer tests exercise that retained result; ownership fixtures
also verify that consuming it prevents later reuse.
