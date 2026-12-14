# Language configuration translation

The port preserves every configuration field, default construction, matcher
ordering, override selection, legacy/new block comment decoding, paired bracket
scope extraction and all regex serialization/schema functions.
File loading validates UTF-8 before invoking the TOML decoder, preserving Rust's
`read_to_string` rejection of invalid encoded file contents.

TOML/Serde and the Rust `regex` compiler are external crates. `TomlDecoder` and
`RegexCompiler` are explicit typed function boundaries; `missing_toml_decoder`
and `missing_regex_compiler` return errors. A host decoder must implement Serde's
required fields, defaults, the `documentation` alias,
flattened matcher, nonzero tab sizes, character sets, ordered debugger uniqueness,
and custom deserializers. It must not silently accept invalid regex syntax.
`Regex` retains the validated source representation needed by this file; matching
and native compiled-program storage belong to the regex integration. Tests use
explicit fixture adapters and do not claim that a native TOML decoder or regex
engine has been attached.

Rust shared string fields and the matcher use actual `sync.arc.Arc` owners.
Generated `IClone` preserves Arc sharing and independently clones owned arrays,
maps and strings. Matcher comparisons borrow storage. `Override[T]` stores zero
or one owned payload so an absent payload never constructs an invalid default
native owner. The selected value is returned as an owned snapshot by
`override_as_option`, preserving all three Set/Remove/inherit decisions.
`RegexOption` represents an optional regex inside a V result, whose compiler does
not accept nested `!?Regex` syntax.

`deserialize_brackets` consumes its input entries and moves each bracket and its
disabled scopes into corresponding arrays. Legacy block comments receive an
empty shared prefix and tab size zero, exactly as in the Rust compatibility arm.
The plain V `BracketPair` default leaves booleans false, as Rust's derived Default
does. Decoders can use `deserialize_bracket_pair` to apply `surround = true`
only when the field is omitted. `deserialize_soft_wrap` accepts the four snake
case names and the legacy `preferred_line_length` alias. `SoftWrap.serialize`
writes the canonical `bounded` name for that alias.

## Ownership adaptation for overrides

Current unmodified V accepts an invalid generic array-element borrow escape even
with explicit `'a` lifetimes. Both an optional-reference helper and a direct
borrowed-parameter helper were tried. The isolated compiler probe is retained in
`languageconfig/compiler_probes/` and is not counted as a successful rejection.
The production API therefore exports no such unchecked borrowed reference.

`override_as_option` returns `?T` containing an independent owned snapshot.
Strings, arrays and maps clone storage; struct snapshots use their `IClone`
implementation (shared Arc resources retain the same underlying owner); scalar
values copy. This changes the Rust `Option<&T>` API to an owned result and adds
copy cost for collections, while preserving the immutable configuration value
and all override selection rules. Callers can safely retain the result after the
source override/original is dropped. Tests exercise this escaped owned result,
Arc retention, move rejection and normal/sanitized execution.
