# VS Code and Cursor settings import

Rank 193, `crates/settings/src/vscode_import.rs`, at pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` is implemented by `vscodeimport`.
The source inventory maps all 46 production function bodies and all 25
production comment lines. The test-only Rust constructor is excluded; the
public parse_settings helper allows callers and focused tests to construct an
owned import from JSON with comments. A string-aware JSONC normalizer removes
comments and trailing commas before strict parsing, retaining exact numeric
lexemes and quoted comment-like text.

`VsCodeSettings` owns its content, preserves exact integer payloads, and retains its path with an actual
`sync.arc.Arc[string]`, matching the Rust Arc<Path>. Methods borrow the settings
object. Returned raw fields and strings are copied into independent owned
values; no pointer into a temporary decoded JSON value escapes. Import results
own their sections and fields. Host requests borrow their state and arguments,
with a real Arc retaining the native provider. Loading chooses the last existing
candidate exactly as upstream does and distinguishes filesystem and parse
errors in its contextual error messages.

Missing filesystem and OS path-discovery modules are typed host operations.
The default host returns explicit unavailable-service errors. Missing settings
schema types are represented by typed Section and SettingsContent structures.
Section fields contain serialized JSON: an absent key represents None, while
present false, zero, empty maps and strings remain distinct values. SettingsContent
keeps editor, project, theme and workspace groups separate for a future schema
adapter; its json method exports this grouped representation. It is not yet a
replacement serializer for the complete settings crate. Enum choices retain
the source meaning as named values; native integration maps the grouped data
into the full application schemas.

The translation preserves the settings conversion logic: defaults and omission,
CSS font-family parsing, numeric bounds, minimap behavior, format-on-save gating,
semantic token style precedence and colors, file-type inversion, inherited
exclusion lists, MCP command validation, panel precedence, platform terminal
environment rules, title aliases, telemetry choices and workspace policies.
Readonly exclusions suppress readonly inclusion conversion because Zed cannot
represent those writable exceptions. Unknown title tokens are dropped, while
unterminated tokens remain literal. An entirely empty translated title is omitted.

The batch build script uses the latest unmodified upstream V with -ownership.
The batch validation record states the production and behavior gates actually
executed. Native file discovery and full settings-schema wiring remain explicit
integration boundaries.
