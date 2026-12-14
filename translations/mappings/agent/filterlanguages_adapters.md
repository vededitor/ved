# Language dataset filtering

Translates rank 715, `crates/edit_prediction_cli/src/filter_languages.rs`, at
Rust revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers
all nine production functions, including both feature variants of grammar
loading, and all 25 original production comment tokens.

The implementation loads TOML grammar configurations, groups and sorts language
extensions, detects extension or full-filename matches, filters original JSONL
lines and reports statistics. Language and extension filters use OR semantics;
unknown inclusion, missing cursor paths, blank lines, exclusion counters,
first-input selection, stdin sentinel, listing precedence and statistics output
follow the source. Statistics preserve the original spelling of unknown
extensions. Counts and the optional top-exclusion limit use unsigned 64-bit
values, matching `usize` on the validated 64-bit target.

## External integrations

`EmbeddedConfig` is the typed boundary for the grammar crate's embedded files.
`build_extension_to_language_map` consumes no caller data and skips invalid
UTF-8, malformed TOML and incorrectly typed fields. The dynamic variant reads
each grammar directory's `config.toml` from a supplied checkout directory.
The caller selects the loading variant and passes the resulting map into the
command. This replaces the external embedding/build-path macros without
hard-coding an unrelated checkout location.

`FilterLanguagesArgs` contains the parsed command fields. `cli_about`,
`cli_after_help` and `cli_options` preserve the clap command description, complete
examples/help, option names, short aliases, comma delimiters and value names.
Registration in the application's command parser remains an external adapter;
the filtering operation is directly callable with typed arguments.

TOML and JSON use the current V standard libraries. A lexical JSON guard checks
the complete document before dynamic decoding, including ignored fields,
number grammar, control characters and UTF-16 surrogate pairs. Duplicate object
keys retain the last value, matching the source's `serde_json::Value` access.
The local Unicode lowercase adapter reuses the necessary Rust-compatible
tables and casing helpers from `devcontainer/unicode.v`; its source/license
provenance is retained in `docs/devcontainer_unicode.json` and
`docs/licenses/rust_unicode_MIT.txt`. It preserves multi-character expansions
and contextual final Greek sigma. Unicode whitespace is recognized when
discarding blank lines.

## Ownership and native streams

Input arguments, path strings and maps are borrowed with `&` parameters.
Optional file paths are `?&string`, reflecting Rust's `Option<&Path>`.
Configuration and result strings own their storage; `FilterLanguagesArgs`
supports explicit cloning, corresponding to the original `Clone` derive.
Returned reports additionally expose the same counts and warnings that the
original command prints.

`LineStream` and the internal `FileWriter` are explicitly `Owned, Drop` native
stdio handles. A file stream is closed by its owner; stdin and stdout remain
borrowed process resources. Readers hold only one line at a time, validate UTF-8
and strip CR only from a CRLF-terminated line. Writers preserve line text,
append the source's newline and propagate write/flush failures. Parent output
directories are created before opening the destination. Paths containing NUL
are rejected. Native file behavior was validated on Linux.

Two current ownership-compiler limitations required local structure changes,
without modifying the compiler. An owned parent-path string declared inside an
option-guard block was cleaned twice on the successful writer return; the
path-specific writer helper now keeps that local at ordinary function scope.
Also, a nested standalone block did not invoke a stream's `Drop` at block exit,
although function-return destruction works. Production filtering/statistics
therefore use explicit `defer` closures alongside idempotent `close`/`drop`.
Callers requiring a stream to close before their function returns can call
`close()` explicitly. Tests verify actual descriptor closure for reader and
writer function returns and explicit reader closure.

## Validation

Unmodified V 0.5.3 `d2e47e4`, full revision
`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`, builds every production declaration
using `-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`.
Twelve behavioral groups pass, covering grammar loading, path precedence,
filtering/statistics, Unicode casing, complete JSON validation, streaming errors
and resource cleanup. The successful writer-path regression runs without the
previous duplicate-string-cleanup diagnostic. Two negative ownership fixtures
reject reuse of consumed command arguments and streams on their marked lines;
the imported positive control exercises repeated shared borrows and retained
path ownership. Final sanitizer and source-fingerprint results are recorded by
the collective batch validation.
