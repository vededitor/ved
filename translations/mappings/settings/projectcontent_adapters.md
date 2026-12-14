# Project settings content translation

Rank 309, pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`:
all 12 production functions, 391 comments, 27 structs and 12 unit enums are
translated. Inline Rust tests are excluded by top400.txt. GPL-3.0-or-later.

## Behavior

The pinned-blob-checking `projectcontent/generate_types.py` generates declarations,
codecs, recursive merges, variant metadata and schema shapes. Every source field
and comment is represented. Handwritten logic preserves flattened settings, Git
enablement, fallible recovery, LSP defaults, semantic-rule file errors/prepend
order/style predicates, server enablement and command debug redaction.

Root parsing resolves duplicate keys at every depth, matching its intermediate
serde JSON tree. Standalone struct codecs reject repeated known fields. Parsing
retains exact unsigned integers, optional omission, positional struct arrays,
comments/trailing commas and untagged-variant order. Recoverable option errors
retain valid siblings; invalid required/defaulted maps fail the root.

Merges combine structs/maps, ignore absent options and replace ordinary arrays.
Splicing vectors expand `...` and keep first occurrences; extending vectors append
without deduplication; saturating booleans cannot revert true. Every enum merge
replaces the entire value, including equal context-server variants. Semantic rules
prepend. RGBA accepts the pinned hex forms and Rust Unicode whitespace. Debug
redaction uses the original case-sensitive suffixes and omits timeout as Rust does.

## Ownership and missing modules

Inputs are borrowed; parsed strings, maps, arrays, JSON and results own independent
storage. IClone and merge helpers preserve independent copies. Arc string map keys
become owned V string keys, copying storage. LspSettingsMap.into_iter consumes the
wrapper and transfers entries. ParseResult keeps its owning optional payload
private: clone_value borrows/copies; into_value consumes the result and transfers
the payload while destroying diagnostics. Three negative fixtures and a positive
control verify these moves and parsed values surviving their input scope.

AllLanguageSettingsContent and ProjectTerminalSettingsContent are typed sibling
placeholders that preserve/merge JSON objects. Full field validation, application
defaults and schemas for those foreign sections remain integration dependencies.
Small pinned sibling adapters supply delays, list merging, saturation, redaction
and colors. JsonValue provides decoded equality and recursive object merging.
File reads use V's filesystem API. The lexer is adapted from workspacecontent,
including strict UTF-8/string validation. Schemas provide shapes, bounds, required
fields and enum values; schemars naming/documentation layout and foreign schemas
remain boundaries. All original documentation is in source_comments.v.

## Validation

Use scripts/validate_top400_after300_batch3.py with --module projectcontent.
Reports record the unmodified compiler revision, fingerprints, complete-declaration
ownership builds, behavior groups and exact expected ownership diagnostics.
Checks cover recovery, integer boundaries, duplicates, all merge modes, semantic
styles, context variants, redaction, owned transfers, equality, Unicode colors and
schemas. ASan/UBSan uses -gc none; process-wide leak scanning is disabled.
