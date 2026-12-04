# Language settings ownership translation

Rank **148**, `crates/language/src/language_settings.rs`, is translated from
Zed `1ee5d079e0c70319134f3579db345be210b808bb`. The translation map records all
**22 production functions** and **246 production comment entries**. Inline
tests are excluded from the production inventory.

## Preserved behavior

The module resolves global and file-scoped settings, language overrides,
embedded languages and cached buffer snapshots. It applies editorconfig and
modelines in source order; trims empty Prettier parsers; customizes language
server ordering and disabled entries; computes inlay-hint kinds and clamped
guide widths; handles provider/delegate debounce values; and compiles file
type and disabled-prediction patterns. Invalid file-type globs are skipped
while their original source patterns remain visible in the settings.

Every language settings field is carried by the typed `LanguageSettings`
surface, including formatting, completion, task, bracket, whitespace and
prediction options. `LanguageSettingsPatch` and nested patch structs retain
presence separately from false, zero and empty lists. They merge named maps
deeply, union Prettier plugins, replace ordinary arrays, recursively merge
serialized JSON option values, and expand/deduplicate `...` inheritance in
disabled prediction scopes. This implements the sibling `MergeFrom` contract
needed by the source's `from_settings` call.

## External adapters

`SettingsContext` is the typed projection of the missing GPUI settings store
and editorconfig store. The integration supplies global settings, location
keys (`worktree_id:path`), local settings and parsed editorconfig properties.
`Buffer`, `BufferSnapshot`, `File` and embedded language ranges expose the
immutable sibling APIs used by this file. They do not claim native editor
buffer subscriptions or settings-change notifications.

The external merged settings schema supplies required defaults as a complete
`LanguageSettings` value; nested patches represent per-language overrides.
Scalar sibling enum values that do not control local branches are retained as
strings, and external structured formatter values/Prettier JSON options are
serialized strings. Their native schema decoding remains the caller's job.
The prompt-format adapter retains all source variants and Zeta version values.

The portable glob adapter supports wildcards, recursive directory wildcards,
character classes, escapes and alternatives through the PCRE2 backend in
`agentsettings`. Invalid patterns produce errors. PCRE2 development headers
and `libpcre2-8` are required. Native globset-specific dialect extensions and
platform glob separator matching remain external-adapter integration concerns.
Absolute-path classification follows the native Rust `Path::is_absolute`
rules: Windows requires a drive root or a UNC/device/verbatim prefix, while
Unix recognizes `/` and leaves backslashes as filename characters. The pure
platform-selectable helper is tested for both platforms, including drive-relative
and incomplete UNC forms; `compile_glob` selects it using `$if windows`.
The rules were checked against [Rust's Path documentation](https://doc.rust-lang.org/std/path/struct.Path.html#method.is_absolute)
and its [Windows prefix parser](https://chromium.googlesource.com/external/github.com/rust-lang/rust/+/044c99df78da9464e2ad0a90494af1e584123ab4/library/std/src/sys/path/windows.rs).
The [implicit-root rule](https://doc.rust-lang.org/stable/src/std/path.rs.html#242-250)
only excludes ordinary `Disk` prefixes. Consequently the tests deliberately
accept verbatim drive-relative spellings and empty verbatim/device prefixes,
which Rust treats as having an implicit root despite their unusual spelling.
Home expansion uses the supplied home directory rather than reading process state.

## Ownership

Defaults, per-language settings and cached resolved settings use real
`sync.arc.Arc` owners. Returning an unchanged resolution clones the Arc and
keeps the same allocation; modeline/editorconfig changes clone the value into
a new Arc. `all_language_settings` returns a reference with explicit lifetime
`'a` tied to its `SettingsContext`. Arrays, maps, patches and returned values
own their storage, while readers use references.

The optional cached Arc is represented as an array containing zero or one
owner. This preserves source absence/presence and shared-owner behavior while
avoiding an owning alias emitted by the current compiler for an optional-Arc
smartcast. No raw pointer stand-in or compiler patch is used. A retained
settings owner remains valid after its context leaves scope.

## Validation

Unmodified upstream V **0.5.2** at
`23a9611d80cba890032708cc9743e115eca3b13e` is used with `-ownership -W -gc none`
and GCC. The production gate includes `-no-skip-unused -shared`. Six behavior
groups passed AddressSanitizer and UndefinedBehaviorSanitizer with leak
detection disabled: server/hint selection, modeline/editorconfig precedence,
glob filtering, cached-owner identity, location-specific resolution/debounce,
and nested patches/JSON merges. Ownership fixtures exercise moved settings,
context-reference escape and retained Arc owners.
