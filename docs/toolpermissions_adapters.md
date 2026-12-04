# Tool permissions

Rank 137, `crates/agent/src/tool_permissions.rs`, is translated from Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All 13 production functions are
mapped in `toolpermissions_translation_map.json`; inline tests are excluded by
the ranking's scope. Production comments are retained in `source_comments.v`.

The module implements built-in deletion rules, chained-command checks,
normalized multi-path expansion, configured permission precedence, invalid
pattern rejection, path permission comparison and confirmation detection.
`agentsettings` supplies the real owned compiled-regex and settings types.
The five built-in regular expressions retain the Rust syntax and flags. The
agentsettings native matcher uses PCRE2 with a Drop owner inside an Arc; Rust
regex and PCRE2 are separate engines, so uncommon syntax differences remain
at the documented external regex boundary.

Rust string/slice/settings references become borrowed `&string`, `&[]string`
and struct references. Consuming command iterators and permission decisions
become owned values. Decisions support explicit independent cloning;
`most_restrictive` consumes both inputs and transfers the chosen result.
Compiled regexes share the reference-counted matcher supplied by agentsettings.
Rule lookups iterate borrowed map entries to preserve Rust HashMap.get loans;
no owned map entry is fabricated or freed by permission evaluation.

`Environment.parser` uses the existing `shellcommandparser.ParserHost`
boundary for the external brush-parser library. Unconnected callbacks return
errors, resulting in `Unsupported`/`none` exactly as parser failures do in the
source: protected terminal commands are denied and parsing failures disable
allow patterns. `Environment.system_shell` explicitly supplies the system shell
selection instead of depending on a native settings service. All eleven source
shell variants are represented; `unsupported` retains the future compatibility
branch. Native project/tool integration must supply the real parser and shell.

The immutable hardcoded rule set is constructed through
`hardcoded_security_rules`; this replaces the Rust LazyLock allocation while
preserving identical decisions. No filesystem is accessed by normalization.
Windows path components are selected at compile time. The native V adapter
also exposes a platform switch for Linux-hosted Windows fixtures. It preserves
ASCII drive recognition, drive-relative paths, UNC server/share prefixes,
device namespaces, exact verbatim drive prefixes, verbatim UNC and generic
verbatim prefixes, implicit roots and the distinct separator rule after a
verbatim root. Prefixes and root components are omitted from the joined output
exactly as in the source. The adapter was checked against Rust's primary
[Windows prefix parser](https://github.com/rust-lang/rust/blob/main/library/std/src/sys/path/windows_prefix.rs)
(blob `37417b2bbc4753043764499cc4c3937d5fe3733d`) and
[Path component iterator](https://github.com/rust-lang/rust/blob/main/library/std/src/path.rs).
These Windows parsing fixtures execute on Linux; a native Windows executable
has not been built in this environment.

Focused behavior tests cover deletion guards and traversal, full-command
allow requirements, deny/confirm precedence, parser failure and fixtures,
invalid regexes, defaults and raw/normalized path decisions. The ownership
fixtures pair rejected reuse after `most_restrictive` with explicit cloning.
