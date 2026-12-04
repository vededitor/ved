# Editor action declarations

Primary source: `crates/editor/src/actions.rs`, rank 367, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The translation includes both
explicit `Default` bodies, all 310 action declarations (265 unit actions), the
auxiliary enums, and all 361 production comment tokens.

`scripts/generate_editoractions.py` reads the pinned source, verifies its Git
blob, and expands its declarations into typed V records, concrete builders,
and action metadata. The runtime preserves namespace/name overrides, four
deprecated aliases, 309 registered actions, `no_json`/`no_register`, skipped
fields, required fields, documentation and schema descriptors. Native defaults
remain distinct from serde defaults: four derived boolean defaults are false
while their omitted JSON values are true. The two explicit defaults retain
`comment_empty_lines = true` and `always_open_multibuffer = true`.

## External boundaries

- GPUI's dispatch registry consumes `SerializedAction`; concrete typed
  `build_*` functions expose every original action record. Editor event
  handlers live in other source modules and are not implemented here.
- `EditorHandle` is an Arc-retained identity for the missing GPUI `Entity<Editor>`.
  Cloning a clipboard-diff action retains that identity. It is excluded from
  registration and JSON construction, matching the source.
- Task reveal strategy, result location and diagnostic severity/filter types
  mirror the pinned declarations from their dependency modules. The diagnostic
  filter is untagged and attempts a single severity before its range form.
- Schema metadata includes every declared field type, default, skipped and
  required flag. `json_schema()` is a local schema rendering adapter; upstream
  schemars presentation and definition-reference machinery remains an
  integration boundary. Action parsing independently enforces runtime rules.

## JSON and ownership

Rust's `Action::build` receives an already parsed `serde_json::Value`. The raw
JSON convenience adapter therefore keeps the last duplicate object key. It
accepts positional struct arrays, rejects unknown fields where declared, and
accepts unit actions with any valid JSON value. Numbers retain exact tokens:
`u32` and 64-bit `usize` reject fractions, exponents, negative values, strings,
nulls and overflow. Enum names also accept serde's externally tagged unit form.

The local JSON scanner validates UTF-8 before decoding and checks every string
and object key for raw control bytes, the JSON escape alphabet, exactly four
hexadecimal digits per Unicode escape, and correctly paired UTF-16 surrogates.
These checks run before the external decoder sees malformed string tokens.
Escaped NULs, valid surrogate pairs, and ordinary Unicode remain accepted. Three
focused regression groups cover invalid tokens, valid boundary cases, and keys
or nested values that a settings/action decoder might otherwise ignore.

Strings, optional strings, metadata, JSON trees and dispatched messages own
their storage. `IClone` supplies independent copies; editor Arc clones retain
shared entity identity. Input text may be dropped after builders return.
Fixtures check use after moving input, snippet and native editor owners.
Behavior tests cover every unit action and alias, defaults, required/skipped
fields, numeric limits, enums, canonical equality, input lifetimes, native
entity retention and schema presence.

Regenerate with `python3 scripts/generate_editoractions.py ../zed-source`.
Run the batch validator with an explicit current `V_COMPILER` and
`--module editoractions --sanitizers`; it compiles every production declaration
with `-ownership -no-skip-unused` and checks actual negative diagnostic headers.
