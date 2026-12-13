# V language support (`vlang`)

Native V support for the V port of Zed. The `vlang` module supplies the
registration data, the Zed language queries, the VLS language-server adapter,
task templates and the V/veb snippet set. `languagesinit` registers V in the
built-in catalog, so V needs no extension host: its configuration and queries
are embedded in the module.

## What it provides

- **Registration**: `availablelanguages` finds `.v`, `.vsh`, `.vh`, `.vv`,
  `v.mod` and V shebang scripts. `languagesinit` adds a `v` catalog entry naming
  the `vls` adapter and the `v_context` provider. Those names still resolve to
  the generic `Provider` placeholders, whose `execute()` reports
  "provider adapter unavailable"; the implemented `vlang.VlsAdapter` is not
  wired into that registration yet, and the editor-side LSP UI is deferred.
- **Queries**: highlights, brackets, indents, outline, overrides, redactions,
  runnables and textobjects, embedded from `vlang/queries/` with
  `$embed_file`. V ships eight of Zed's ten query assets; injections have no
  V target and semantic-token rules are unnecessary because VLS emits only
  standard LSP token types.
- **VLS adapter** (`vlang/vls.v`): resolves `vls` on PATH with an
  install hint (`v ls --install`), exports `VLS_V_COMMAND` from the editor's
  `v`, forwards `language_servers.vls.settings`, tints completion entries by
  kind and appends a signature only when it adds information. It also offers
  the two MCP context servers: `vls --mcp` and `v mcp serve --read-only`.
- **Tasks** (`vlang/tasks.v`): the `V: Build` / `Run` / `Test` family of
  vscode-vlang, including check, vet, format, optimized build, C emission and
  the c2v steps.
- **Snippets** (`vlang/snippets.v`): the 71-entry V/veb set, decoded from the
  embedded `snippets/v.json`.

## The desktop editor

`editorapp` already highlighted V with the shared lexer. V-specific token
coloring now adds function and method names, types and builtin types, struct
fields and parameters, attributes (`@[inline]`), compile-time `$` constructs
(`$if`, `$embed_file`), module and import names, constants, operators and
punctuation. It also handles `v.mod` (not Go's go.mod), `.vh`/`.vv`, and
extensionless scripts with a V shebang. `editorapp/v_runnable_line` marks
`fn main` and `fn test_*`, which `editorui` draws as gutter play markers on
macOS. The marker is visual only: it is not connected to a task execution
action, and no VLS or Run action is wired into the editor UI yet.

## Ownership

Embedded assets are immutable compile-time data. The VLS adapter keeps the
editor boundary explicit: `Host` owns PATH lookup, settings and logging, and
the adapter returns owned binaries and settings. Completion labels own their
span text and filter only the identifier range. Tests use a `FixtureHost` and
verify retained owners, missing binaries and error messages.

## Provenance and licensing

The assets under `vlang/queries/`, `vlang/snippets/` and `vlang/config.toml`
are ported from [metif12/zed-vlang](https://github.com/metif12/zed-vlang)
(MIT), which follows vlang/vscode-vlang (GPL-2.0) for its TextMate scopes.
The grammar the queries target is
[undivisible/tree-sitter-v](https://github.com/undivisible/tree-sitter-v)
(ISC). VLS behavior follows vlang/vls (GPL-2.0); only data and behavior were
taken from the GPL-2.0 projects, and no GPL-2.0 source was copied into this
GPL-3.0-or-later module. See `vlang/source_comments.v`.

## Validation

Validated with V 0.5.3 (`c00a5a5`) and the ownership checker enabled: the
`vlang` suite, the `languagesinit` catalog suite, and the `editorapp` V syntax
suite, including a 10,001-line lexer throughput check, all pass. The desktop
editor's UI integration is covered by the repository's macOS/Linux editor CI.
The development host is Windows and could not build the project's `-prod` V
toolchain (an upstream V3 link error redefines a native module-cache object),
so in-project builds are left to CI rather than claimed here.
