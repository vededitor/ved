# Editor settings content

Source: `crates/settings_content/src/editor.rs`, rank 418, Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port includes all 14 source-defined production methods, 11 settings structs
with all 95 optional fields, every enum variant, the three numeric wrappers,
padding constants, and all 420 comment tokens. Field documentation is retained
alongside fields; remaining type/variant documentation is in `source_comments.v`.
The generator expands declarations and derive contracts from the hash-checked
source. It does not replace the explicitly translated method bodies.

Rust's `Copy` enums and numeric wrappers remain scalar values. Settings structs
implement `Owned, IClone` even when their current fields happen to be scalar,
matching Rust's `Clone` without `Copy`. Accessors/serialization borrow values;
merging borrows the incoming settings and deep-clones stored maps and nested
settings when both sides must retain independent ownership. A negative fixture
checks use after moving an actual `EditorSettingsContent`; its positive control
uses an explicit clone and reads both resulting owners.

The serde, strum, MergeFrom, and fallible-options derive contracts are expanded
into typed V functions: snake-case names, cmd/ctrl aliases, ordered variant/name
enumeration, defaults, optional-field omission, nested field merging, and string
map key replacement. Strict JSON rejects duplicate known fields and type/range
errors; `parse_*` additionally accepts JSON comments/trailing commas and returns
individual field errors while preserving valid siblings. The source's documented
numeric ranges are schema constraints. Its `From<f32>` implementations do not
clamp; the port preserves that distinction.

`DelayMs`, diagnostic severity, scrollbar visibility, pixel values, and nonzero
u32 values are concrete scalar sibling contracts. The module needs no native
editor, GUI, filesystem, or asynchronous services. The local JSON span helpers
reuse the already translated strict parser logic without modifying earlier
ranked modules. The two-decimal helper follows the sibling serializer's f32
rounding followed by f64 output. These settings describe configuration; applying
them to a running editor remains the responsibility of the editor modules.

The source contains documentation/default discrepancies: for example,
`DiffViewStyle` documents unified in one location but derives the split default.
The comments and the actual derived default are both preserved. Schemas expose
the complete field and variant domains and the explicit range restrictions.
