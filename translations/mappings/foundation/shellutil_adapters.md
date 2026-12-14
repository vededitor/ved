# Shell utilities translation

Rank 308: `crates/util/src/shell.rs`, pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All 40 production functions, Windows branches, shell variants, and 58 production
comment tokens are translated. The source's inline test module is excluded;
focused V tests exercise its quoting cases and additional ownership, JSON,
Unicode, and platform-adapter cases.

## Ownership and public API

`Shell` owns its program, argument vector, and optional title, and supports an
explicit deep clone. `program_and_args` returns an owned program and an explicitly
lifetime-bound `BorrowedArguments` view. `args().len()` queries the view and
`args().to_array()` explicitly clones an independent argument vector. The view
retains a borrow of the configuration owner instead of exposing a bare array
header, whose nested escape is not rejected by the current compiler. Returning
either the view or its enclosing program/arguments result from a local owner is
rejected. The argument view is additionally bounded by its enclosing
`ProgramArgs` owner. `Shell.drop` and `ProgramArgs.drop` release their fields
through safe replacement assignments. `CowText['a]` distinguishes a borrowed
input, a static constant result, and newly owned text. Its lifetime is conservatively
bound to the input even when a particular branch produces owned/static text.
`into_owned` consumes the wrapper and produces an independent string. Shell
commands and argument arrays transfer ownership at the same boundaries as Rust;
read-only inputs use explicit borrows. No manual frees or disabled checks are used.

The explicit `to_json`/`shell_from_json` and shell-kind equivalents reproduce
Serde's externally tagged representations, required program/argument fields,
nullable optional title, positional struct payloads, ignored fields, and duplicate
recognized-field rejection before JSON object maps collapse duplicate names.
Default `Shell` is System; default `ShellKind` is Posix. Enum spelling in JSON is
case-sensitive (`PowerShell` for the kind, `with_arguments` for configuration).
`display_name` is the source's shell-kind Display implementation. The derived
Shell JsonSchema shape is exposed by `shell_json_schema`.

The local JSON scanner validates UTF-8 before decoding and checks every string
and object key for raw control bytes, the JSON escape alphabet, exactly four
hexadecimal digits per Unicode escape, and correctly paired UTF-16 surrogates.
These checks run before the external decoder sees malformed string tokens.
Escaped NULs, valid surrogate pairs, and ordinary Unicode remain accepted. Three
focused regression groups cover invalid tokens, valid boundary cases, and keys
or nested values that a settings/action decoder might otherwise ignore.

## External platform facilities

`ShellRuntime` supplies typed environment, executable lookup, filesystem, native
path, Windows system-shell, and logging adapters. Default Unix callbacks invoke
V's OS facilities. On Windows, the missing GPUI helper must be supplied through
`windows_system_shell`; its placeholder reports the missing integration rather
than inventing a shell. The `found_bash` callback is the logging boundary.

Retain one runtime for the process lifetime to preserve the source's `LazyLock`
Bash-discovery cache. Each runtime caches both success and failure, clones the
result, checks GIT_INSTALL_ROOT before the git executable's ancestors, and
requires both git-bash.exe and bin/bash.exe. Foreign-platform tests inject the
same contracts, so all Windows decision branches execute on the Linux host.
Path callbacks use the host's native path rules; `new_kind`'s Windows boolean
changes ASCII case-folding and fallback, not native path parsing. The string
boundary represents platform paths as UTF-8, as the source does after
`to_string_lossy`; a Windows host adapter must perform that lossy conversion for
non-Unicode native paths before returning them.

The shlex dependency is implemented locally from rust-shlex 2.0.1 (the pinned
Cargo.lock version), upstream revision
`653936e120cdd0a8d1b4f0837e2cce0f347da4c0`. Both bytewise quote-chunk selection
and token splitting retain its behavior, including comments, dangling escapes,
CR versus LF, non-ASCII bytes, empty words, and NUL handling. Its Apache-2.0
attribution is retained. Unicode Alphabetic and Alphanumeric tables come from
Rust 1.100.0 Unicode 18 data, blob `7eba224224d1d86bafd67e9a5233428031ab4739`,
under the Rust MIT license documented in `docs/licenses/rust_unicode_MIT.txt`.

Sixteen behavior/lifetime groups and four negative fixtures cover configuration
borrows, shell moves, quoted-input escape rejection, exact quoting, prefix
handling, Unicode variable boundaries, JSON variants, native defaults, and Bash
discovery/cache behavior. Current compiler revision and exact build/rejection
results are recorded by the batch validator.
