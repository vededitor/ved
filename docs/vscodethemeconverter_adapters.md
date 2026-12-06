# VS Code theme converter

Translates rank 714, `crates/theme_importer/src/vscode/converter.rs`, at Rust
revision `1ee5d079e0c70319134f3579db345be210b808bb`. All seven production
functions and three comment tokens are mapped in `vscodethemeconverter_translation.json`.

`new` takes ownership of its theme, metadata and override map. `convert` consumes
the converter and transfers its name into the result. The three conversion
helpers borrow their receiver; returned strings, optional color fields and
ordered syntax entries own independent storage. `VsCodeTheme.clone()` is an
explicit independent copy for callers retaining their source data.

## External types

The local `VsCodeTheme` adapter represents the external nested VS Code color
model as a map keyed by its Rust field path, for example
`editor_gutter.added_background` and `scrollbar_slider.background`. Missing keys
represent `None`; a present empty string remains `Some("")`. All 17 status and
63 theme color assignments are implemented, including shared border values,
the default hint, inactive-tab and background fallbacks, and the first unscoped
token foreground. Output structs have named optional fields. Theme content,
appearance and style types are local equivalents pending the application's
importer/theme settings binding. The converter is directly callable with these
typed inputs; it does not parse a VS Code theme JSON document itself.

`syntax_adapter.v` supplies the sibling `vscode/syntax.rs` dependency at the
same revision: all 39 syntax tokens, their exact TextMate scope order, weighted
matching, last-match tie breaking and fallback categories. The converter keeps
exact `Many` override matching, permits style-only override matches, skips empty
styles, and records the original warning/info messages through V's logger.
Ordered syntax entry arrays represent Rust's `IndexMap` without losing order.

## Validation

Validated with unmodified V 0.5.3 `d2e47e4`, full revision
`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`:

- Full production shared build with `-ownership -nocache -b c -cc gcc -gc none
  -no-parallel -W -no-skip-unused`.
- Eight behavior tests cover font precedence, absent/empty colors, duplicated
  border mappings, foreground selection, override equality, matching ties,
  fallback ordering and the consuming final conversion.
- `input_move.v.txt` and `converter_move.v.txt` reject the intended second uses
  at line 6 with `use of moved value`.
- The imported `native_positive.v.txt` control compiles and runs, preserving
  cloned source ownership and repeated shared borrows before conversion.

No compiler patches or historical compiler pins were used.
