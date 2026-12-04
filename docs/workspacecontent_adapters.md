# Workspace settings content

`workspacecontent/` translates rank 397, `crates/settings_content/src/workspace.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `ff17532f57d6be3d841c624943e06c09bbe19888`). All 1,224 source lines are production. The inventory maps all 12 handwritten production functions and all 392 production comment tokens. It also records the 12 settings structs, 24 unit enums, and two data enums whose Rust derives supply defaults, cloning, serialization, schema metadata, merging, and variant metadata. The source and translation are GPL-3.0-or-later.

## Behavior and generated declarations

The handwritten methods preserve platform-specific close-window behavior, UTF-8/BOM encoding-button visibility, save-on-close behavior, last-window handling, folder-icon/chevron selection, sort-mode/order conversions, semantic-token switches, folding-range enablement, and document-symbol enablement. In particular, `OnLastWindowClosed.platform_default.is_quit_app()` returns false on every platform, matching the actual source implementation despite its broader comment about platform conventions.

The module-local `generate_types.py` verifies the pinned source blob before regenerating `types.v`, `enum_json.v`, `struct_json.v`, `merge.v`, `schema.v`, and `type_metadata.json`. It preserves every field, canonical serialized enum name, accepted alias, the `experimental.show` status-bar key, and the two custom display-name lists. V enum declaration order places the Rust default variant first where necessary; the explicit variant arrays retain Rust source order. The two data enums expose their original discriminant order through checked `*_from_repr` functions. `SemanticTokens` also exposes the message/documentation/serialization-name metadata supplied by its `EnumMessage` derive.

Run `python3 workspacecontent/generate_types.py` from the repository root with the pinned source under `../zed-source`, then format the generated V files with the current compiler. The generator changes only this module.

## Serialization and fallible options

Each settings struct has strict `*_from_json`, `to_json`, and recursive `merge_from` operations. Struct fields absent from the input remain `none`; optional fields with `none` are omitted during serialization. The command-alias map defaults to empty and is always serialized. The strict path rejects invalid option values, repeated recognized fields, invalid unsigned integers, and zero `max_tabs`. It accepts serde's positional struct arrays and ignores unrecognized fields. Duplicate ignored fields are permitted, while repeated alias-map keys retain the final value.

The `parse_*` convenience functions model the sibling fallible-options parsing context. They accept comments and trailing commas, recover an invalid optional field to `none`, retain valid nested siblings, and report the failing field paths. A recovered result has `status == .failed` and still contains the recovered value. An invalid non-optional command-alias map prevents construction of a value. The external settings-file change detector is responsible for the `unchanged` state; these parse functions process supplied text each time.

Raw JSON spans preserve integer tokens and duplicate names before object decoding. Unsigned fields retain all 64 bits and reject negatives, fractions, exponents, quoted numbers, and overflow. The standard V `json2` parser supplies remaining JSON syntax validation and string decoding; the module supplies field decoding, defaults, enum tagging, duplicate handling, fallible recovery, and merging. Unit enum variants support their string form and serde's externally tagged null-payload form. The autosave and tooltip data variants preserve their required payload shapes.

The local JSON scanner validates UTF-8 before decoding and checks every string
and object key for raw control bytes, the JSON escape alphabet, exactly four
hexadecimal digits per Unicode escape, and correctly paired UTF-16 surrogates.
These checks run before the external decoder sees malformed string tokens.
Escaped NULs, valid surrogate pairs, and ordinary Unicode remain accepted. Three
focused regression groups cover invalid tokens, valid boundary cases, and keys
or nested values that a settings/action decoder might otherwise ignore.

Floating settings use `f32`, including the source's round-to-two-decimal serialization sequence. Non-finite serialized values become JSON null. Pixel, inactive-opacity, and centered-padding inputs are not clamped during deserialization: the source declares schema bounds and applies runtime bounds elsewhere. Tests explicitly preserve values outside those schema ranges.

## Ownership

`WorkspaceSettingsContent`, `CommandAliasTarget`, parse results, strings, arrays, and alias maps own their storage. `IClone` makes independent copies. `merge_from` borrows its input, recursively combines optional nested settings, replaces incoming arrays/strings with independent copies, ignores incoming `none`, and merges aliases by key. Tests mutate incoming and cloned alias maps after merging and verify that the receiving configuration remains independent.

The alias-string and alias-map accessors use explicit apostrophe lifetimes. Their owner types implement `Drop` and clear original owned fields; this also preserves borrow provenance through the current upstream compiler. They do not destroy a clone of a borrowed receiver field. Five negative fixtures reject reuse of moved settings/alias/parse-result owners and references escaping a local owner. Positive tests verify that parsed configurations and their clones remain usable after the JSON input goes out of scope. Positive tests also retain diagnostics while independently cloning recoverable settings and consume a whole parse result before returning its settings from the input scope.

`ParseResult[T]` keeps its optional owning payload private. `has_value()` checks whether recovery produced a value; `clone_value()` borrows the result and returns an independent owned copy; `into_value()` consumes the complete result, transfers the optional payload, and destroys its diagnostics. This avoids a verified current-compiler hazard with a direct partial unwrap such as `value := result.value?`: generated C copied the payload's ownership header while still scheduling destruction through the original result. The accessors retain the original destructor behavior and make the allowed ownership transfer explicit. The moved-result fixture rejects accessing diagnostics after `into_value()`.

## Sibling integration adapters

The module includes typed counterparts for `PixelSetting`, `DelayMs`, `InactiveOpacity`, `CenteredPaddingSettings`, `NonZeroUsize`, `CommandAliasTarget`, dock position/side, indent-guide visibility, scrollbar visibility, and the destination sort enums. These counterparts follow the pinned sibling declarations. `nonzero_usize` enforces the nonzero constraint and the target-width bound; code should construct this adapter through that factory. Rendering, native workspace management, and command dispatch belong to the sibling modules and are not invoked by this settings-content source.

`json_schema(type_name)` renders complete validation shapes for the settings structs, local enums, and typed sibling adapters, including optional/null fields, integer limits, data-enum payloads, and the declared opacity/padding bounds. This is the local boundary for schemars; formatting, documentation placement, schema-definition naming, and integration with the larger settings schema are not byte-for-byte reproductions of schemars output. Runtime parsing independently enforces the source's deserialization rules.

## Validation

The per-module receipt records the actual unmodified V revision and commands. Focused checks compile every production declaration with `-ownership -W -no-skip-unused -gc none`, run 17 behavioral groups, require the expected diagnostic line in all five ownership rejection fixtures, and audit every production function/comment against the pinned blob. The shared batch validator performs the final sanitizer checks and records the combined result.
