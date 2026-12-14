// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import json2

pub fn new_clipboard_string(text string) ClipboardString { return ClipboardString{ text: text } }

pub fn clipboard_string_with_json_metadata[T](value ClipboardString, metadata T) ClipboardString {
	return ClipboardString{ text: value.text, metadata: [json2.encode(metadata)] }
}

pub fn copy_clipboard_string_text(value &ClipboardString) string { return value.text.clone() }

pub fn clipboard_string_into_text(value ClipboardString) string { return value.text }

pub fn clipboard_metadata_json[T](value &ClipboardString) ?T {
	if value.metadata.len > 0 { return json2.decode[T](value.metadata[0]) or { return none } }
	return none
}

pub fn clipboard_string(text string) ClipboardItem {
	return ClipboardItem{ entries: [ClipboardEntry(ClipboardString{ text: text })] }
}

pub fn clipboard_string_with_metadata(text string, metadata string) ClipboardItem {
	return ClipboardItem{ entries: [ClipboardEntry(ClipboardString{ text: text, metadata: [metadata] })] }
}

pub fn clipboard_string_with_json[T](text string, metadata T) ClipboardItem {
	return clipboard_string_with_metadata(text, json2.encode(metadata))
}

pub fn clipboard_image(image &Image) ClipboardItem {
	return ClipboardItem{ entries: [ClipboardEntry(clone_image(image))] }
}

pub fn clipboard_owned_image(image Image) ClipboardItem {
	return ClipboardItem{ entries: [ClipboardEntry(image)] }
}

pub fn clipboard_from_entry(value ClipboardEntry) ClipboardItem {
	return ClipboardItem{ entries: [value] }
}

pub fn clipboard_entry_string(value ClipboardString) ClipboardEntry { return ClipboardEntry(value) }

pub fn clipboard_entry_text(text string) ClipboardEntry {
	return ClipboardEntry(new_clipboard_string(text))
}

pub fn clipboard_entry_image(value Image) ClipboardEntry { return ClipboardEntry(value) }

pub fn clipboard_text(item &ClipboardItem) ?string {
	mut answer := ''
	for entry in item.entries {
		if entry is ClipboardString { answer += entry.text }
	}
	// Empty string entries also permit fallback to external paths, matching source.
	if answer.len == 0 {
		for entry in item.entries {
			if entry is ExternalPaths {
				for path in entry.paths { answer += path }
			}
		}
	}
	if answer.len > 0 { return answer }
	return none
}

// The caller may borrow the public ClipboardItem root directly. Returned
// interior views do not preserve live loans in the pinned compiler, so these
// named read helpers return independent owners instead.
pub fn copy_clipboard_metadata(item &ClipboardItem) ?string {
	if item.entries.len == 1 {
		entry := &item.entries[0]
		if entry is ClipboardString {
			if entry.metadata.len > 0 { return entry.metadata[0].clone() }
		}
	}
	return none
}

pub fn copy_clipboard_entries(item &ClipboardItem) []ClipboardEntry {
	mut entries := []ClipboardEntry{}
	for entry in item.entries { entries << clone_clipboard_entry(&entry) }
	return entries
}

pub fn clipboard_into_entries(item ClipboardItem) []ClipboardEntry { return item.entries }

pub fn clone_clipboard_string(value &ClipboardString) ClipboardString {
	if value.metadata.len > 0 {
		return ClipboardString{ text: value.text.clone(), metadata: value.metadata.clone() }
	}
	return ClipboardString{ text: value.text.clone() }
}

pub fn clone_image(value &Image) Image {
	return Image{ format: value.format, bytes: value.bytes.clone(), id: value.id }
}

pub fn clone_clipboard_entry(entry &ClipboardEntry) ClipboardEntry {
	return match entry {
		ClipboardString { ClipboardEntry(clone_clipboard_string(entry)) }
		Image { ClipboardEntry(clone_image(entry)) }
		ExternalPaths { ClipboardEntry(ExternalPaths{ paths: entry.paths.clone() }) }
	}
}

pub fn clone_clipboard_item(value &ClipboardItem) ClipboardItem {
	mut entries := []ClipboardEntry{}
	for entry in value.entries { entries << clone_clipboard_entry(&entry) }
	return ClipboardItem{ entries: entries }
}

pub fn (value &ClipboardItem) clone() ClipboardItem { return clone_clipboard_item(value) }

pub fn (value &ClipboardString) clone() ClipboardString { return clone_clipboard_string(value) }

pub fn (value &Image) clone() Image { return clone_image(value) }

pub fn (value &Image) image_id() u64 { return value.id }

pub fn (value &Image) image_format() ImageFormat { return value.format }

pub fn copy_image_bytes(value &Image) []u8 { return value.bytes.clone() }

pub fn empty_image() Image { return image_from_bytes(.png, []u8{}) }

pub fn image_from_bytes(format ImageFormat, bytes []u8) Image {
	id := image_bytes_hash(&bytes)
	return Image{ format: format, bytes: bytes, id: id }
}

pub fn hash_image_into(image &Image, mut hasher ImageHasher) { hasher.write_u64(image.id) }

pub interface ImageHasher {
mut:
	write_u64(value u64)
}

pub fn (format ImageFormat) mime_type() string {
	return match format {
		.png { 'image/png' }
		.jpeg { 'image/jpeg' }
		.webp { 'image/webp' }
		.gif { 'image/gif' }
		.svg { 'image/svg+xml' }
		.bmp { 'image/bmp' }
		.tiff { 'image/tiff' }
		.ico { 'image/ico' }
		.pnm { 'image/x-portable-anymap' }
	}
}

pub fn (format ImageFormat) extension() string {
	return match format {
		.png { 'png' }
		.jpeg { 'jpg' }
		.webp { 'webp' }
		.gif { 'gif' }
		.svg { 'svg' }
		.bmp { 'bmp' }
		.tiff { 'tiff' }
		.ico { 'ico' }
		.pnm { 'pnm' }
	}
}

pub fn image_format_from_mime_type(value &string) ?ImageFormat {
	for format in [ImageFormat.png, .jpeg, .webp, .gif, .svg, .bmp, .tiff, .ico, .pnm] {
		if format.mime_type() == *value { return format }
	}
	return image_format_from_mime_alias(value)
}

pub fn image_format_from_mime_alias(value &string) ?ImageFormat {
	return match *value {
		'image/jpg' { ImageFormat.jpeg }
		'image/tif' { ImageFormat.tiff }
		else { none }
	}
}

pub fn cursor_styles() []CursorStyle {
	return [CursorStyle.arrow, .i_beam, .crosshair, .closed_hand, .open_hand, .pointing_hand,
		.resize_left, .resize_right, .resize_left_right, .resize_up, .resize_down, .resize_up_down,
		.resize_up_left_down_right, .resize_up_right_down_left, .resize_column, .resize_row,
		.i_beam_cursor_for_vertical_layout, .operation_not_allowed, .drag_link, .drag_copy,
		.contextual_menu]
}

pub fn cursor_style_name(style CursorStyle) string {
	return match style {
		.arrow { 'Arrow' }
		.i_beam { 'IBeam' }
		.crosshair { 'Crosshair' }
		.closed_hand { 'ClosedHand' }
		.open_hand { 'OpenHand' }
		.pointing_hand { 'PointingHand' }
		.resize_left { 'ResizeLeft' }
		.resize_right { 'ResizeRight' }
		.resize_left_right { 'ResizeLeftRight' }
		.resize_up { 'ResizeUp' }
		.resize_down { 'ResizeDown' }
		.resize_up_down { 'ResizeUpDown' }
		.resize_up_left_down_right { 'ResizeUpLeftDownRight' }
		.resize_up_right_down_left { 'ResizeUpRightDownLeft' }
		.resize_column { 'ResizeColumn' }
		.resize_row { 'ResizeRow' }
		.i_beam_cursor_for_vertical_layout { 'IBeamCursorForVerticalLayout' }
		.operation_not_allowed { 'OperationNotAllowed' }
		.drag_link { 'DragLink' }
		.drag_copy { 'DragCopy' }
		.contextual_menu { 'ContextualMenu' }
	}
}

pub fn cursor_style_to_json(style CursorStyle) string {
	return json2.encode(cursor_style_name(style))
}

pub fn cursor_style_from_json(text &string) !CursorStyle {
	name := json2.decode[string](*text)!
	for style in cursor_styles() { if cursor_style_name(style) == name { return style } }
	return error('unknown CursorStyle variant: ${name}')
}

pub fn cursor_style_json_schema() string {
	mut names := []string{}
	for style in cursor_styles() { names << cursor_style_name(style) }
	return '{"type":"string","enum":${json2.encode(names)}}'
}
