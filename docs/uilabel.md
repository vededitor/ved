# Label component translation

This module translates rank 803, `crates/ui/src/components/label/label.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map includes all 30 production functions, the component implementation after the inline Rust tests, all 116 production comment tokens, and the margin macro boundary.

An owning `Label` stores its shared text in `sync.arc.Arc[string]`. Value-receiver builders and `render` consume it; `set_text` and `style` require exclusive mutable access. `borrow_text` exposes a caller-backed reference with an explicit apostrophe lifetime. The positive and negative fixtures call these public APIs, checking both builder moves and escaping text borrows.

Backtick parsing preserves UTF-8 byte ranges, empty spans, multiple pairs, and the original unmatched-delimiter behavior. Rendering emits background highlight ranges and reference-counted font-family overrides. Single-line labels reproduce the pinned `ui/utils/control_characters.rs` leaf helper: C0 control pictures, the line-feed return arrow, the delete picture and unchanged C1 characters. That helper is included because single-line conversion is observable label behavior.

Direct style refinement updates are implemented locally, including alignment, flex sizing and every margin edge family. The external `gpui::margin_style_methods!` convenience-method expansion is represented by the typed `margin(MarginSides, Length)` method. Calls delegated to the sibling `LabelLike` component are retained as ordered typed operations. A connected renderer must apply those operations and resolve symbolic theme colors; `MissingRenderer` explicitly fails. The translation does not claim native GPUI text layout or rasterization.

The complete component preview retains all five groups and seventeen examples. Behavior checks cover byte ranges, unmatched backticks, control characters, exclusive style mutation, flex and margin settings, operation order, highlighting, previews and missing-adapter errors.

```v
import uilabel

theme := uilabel.Theme{
    buffer_font_family: 'Lilex'
    element_background: 'code_background'
}
rendered := uilabel.new_label('Run `v -ownership`')
    .render_code_spans()
    .render(&theme)
```

Run `scripts/validate_after800_batch1.py --module uilabel --sanitizers` with the current managed compiler; the generated receipt records actual production, behavior, ownership and sanitizer outcomes.
