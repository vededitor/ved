// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpreview

pub enum ElementKind {
	empty
	div
	vertical
	styled_text
	editor
}

pub enum Style {
	size_full
	rounded_t_md
	rounded_b_md
	flex_one
	overflow_hidden
	relative
	absolute
	inset_zero
	occlude
	items_center
	justify_center
	font_ui
	text_ui
	muted
}

pub struct PreviewElement implements IClone {
pub:
	kind       ElementKind
	styles     []Style
	children   []PreviewElement
	id         string
	text       string
	highlights []HighlightSpan
	editors    []Handle
}

pub fn (preview &EditorPreviewHandle) render(layout PreviewLayout) PreviewElement {
	return match layout {
		.below { preview.render_preview_below() }
		.right { preview.render_preview_right() }
		.hidden { PreviewElement{ kind: .empty } }
	}
}

pub fn (preview &EditorPreviewHandle) render_preview_right() PreviewElement {
	return PreviewElement{ kind: .vertical, styles: [.size_full, .rounded_t_md, .rounded_b_md], children: [preview.render_message_or_editor()] }
}

pub fn (preview &EditorPreviewHandle) render_preview_below() PreviewElement {
	return PreviewElement{ kind: .vertical, styles: [.size_full, .rounded_b_md], children: [preview.render_message_or_editor()] }
}

pub fn (preview &EditorPreviewHandle) render_message_or_editor() PreviewElement {
	state := preview.state.get()
	if state.has_message { return preview.render_message(&state.message) }
	return PreviewElement{ kind: .div, styles: [.flex_one, .overflow_hidden], children: [preview.occluded_editor()] }
}

pub fn (preview &EditorPreviewHandle) render_message(message &HighlightedText) PreviewElement {
	return message_element(message)
}

pub fn message_element(message &HighlightedText) PreviewElement {
	// `with_highlights` inherits the container's text style (set below),
	// while keeping the message's own highlights (e.g. the file path in
	// the file finder's "Create new file" entry).
	content := PreviewElement{ kind: .styled_text, text: message.text.clone(), highlights: message.highlights.clone() }
	return PreviewElement{
		kind:     .vertical
		styles:   [.size_full, .items_center, .justify_center, .font_ui, .text_ui, .muted]
		children: [content]
	}
}

pub fn (preview &EditorPreviewHandle) occluded_editor() PreviewElement {
	return PreviewElement{
		kind:     .div
		styles:   [.relative, .size_full]
		children: [
			PreviewElement{ kind: .editor, editors: [preview.state.get().preview_editor.clone()] },
			PreviewElement{
				kind:   .div
				id:     'picker-preview-editor'
				styles: [
					.absolute,
					.inset_zero,
					.occlude,
				]
			},
		]
	}
}
