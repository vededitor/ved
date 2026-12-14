// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpreview

import sync.arc
import ui
import modules.gpui.gpuiappcontext as context
import modules.ui.picker
import modules.editor.inlayhints

pub type Layout = picker.PreviewLayout

// Editor-agnostic interface that a picker uses to drive its preview.
// The renderer returns a real V UI element; the application adapter owns
// buffer loading, window access and scrolling.
pub interface PreviewBackend {
 update(Update,ui.Rect,&context.App)
 render(Layout,&context.App) ui.Element
 // Called after resize so the preview can perform resizing logic like scrolling.
 adjust_to_new_size(ui.Rect,&context.App)
 // Empty the preview and show a placeholder message.
 clear(&context.App)
}

// The preview window of a picker.
pub struct Preview {
 content arc.Arc[PreviewBackend] @[required]
pub mut:
 layout Layout
}
pub fn new(content arc.Arc[PreviewBackend]) Preview { return Preview{content:content,layout:.hidden} }
pub fn (p &Preview) update(update Update,window ui.Rect,cx &context.App) { p.content.get().update(update,window,cx) }
pub fn (p &Preview) render(cx &context.App) ui.Element { return p.content.get().render(p.layout,cx) }
pub fn (p &Preview) adjust_to_new_size(window ui.Rect,cx &context.App) { p.content.get().adjust_to_new_size(window,cx) }
pub fn (p &Preview) clear(cx &context.App) { p.content.get().clear(cx) }

pub struct PathSource {
pub:
 abs_path string
}
pub struct BufferSource implements Owned {
pub:
 buffer context.Entity @[required]
}
// Project symbol adapter. The project owns the symbol's complete metadata.
pub struct SymbolSource implements IClone {
pub:
 symbol_id u64
 name string
}
pub struct HighlightSpan {
pub:
 start int
 end int
}
pub struct HighlightedText implements IClone {
pub:
 text string
 highlights []HighlightSpan
}
pub struct MessageSource {
pub:
 message HighlightedText
}

// Identifies what a preview should show.
// Path: absolute path, opened by the preview (e.g. file finder).
// Buffer: existing matched buffer, supplied directly (e.g. text picker).
// Symbol: preview opens the project symbol and derives its highlight once
// the buffer loads; callers need not supply a MatchLocation.
// Message: show centered highlighted text when no buffer can be previewed,
// e.g. the "create new file" entry; portions such as paths can be emphasized.
pub type PreviewSource = PathSource | BufferSource | SymbolSource | MessageSource

pub struct MatchLocation {
pub:
 // The location of the match (for highlighting).
 anchor_range inlayhints.AnchorRange
 // The location of the match as an offset (for scrolling).
 range HighlightSpan
}

// An update for the preview window of a picker.
pub struct Update implements Owned {
pub:
 // Where to source the buffer to preview.
 source PreviewSource
 // The location to highlight and scroll to, if any.
 match_location ?MatchLocation
}
// Preview the buffer at abs_path without highlighting anything.
pub fn from_path(abs_path string) Update { return Update{source:PathSource{abs_path:abs_path}} }
// Show a centered message instead of a buffer. HighlightedText lets
// parts such as a file path be emphasized.
pub fn message(text HighlightedText) Update { return Update{source:MessageSource{message:text}} }
// Preview buffer, highlighting and scrolling to highlight.
pub fn from_buffer(buffer context.Entity,highlight MatchLocation) Update {
 return Update{source:BufferSource{buffer:buffer},match_location:highlight}
}
// Preview the buffer for symbol. The buffer is opened and the highlight
// derived by the preview once the buffer loads.
pub fn from_symbol(symbol SymbolSource) Update { return Update{source:symbol} }
