# Prediction example records and batch input

Rank 893 translates all eight production functions and retains all 23 source
comments from `crates/edit_prediction_cli/src/example.rs`.

The port reuses the existing complete `editpredictionspec.ExampleSpec`,
`zetaprompt.Zeta2PromptInput`, `predictionscore.PredictionScore`,
`predictioncli.PredictionProvider`, and `predictionudiff.OpenedBuffers` types.
Project and buffer entities are real shared native-resource owners. The sibling
QA schema is represented by a typed holder for its complete serialized record.

Cursor reconstruction preserves byte coordinates, UTF-8 boundary snapping,
offset clamping, newline counting and first-line prefix columns. Paths passed to
this text API are the host's lossily decoded native path strings, corresponding
to Rust Path::to_string_lossy. The repo parser preserves the source's `@` branch,
first colon/slash splitting, repeated `.git` suffix removal, URL segment errors,
and exact two-segment assertion. `UrlParser` must attach the Rust-compatible
WHATWG URL library; a generic split of an HTTP string would not preserve its
normalization contract. Path joining and filename components use `pathcomponents`.

The current unmodified compiler accepted an escaping `RepoName['a]` aggregate
whose source field borrowed a local Example, even with an explicit named lifetime.
The production representation therefore owns the SSH URL snapshot and HTTP
owner/name strings. This adds a copy for Rust's borrowed Cow branch and makes a
returned repository name safe after its source Example is destroyed. An actual
scope-exit behavior test and imported positive control cover that case.

`FilesystemHost` implements actual file/stdin reads and UTF-8 validation.
`Codecs` explicitly attaches the external serde JSON decoder and neighboring
ExampleSpec Markdown parser. The JSON adapter must preserve the flattened spec,
all local fields, and the original serde rules: absent optional fields become
None; predictions/score/qa default to empty; actual_output is required but JSON
null invokes `deserialize_null_as_empty_string`; native state is skipped. For
serialization, empty predictions/score/qa and the annotated None fields are
omitted, while zed_version and the unannotated prompt options retain JSON null.
No empty successful decoder substitutes for a missing service.

The file reader implements `.json`, `.jsonl`, `.md`, stdin, stem-derived default
names, Rust line endings, and contextual fail-fast errors locally. Its original
entry point panics on failure; `read_example_files_checked` exposes the same
failure text for tests/embedding. Sorting is stable by repository ascending and
revision descending. Grouping moves every example, keeps within-repository
order, and appends each empty-repository example as a singleton. Repository-group
order is deterministic first appearance; Rust HashMap order is unspecified.

Failed file reads use `ExampleHost.format_path_debug` for the source's Rust
`Path` debug representation. `FilesystemHost` reuses `utilpaths.debug_os_string`,
which escapes quotes, backslashes, newline/carriage-return/tab/NUL, remaining
ASCII controls, invalid native path bytes, and platform-specific surrogate
representations. `Codecs.path_unicode.is_printable` is the typed attachment for
Rust's version-matched Unicode debug-printability table. The default missing
Unicode callback fails explicitly if a non-ASCII scalar needs classification;
ASCII formatting and invalid-byte escapes require no callback. Native hosts
must supply this classifier, or supply an equivalent complete path formatter
through `ExampleHost`. A regression checks escaped controls, non-printable and
printable Unicode, invalid bytes, and their complete failed-read error messages.

Owning arrays are drained destructively for sorting and grouping; the consumed
input array's empty storage is explicitly released. `ExampleGroups` is an
explicitly owning result container with recursive Drop, ensuring the current
compiler releases every nested group at scope exit. Shared payload destruction
is checked with a Weak-expiry regression. Imported controls exercise independent
repository ownership and reject use of an example array after grouping.
