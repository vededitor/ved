# Editor settings ownership translation

Source: `crates/editor/src/editor_settings.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 753. The source is
GPL-3.0-or-later. The translation preserves all thirteen settings records,
the unit scrollbar proxy, all seven production function bodies, and all
36 source comment tokens in `source_comments.v` and the source map.

## Values and ownership

`EditorSettings`, `Toolbar`, and `Jupyter` implement `Owned, IClone`, matching
Rust's explicit `Clone` without `Copy`, even when a record contains only
booleans. Rust `Copy` settings records implement `Copy, IClone`. Only the two
records deriving Rust `Default` have zero-valued defaults; the other resolved
settings fields are required. A checked `NonZeroU32` constructor preserves the
minimap width invariant.

`from_settings` borrows the content and explicitly clones the editor input.
Every required Rust unwrap is represented by a failing unwrap. Optional cursor
shape, diagnostic severity, and minimap current-line highlight remain optional.
The Git enable check retains its short circuit, including the case where
`git.enabled` is absent but the scrollbar Git toggle is false. False booleans
and zero delays remain valid values. The vertical margin conversion widens
`f32` to `f64`; imported enum conversions retain all variants, including the
upstream diagnostic `All` to `Hint` mapping.

## Sibling/native boundaries

The local `SettingsContent`, `EditorContent`, `GitContent`, and nested content
records are typed projections of the fields read by this file. Their optional
field shapes and imported enum variants come from the pinned settings-content
source. Parsing, defaults merging, minimum-contrast validation, persistent
settings registration, and native GPUI application storage belong to those
other modules. This module consumes their already resolved content; it does
not fabricate settings defaults or claim to execute native registration.

`App` is an owning adapter for the global `EditorSettings` slot, using an actual
`sync.arc.Arc[EditorSettings]`. `new_app` consumes the settings; `settings['a]`
returns a borrow bound to its owner; concrete `Drop` releases the Arc. Jupyter
and scrollbar queries use the same global slot. Native integration supplies
the resolved content and installs this slot in its application service.

## Verification

The behavior suite covers fully populated settings, nested records, optional
values, disabled Git and default Git flags, short-circuit evaluation, every
enum conversion, minimap copy/override behavior, zero-width rejection, explicit
cloning, Rust-derived defaults, and actual Arc/Weak last-owner cleanup.
Imported fixtures reject use after moving a scalar-only non-Copy toolbar and
returning settings borrowed from an owned local application. A positive
fixture verifies explicit clone and valid Copy use. The batch receipt records
production, behavior, negative, positive, and sanitizer results with exact
compiler and file fingerprints.
