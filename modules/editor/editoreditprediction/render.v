// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/edit_prediction.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Native GPUI layout and painting are explicit borrowed adapter calls. Every
// returned/deferred tree owns its text and children; no retained editor loan is
// hidden inside the plan.
module editoreditprediction

import encoding.utf8
import sync.arc

pub struct PixelPoint implements Copy {
pub:
	x f64
	y f64
}

pub struct PixelSize implements Copy {
pub:
	width  f64
	height f64
}

pub struct PixelBounds implements Copy {
pub:
	origin PixelPoint
	size   PixelSize
}

pub struct Hsla implements Copy {
pub:
	h f64
	s f64
	l f64
	a f64 = 1.0
}

pub enum RenderColorKind {
	unset
	literal
	normal
	muted
	accent
	error
}

pub struct RenderColor implements Copy {
pub:
	kind  RenderColorKind
	value Hsla
}

pub enum RenderLengthUnit {
	unset
	pixels
	rems
}

pub struct RenderLength implements Copy {
pub:
	unit  RenderLengthUnit
	value f64
}

pub struct RenderEdges implements Copy {
pub mut:
	top    RenderLength
	right  RenderLength
	bottom RenderLength
	left   RenderLength
}

pub struct RenderCorners implements Copy {
pub mut:
	top_left     RenderLength
	top_right    RenderLength
	bottom_right RenderLength
	bottom_left  RenderLength
}

pub enum RenderAlign {
	automatic
	start
	end
	between
}

pub enum RenderOverflow {
	visible
	hidden
}

pub enum RenderFont {
	inherited
	buffer
}

pub enum RenderTextSize {
	inherited
	small
	xsmall
}

pub enum RenderIconSize {
	inherited
	small
	xsmall
}

pub enum RenderButtonSize {
	inherited
	compact
}

pub enum RenderLineHeight {
	inherited
	ui_label
}

pub enum RenderShadowKind {
	none
	extra_small
	custom
}

pub struct RenderShadow implements Copy {
pub:
	kind  RenderShadowKind
	x     f64
	y     f64
	blur  f64
	color Hsla
}

pub struct RenderAnimation implements Copy {
pub:
	enabled         bool
	seconds         f64
	repeat          bool
	minimum_opacity f64
	maximum_opacity f64
}

// Named fields retain all source-local layout/style choices, including explicit
// zero-radius overrides. The adapter resolves rems using the native UI scale.
pub struct RenderStyle implements Copy {
pub mut:
	width          RenderLength
	height         RenderLength
	min_width      RenderLength
	max_width      RenderLength
	min_height     RenderLength
	padding        RenderEdges
	margin         RenderEdges
	border         RenderEdges
	radius         RenderCorners
	gap            RenderLength
	background     RenderColor
	border_color   RenderColor
	color          RenderColor
	items          RenderAlign
	justify        RenderAlign
	overflow_x     RenderOverflow
	overflow_y     RenderOverflow
	font           RenderFont
	text_size      RenderTextSize
	icon_size      RenderIconSize
	button_size    RenderButtonSize
	line_height    RenderLineHeight
	shadow         RenderShadow
	elevation      int
	flex_1         bool
	full_width     bool
	full_height    bool
	shrink_0       bool
	strikethrough  bool
	cursor_default bool
	opacity        f64 = 1.0
}

pub enum RenderKind {
	row
	column
	div
	label
	icon
	key
	styled_text
	modifiers
	tooltip
	button
}

pub enum RenderTooltip {
	none
	missing_accept_keybinding
}

pub enum RenderActionKind {
	none
	open_keymap_file
	open_url
}

pub enum RenderPlatform {
	mac
	other
}

pub struct RenderAction implements IClone {
pub:
	kind RenderActionKind
	url  string
}

pub struct RenderNode implements Owned, IClone {
pub mut:
	kind              RenderKind
	id                string
	text              string
	icon              string
	font_name         string
	text_style        RenderTextStyle
	style             RenderStyle
	highlighted       HighlightedText
	children          []RenderNode
	tooltip           RenderTooltip
	action            RenderAction
	modifiers         Modifiers
	platform          RenderPlatform
	compact_modifiers bool
	animation         RenderAnimation
	animation_id      string
	debug_selector    string
}

pub struct RenderedPopover implements Owned {
pub:
	element RenderNode
	origin  PixelPoint
}

pub struct ProviderIcons implements IClone {
pub:
	base  string
	up    string
	down  string
	error string
}

pub struct RenderTheme implements IClone {
pub:
	text_color        string
	text_style_id     u64
	text_accent       Hsla
	editor_background Hsla
	border            Hsla
	error             Hsla
	error_background  Hsla
}

pub struct RenderTextStyle implements IClone {
pub:
	buffer_font   string
	style_id      u64
	native_owners []arc.Arc[NativeResource]
}

// A native shaped-line handle is a scalar borrowed synchronously by RenderHost.
// It is never captured by a returned RenderNode.
pub struct RenderLine implements Copy {
pub:
	id    u64
	width f64
}

// The EditorSnapshot supplied for this render can differ from the editor's
// current live buffer. Geometry and diff highlighting use this same snapshot.
pub struct RenderDisplaySnapshot implements IClone {
pub:
	native_id       u64
	native_owners   []arc.Arc[NativeResource]
	buffer_snapshot MultiBufferSnapshot
}

pub struct RenderContext implements IClone {
pub:
	display_snapshot      RenderDisplaySnapshot
	text_bounds           PixelBounds
	content_origin        PixelPoint
	right_margin          f64
	visible_rows          RowRange
	scroll_top            f64
	scroll_bottom         f64
	line_layouts          []RenderLine
	line_height           f64
	scroll_position       PixelPoint
	scroll_pixel_position PixelPoint
	newest_selection_head ?Point
	editor_width          f64
	viewport_size         PixelSize
	style                 RenderTextStyle
	theme                 RenderTheme
	platform              RenderPlatform
	modifiers             Modifiers
}

// Only operations implemented in GPUI, display_map, the theme system, and the
// provider interface cross this boundary. Prediction/UI decisions remain below.
pub interface RenderHost {
	provider_icons(provider &Provider) ProviderIcons
	provider_refreshing(provider &Provider) bool
	file_name(snapshot &BufferSnapshot) string
	anchor_display_point(snapshot &RenderDisplaySnapshot, anchor Anchor) Point
	line_len(snapshot &RenderDisplaySnapshot, row int) int
	display_to_pixel_point(editor &Editor, snapshot &RenderDisplaySnapshot, point Point) ?PixelPoint
	longest_row_in_range(snapshot &RenderDisplaySnapshot, rows RowRange) int
	layout_line_width(snapshot &RenderDisplaySnapshot, row int, style &RenderTextStyle, editor_width f64) f64
	x_for_index(line &RenderLine, index int) f64
	layout_min(element &RenderNode) PixelSize
	blend(background Hsla, overlay Hsla) Hsla
	capitalize_key(key &string) string
mut:
	prepaint(element &RenderNode, origin PixelPoint)
	defer_draw(element RenderNode, origin PixelPoint, layer int, mask PixelBounds)
	dispatch_action(action &RenderAction)
}

fn pixel(value f64) RenderLength { return RenderLength{ unit: .pixels, value: value } }

fn rem(value f64) RenderLength { return RenderLength{ unit: .rems, value: value } }

fn literal_color(value Hsla) RenderColor { return RenderColor{ kind: .literal, value: value } }

fn color(kind RenderColorKind) RenderColor { return RenderColor{ kind: kind } }

fn all_edges(value RenderLength) RenderEdges {
	return RenderEdges{ top: value, right: value, bottom: value, left: value }
}

fn all_corners(value RenderLength) RenderCorners {
	return RenderCorners{ top_left: value, top_right: value, bottom_right: value, bottom_left: value }
}

fn fmin(a f64, b f64) f64 { return if a < b { a } else { b } }

fn fmax(a f64, b f64) f64 { return if a > b { a } else { b } }

fn within(rows RowRange, row int) bool { return row >= rows.start && row < rows.end }

fn row() RenderNode { return RenderNode{ kind: .row } }

fn column() RenderNode { return RenderNode{ kind: .column } }

fn div() RenderNode { return RenderNode{ kind: .div } }

fn label(text string) RenderNode { return RenderNode{ kind: .label, text: text } }

fn icon(name string) RenderNode { return RenderNode{ kind: .icon, icon: name } }

fn (mut node RenderNode) add(child RenderNode) { node.children << child }

fn text_node(text HighlightedText, style &RenderTextStyle) RenderNode {
	return RenderNode{ kind: .styled_text, highlighted: text, text_style: style.clone() }
}

pub fn dispatch_render_action(action &RenderAction, mut renderer RenderHost) {
	if action.kind != .none { renderer.dispatch_action(action) }
}

// Rust L2359: edit_prediction_line_popover_bg_color.
pub fn edit_prediction_line_popover_bg_color(theme &RenderTheme, renderer &RenderHost) Hsla {
	accent := Hsla{ ...theme.text_accent, a: theme.text_accent.a * 0.1 }
	return renderer.blend(theme.editor_background, accent)
}

// Rust L2365: edit_prediction_callout_popover_border_color.
pub fn edit_prediction_callout_popover_border_color(theme &RenderTheme, renderer &RenderHost) Hsla {
	accent := Hsla{ ...theme.text_accent, a: theme.text_accent.a * 0.6 }
	return renderer.blend(theme.editor_background, accent)
}

// Rust L2371: get_prediction_provider_icons. Defaults match the external
// EditPredictionIconSet::new(IconName::ZedPredict) constructor.
pub fn (editor &Editor) get_prediction_provider_icons(renderer &RenderHost) ProviderIcons {
	if editor.providers.len > 0 { return renderer.provider_icons(editor.providers[0].get()) }
	return ProviderIcons{ base: 'ZedPredict', up: 'ZedPredictUp', down: 'ZedPredictDown', error: 'ZedPredictError' }
}

// Rust L1211.
pub fn (editor &Editor) edit_prediction_cursor_popover_height() f64 { return 30.0 }

// Rust L1229: the nested pending_completion_container helper.
fn pending_completion_container(base_icon string) RenderNode {
	mut result := row()
	result.style.full_height = true
	result.style.flex_1 = true
	result.style.gap = rem(0.5)
	result.add(icon(base_icon))
	return result
}

// Rust L2150: render_edit_prediction_inline_keystroke.
pub fn (editor &Editor) render_edit_prediction_inline_keystroke(keystroke &Keystroke, modifiers_color RenderColorKind, context &RenderContext, renderer &RenderHost) RenderNode {
	mut result := row()
	result.style.padding.left = rem(0.125)
	result.style.padding.right = rem(0.125)
	result.style.font = .buffer
	result.font_name = context.style.buffer_font.clone()
	result.text_style = context.style.clone()
	result.style.text_size = .xsmall
	if context.platform == .mac { result.style.gap = rem(0.125) }
	mut modifiers_row := row()
	modifiers_row.add(RenderNode{ kind: .modifiers, modifiers: keystroke.modifiers, platform: context.platform, compact_modifiers: true, style: RenderStyle{ color: color(modifiers_color), icon_size: .xsmall } })
	result.add(modifiers_row)
	if context.platform == .mac {
		result.add(label(keystroke.key.clone()))
	} else {
		result.add(RenderNode{ kind: .key, text: renderer.capitalize_key(&keystroke.key), style: RenderStyle{ color: color(.normal), icon_size: .xsmall } })
	}
	return result
}

// Rust L2186: render_edit_prediction_popover_keystroke.
pub fn (editor &Editor) render_edit_prediction_popover_keystroke(keystroke &Keystroke, key_color RenderColorKind, context &RenderContext, renderer &RenderHost) RenderNode {
	if keystroke.modifiers.modified() {
		mut result := row()
		result.style.font = .buffer
		result.font_name = context.style.buffer_font.clone()
		result.text_style = context.style.clone()
		if context.platform == .mac { result.style.gap = rem(0.25) }
		mut modifiers_row := row()
		modifiers_row.add(RenderNode{ kind: .modifiers, modifiers: keystroke.modifiers, platform: context.platform, style: RenderStyle{ color: color(key_color) } })
		result.add(modifiers_row)
		return result
	}
	return RenderNode{ kind: .key, text: renderer.capitalize_key(&keystroke.key), style: RenderStyle{ color: color(key_color), icon_size: .xsmall } }
}

// Rust L2217: render_edit_prediction_keybind.
pub fn (editor &Editor) render_edit_prediction_keybind(context &RenderContext, host &Host, renderer &RenderHost) ?RenderNode {
	display := editor.edit_prediction_keybind_display(.inline, host)
	if display.displayed_keystroke.len == 0 { return none }
	keystroke := &display.displayed_keystroke[0]
	modifiers_color := if keystroke.modifiers == context.modifiers {
		RenderColorKind.accent
	} else {
		RenderColorKind.muted
	}
	return editor.render_edit_prediction_inline_keystroke(keystroke, modifiers_color, context, renderer)
}

// Rust L2235: render_edit_prediction_line_popover.
pub fn (editor &Editor) render_edit_prediction_line_popover(text string, extra_icon ?string, context &RenderContext, host &Host, renderer &RenderHost) RenderNode {
	keybind := editor.render_edit_prediction_keybind(context, host, renderer)
	has_keybind := keybind != none
	icons := editor.get_prediction_provider_icons(renderer)
	mut result := row()
	result.id = 'ep-line-popover'
	result.style.padding.top = rem(0.125)
	result.style.padding.bottom = rem(0.125)
	result.style.padding.left = rem(0.25)
	result.style.padding.right = pixel(if extra_icon != none { 4.0 } else { 8.0 })
	result.style.gap = rem(0.25)
	result.style.radius = all_corners(rem(0.375))
	result.style.border = all_edges(pixel(1.0))
	result.style.background = literal_color(edit_prediction_line_popover_bg_color(&context.theme, renderer))
	result.style.border_color = literal_color(edit_prediction_callout_popover_border_color(&context.theme, renderer))
	result.style.shadow = RenderShadow{ kind: .extra_small }
	if !has_keybind {
		apply_missing_keybind_style(mut result, &context.theme)
		result.style.padding.left = rem(0.5)
		mut error_icon := icon(icons.error.clone())
		error_icon.style.color = color(.error)
		result.add(error_icon)
	}
	if key := keybind { result.add(key) }
	mut text_label := label(text)
	text_label.style.text_size = .small
	if !has_keybind {
		text_label.style.color = literal_color(context.theme.error)
		text_label.style.strikethrough = true
	}
	result.add(text_label)
	if !has_keybind { result.add(missing_info_icon(&context.theme)) }
	if name := extra_icon {
		mut extra := div()
		extra.style.margin.top = pixel(1.5)
		mut arrow := icon(name)
		arrow.style.icon_size = .small
		extra.add(arrow)
		result.add(extra)
	}
	return result
}

fn apply_missing_keybind_style(mut node RenderNode, theme &RenderTheme) {
	node.style.background = literal_color(theme.error_background)
	node.style.border_color = literal_color(Hsla{ ...theme.error, a: theme.error.a * 0.6 })
	node.style.cursor_default = true
	node.tooltip = .missing_accept_keybinding
}

fn missing_info_icon(theme &RenderTheme) RenderNode {
	mut info_row := row()
	info_row.style.margin.left = rem(0.25)
	mut info := icon('Info')
	info.style.icon_size = .small
	info.style.color = literal_color(theme.error)
	info_row.add(info)
	return info_row
}

// Rust L2297: render_edit_prediction_jump_outside_popover.
pub fn (editor &Editor) render_edit_prediction_jump_outside_popover(snapshot &BufferSnapshot, context &RenderContext, host &Host, renderer &RenderHost) RenderNode {
	keybind := editor.render_edit_prediction_keybind(context, host, renderer)
	has_keybind := keybind != none
	icons := editor.get_prediction_provider_icons(renderer)
	mut result := row()
	result.id = 'ep-jump-outside-popover'
	result.style.padding.top = rem(0.25)
	result.style.padding.bottom = rem(0.25)
	result.style.padding.left = rem(0.5)
	result.style.padding.right = rem(0.5)
	result.style.gap = rem(0.25)
	result.style.radius = all_corners(rem(0.375))
	result.style.border = all_edges(pixel(1.0))
	result.style.background = literal_color(edit_prediction_line_popover_bg_color(&context.theme, renderer))
	result.style.border_color = literal_color(edit_prediction_callout_popover_border_color(&context.theme, renderer))
	result.style.shadow = RenderShadow{ kind: .extra_small }
	if !has_keybind {
		apply_missing_keybind_style(mut result, &context.theme)
		mut error_icon := icon(icons.error.clone())
		error_icon.style.color = color(.error)
		result.add(error_icon)
	}
	if key := keybind { result.add(key) }
	mut filename := label(prediction_file_name(snapshot, renderer))
	filename.style.text_size = .small
	filename.style.font = .buffer
	filename.font_name = context.style.buffer_font.clone()
	filename.text_style = context.style.clone()
	if !has_keybind {
		filename.style.color = literal_color(context.theme.error)
		filename.style.strikethrough = true
	}
	result.add(filename)
	if !has_keybind { result.add(missing_info_icon(&context.theme)) }
	mut arrow_container := div()
	arrow_container.style.margin.top = pixel(1.5)
	mut arrow := icon('ArrowUpRight')
	arrow.style.icon_size = .small
	arrow_container.add(arrow)
	result.add(arrow_container)
	return result
}

fn prediction_file_name(snapshot &BufferSnapshot, renderer &RenderHost) string {
	if !snapshot.has_file { return 'untitled' }
	return renderer.file_name(snapshot)
}

// Rust L2528: MissingEditPredictionKeybindingTooltip::render. The two actions
// have no captured editor reference and can be dispatched from a retained tree.
pub fn render_missing_edit_prediction_keybinding_tooltip() RenderNode {
	mut result := RenderNode{ kind: .tooltip }
	result.style.shrink_0 = true
	result.style.max_width = rem(20.0)
	result.style.min_height = rem(124.0 / 16.0)
	result.style.justify = .between
	mut instructions := column()
	instructions.style.flex_1 = true
	instructions.style.text_size = .small
	instructions.add(label('Conflict with Accept Keybinding'))
	instructions.add(label('Your keymap currently overrides the default accept keybinding. To continue, assign one keybinding for the `editor::AcceptEditPrediction` action.'))
	result.add(instructions)
	mut actions := row()
	actions.style.padding.bottom = rem(0.25)
	actions.style.gap = rem(0.25)
	actions.style.items = .end
	actions.style.full_width = true
	actions.add(RenderNode{ kind: .button, id: 'open-keymap', text: 'Assign Keybinding', style: RenderStyle{ button_size: .compact }, action: RenderAction{ kind: .open_keymap_file } })
	actions.add(RenderNode{ kind: .button, id: 'see-docs', text: 'See Docs', style: RenderStyle{ button_size: .compact }, action: RenderAction{ kind: .open_url, url: 'https://zed.dev/docs/completions#edit-predictions-missing-keybinding' } })
	result.add(actions)
	return result
}

// Rust L2559: edit_prediction_fallback_text.
// BEGIN editor_edit_prediction adapted L2560
// Fallback for providers that don't provide edit_preview (like Copilot)
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L2561
// Just show the raw edit text with basic styling
// END editor_edit_prediction adapted
pub fn edit_prediction_fallback_text(edits &[]Edit, theme &RenderTheme) HighlightedText {
	// Fallback for providers that do not provide edit_preview (like Copilot).
	// Show the raw edit text with basic styling.
	mut text := ''
	mut highlights := []HighlightSpan{}
	for edit in edits {
		start_offset := text.len
		text += *edit.text.get()
		end_offset := text.len
		if start_offset < end_offset {
			highlights << HighlightSpan{ start: start_offset, end: end_offset, style_id: theme.text_style_id, style: HighlightStyle{ color: theme.text_color.clone(), has_color: true } }
		}
	}
	return HighlightedText{ text: text, highlights: highlights }
}

// Rust L2586: all_edits_insertions_or_deletions.
pub fn all_edits_insertions_or_deletions(edits &[]Edit, snapshot &MultiBufferSnapshot, host &Host) bool {
	mut all_insertions := true
	mut all_deletions := true
	for edit in edits {
		range_is_empty := host.anchor_offset(snapshot, edit.range.start) >= host.anchor_offset(snapshot, edit.range.end)
		text_is_empty := edit.text.get().len == 0
		if range_is_empty != text_is_empty {
			if range_is_empty { all_deletions = false } else { all_insertions = false }
		} else {
			return false
		}
		if !all_insertions && !all_deletions { return false }
	}
	return all_insertions || all_deletions
}

// Rust L1080: dispatch to the appropriate popover without consuming Editor.
pub fn (editor &Editor) render_edit_prediction_popover(context &RenderContext, host &Host, mut renderer RenderHost) ?RenderedPopover {
	if editor.minimap || editor.active.len == 0 { return none }
	if editor.edit_prediction_visible_in_cursor_popover(true) { return none }
	prediction := &editor.active[0].completion
	match prediction.kind {
		.move_within {
			target := renderer.anchor_display_point(&context.display_snapshot, prediction.target)
			if editor.edit_prediction_requires_modifier() {
				if !editor.edit_prediction_preview_is_active() { return none }
				return editor.render_edit_prediction_modifier_jump_popover(target, context, host, mut renderer)
			}
			return editor.render_edit_prediction_eager_jump_popover(target, context, host, mut renderer)
		}
		.move_outside {
			element := editor.render_edit_prediction_jump_outside_popover(&prediction.snapshot, context, host, renderer)
			size := renderer.layout_min(&element)
			origin := PixelPoint{ x: context.text_bounds.origin.x + context.text_bounds.size.width - size.width - 30.0, y: context.text_bounds.origin.y + 16.0 }
			renderer.prepaint(&element, origin)
			return RenderedPopover{ element: element, origin: origin }
		}
		.edit {
			match prediction.display_mode {
				.inline { return none }
				.tab_accept {
					if prediction.edits.len == 0 { return none }
					target := renderer.anchor_display_point(&context.display_snapshot, prediction.edits[0].range.end)
					return editor.render_edit_prediction_end_of_line_popover('Accept', target, context, host, mut renderer)
				}
				.diff_popover {
					return editor.render_edit_prediction_diff_popover(prediction, context, host, mut renderer)
				}
			}
		}
	}
}

// Rust L1215: render_edit_prediction_cursor_popover.
// BEGIN editor_edit_prediction adapted L1267
// TODO [zeta2] custom icon for external jump?
// END editor_edit_prediction adapted
pub fn (editor &Editor) render_edit_prediction_cursor_popover(min_width f64, max_width f64, cursor_point Point, context &RenderContext, host &Host, renderer &RenderHost) ?RenderNode {
	if editor.providers.len == 0 { return none }
	icons := editor.get_prediction_provider_icons(renderer)
	is_refreshing := renderer.provider_refreshing(editor.providers[0].get())
	if editor.active.len > 0 && !(editor.menu_visible && editor.menu_kind == .completions) {
		return editor.render_compact_cursor_popover(&editor.active[0], cursor_point, &icons, context, host, renderer)
	}
	mut completion := row()
	if editor.active.len > 0 {
		completion = editor.render_edit_prediction_cursor_popover_preview(&editor.active[0], cursor_point, context, host, renderer) or { return none }
	} else if is_refreshing && editor.stale.len > 0 {
		completion = editor.render_edit_prediction_cursor_popover_preview(&editor.stale[0], cursor_point, context, host, renderer) or { return none }
	} else {
		completion = pending_completion_container(icons.base.clone())
		mut pending_label := label('...')
		pending_label.style.text_size = .small
		completion.add(pending_label)
	}
	if is_refreshing || editor.active.len == 0 {
		completion.animation_id = 'loading-completion'
		completion.animation = RenderAnimation{ enabled: true, seconds: 2.0, repeat: true, minimum_opacity: 0.4, maximum_opacity: 0.8 }
	}
	has_completion := editor.active.len > 0
	display := editor.edit_prediction_keybind_display(.cursor_popover_expanded, host)
	mut result := row()
	result.style.min_width = pixel(min_width)
	result.style.max_width = pixel(max_width)
	result.style.flex_1 = true
	result.style.elevation = 2
	result.style.border_color = literal_color(context.theme.border)
	mut body := div()
	body.style.flex_1 = true
	body.style.padding.top = rem(0.25)
	body.style.padding.bottom = rem(0.25)
	body.style.padding.left = rem(0.5)
	body.style.padding.right = rem(0.5)
	body.style.overflow_x = .hidden
	body.style.overflow_y = .hidden
	body.add(completion)
	result.add(body)
	if display.displayed_keystroke.len > 0 {
		key_color := if has_completion { RenderColorKind.normal } else { RenderColorKind.muted }
		mut keycell := cursor_keycell(context, renderer)
		keycell.style.full_height = true
		keycell.style.radius.top_right = rem(0.5)
		keycell.style.radius.bottom_right = rem(0.5)
		keycell.add(editor.render_edit_prediction_popover_keystroke(&display.displayed_keystroke[0], key_color, context, renderer))
		if display.action == .preview { keycell.add(label('Preview')) }
		keycell.style.opacity = if has_completion { 1.0 } else { 0.4 }
		result.add(keycell)
	}
	return result
}

fn cursor_keycell(context &RenderContext, renderer &RenderHost) RenderNode {
	mut result := row()
	result.style.gap = rem(0.25)
	result.style.padding.top = rem(0.25)
	result.style.padding.bottom = rem(0.25)
	result.style.padding.left = rem(0.5)
	result.style.padding.right = rem(0.5)
	result.style.border.left = pixel(1.0)
	result.style.border_color = literal_color(context.theme.border)
	result.style.background = literal_color(edit_prediction_line_popover_bg_color(&context.theme, renderer))
	return result
}

fn (editor &Editor) render_compact_cursor_popover(prediction &PredictionState, cursor_point Point, icons &ProviderIcons, context &RenderContext, host &Host, renderer &RenderHost) RenderNode {
	display := editor.edit_prediction_keybind_display(.cursor_popover_compact, host)
	mut result := row()
	result.style.elevation = 2
	result.style.border = all_edges(pixel(1.0))
	result.style.border_color = literal_color(if display.missing_accept_keystroke {
		context.theme.error
	} else {
		context.theme.border
	})
	result.style.radius = all_corners(pixel(6.0))
	result.style.radius.top_left = pixel(0.0)
	result.style.overflow_x = .hidden
	result.style.overflow_y = .hidden
	mut iconcell := div()
	iconcell.style.padding.left = rem(0.375)
	iconcell.style.padding.right = rem(0.375)
	match prediction.completion.kind {
		.move_within {
			target := host.buffer_anchor_point(&prediction.completion.snapshot, prediction.completion.target)
			iconcell.add(icon(if target.row > cursor_point.row {
				icons.down.clone()
			} else {
				icons.up.clone()
			}))
		}
		.move_outside {
			// TODO [zeta2] custom icon for external jump?
			iconcell.add(icon(icons.base.clone()))
		}
		.edit { iconcell.add(icon(icons.base.clone())) }
	}
	result.add(iconcell)
	mut keycell := cursor_keycell(context, renderer)
	keycell.id = 'edit_prediction_cursor_popover_keybind'
	keycell.style.radius.top_right = pixel(5.0)
	keycell.style.radius.bottom_right = pixel(5.0)
	if display.show_hold_label {
		mut hold := label('Hold')
		hold.style.text_size = .small
		hold.style.strikethrough = display.missing_accept_keystroke
		hold.style.line_height = .ui_label
		keycell.add(hold)
	}
	if display.missing_accept_keystroke {
		apply_missing_keybind_style(mut keycell, &context.theme)
		mut info := icon('Info')
		info.style.color = color(.error)
		keycell.add(info)
	}
	if display.displayed_keystroke.len > 0 {
		keycell.add(editor.render_edit_prediction_popover_keystroke(&display.displayed_keystroke[0], .normal, context, renderer))
	}
	result.add(keycell)
	return result
}

// Rust L2381 and nested L2390: render_edit_prediction_cursor_popover_preview.
pub fn (editor &Editor) render_edit_prediction_cursor_popover_preview(completion &PredictionState, cursor_point Point, context &RenderContext, host &Host, renderer &RenderHost) ?RenderNode {
	supports_jump := if editor.providers.len > 0 {
		host.provider_supports_jump(editor.providers[0].get())
	} else {
		true
	}
	icons := editor.get_prediction_provider_icons(renderer)
	prediction := &completion.completion
	match prediction.kind {
		.move_within {
			if !supports_jump { return none }
			mapped := host.map_range_to_buffer(&editor.snapshot, AnchorRange{ start: prediction.target, end: prediction.target }) or { return none }
			target := host.buffer_anchor_point(&prediction.snapshot, mapped.start)
			mut result := jump_cursor_preview_container()
			result.add(icon(if target.row > cursor_point.row {
				icons.down.clone()
			} else {
				icons.up.clone()
			}))
			result.add(label('Jump to Edit'))
			return result
		}
		.move_outside {
			mut result := jump_cursor_preview_container()
			result.add(icon(icons.base.clone()))
			filename := prediction_file_name(&prediction.snapshot, renderer)
			result.add(label('Jump to ${filename}'))
			return result
		}
		.edit {
			if prediction.edits.len == 0 { return none }
			first := Anchor{ id: prediction.edits[0].range.start.id, buffer_id: prediction.edits[0].range.start.buffer_id }
			mapped := host.map_range_to_buffer(&editor.snapshot, AnchorRange{ start: first, end: first }) or { return none }
			first_edit_row := host.buffer_anchor_point(&prediction.snapshot, mapped.start).row
			highlighted := if prediction.edit_preview.len > 0 {
				edit_prediction_edit_text(&prediction.snapshot, &prediction.edits, &prediction.edit_preview[0], true, &editor.snapshot, host)
			} else {
				edit_prediction_fallback_text(&prediction.edits, &context.theme)
			}
			preview_text, has_more_lines := first_line_preview(highlighted)
			mut preview := row()
			preview.style.gap = rem(0.25)
			preview.style.min_width = rem(4.0)
			preview.add(text_node(preview_text, &context.style))
			if has_more_lines { preview.add(label('…')) }
			mut result := row()
			result.style.full_height = true
			result.style.flex_1 = true
			result.style.gap = rem(0.5)
			result.style.padding.right = rem(0.25)
			result.style.overflow_x = .hidden
			result.style.font = .buffer
			result.font_name = context.style.buffer_font.clone()
			result.text_style = context.style.clone()
			if supports_jump && first_edit_row != cursor_point.row {
				result.add(render_relative_row_jump('', cursor_point.row, first_edit_row))
			} else {
				result.add(icon(icons.base.clone()))
			}
			result.add(preview)
			return result
		}
	}
}

fn jump_cursor_preview_container() RenderNode {
	mut result := row()
	result.style.padding.left = rem(0.5)
	result.style.padding.right = rem(0.5)
	result.style.gap = rem(0.5)
	result.style.flex_1 = true
	return result
}

// Rust L2390: nested render_relative_row_jump.
fn render_relative_row_jump(prefix string, current_row int, target_row int) RenderNode {
	difference := if target_row < current_row {
		current_row - target_row
	} else {
		target_row - current_row
	}
	mut result := row()
	mut distance := label('${prefix}${difference}')
	distance.style.color = color(.muted)
	distance.style.text_size = .small
	result.add(distance)
	mut arrow := icon(if target_row < current_row { 'ArrowUp' } else { 'ArrowDown' })
	arrow.style.color = color(.muted)
	arrow.style.icon_size = .small
	result.add(arrow)
	return result
}

// Dependency implementation: language::HighlightedText::first_line_preview at
// the same pinned revision, crates/language/src/buffer.rs L664-L700. It consumes
// its input, keeps leading whitespace when highlighted, and clips byte ranges.
fn first_line_preview(source HighlightedText) (HighlightedText, bool) {
	newline_index := source.text.index('\n') or { source.text.len }
	// Trim leading whitespace unless an edit begins before its end.
	mut preview_start := 0
	for ch in source.text[..newline_index].runes() {
		if !utf8.is_space(ch) { break }
		preview_start += ch.str().len
	}
	if source.highlights.len > 0 && source.highlights[0].start < preview_start {
		preview_start = source.highlights[0].start
	}
	mut highlights := []HighlightSpan{}
	mut skipping := true
	for span in source.highlights {
		if skipping && span.end <= preview_start { continue }
		skipping = false
		if span.start >= newline_index { break }
		start := if span.start > preview_start { span.start - preview_start } else { 0 }
		clipped_end := if span.end < newline_index { span.end } else { newline_index }
		end := if clipped_end > preview_start { clipped_end - preview_start } else { 0 }
		if start < end {
			highlights << HighlightSpan{ start: start, end: end, style_id: span.style_id, style: span.style.clone() }
		}
	}
	return HighlightedText{ text: source.text[preview_start..newline_index], highlights: highlights }, source.text.len > newline_index
}

pub enum ScrollPopoverEdge {
	top
	bottom
}

// Rust L1700: render_edit_prediction_modifier_jump_popover.
pub fn (editor &Editor) render_edit_prediction_modifier_jump_popover(target Point, context &RenderContext, host &Host, mut renderer RenderHost) ?RenderedPopover {
	if target.row < context.visible_rows.start {
		return editor.render_edit_prediction_scroll_popover(.top, 'ArrowUp', context, host, mut renderer)
	} else if target.row >= context.visible_rows.end {
		return editor.render_edit_prediction_scroll_popover(.bottom, 'ArrowDown', context, host, mut renderer)
	}
	line_index := target.row - context.visible_rows.start
	if line_index < 0 || line_index >= context.line_layouts.len { return none }
	target_x := renderer.x_for_index(&context.line_layouts[line_index], target.column)
	target_y := f64(target.row) * context.line_height - context.scroll_pixel_position.y
	flag_on_right := target_x < context.text_bounds.size.width / 2.0
	border := edit_prediction_callout_popover_border_color(&context.theme, renderer)
	border_color := Hsla{ ...border, l: border.l + 0.001 }
	mut element := column()
	element.style.items = if flag_on_right { .start } else { .end }
	mut flag := editor.render_edit_prediction_line_popover('Jump', none, context, host, renderer)
	flag.style.border_color = literal_color(border_color)
	if flag_on_right {
		flag.style.radius.bottom_left = pixel(0.0)
		flag.style.radius.top_left = pixel(0.0)
		flag.style.border.left = pixel(2.0)
	} else {
		flag.style.radius.bottom_right = pixel(0.0)
		flag.style.radius.top_right = pixel(0.0)
		flag.style.border.right = pixel(2.0)
	}
	element.add(flag)
	mut pole := div()
	pole.style.width = pixel(2.0)
	pole.style.height = pixel(context.line_height)
	pole.style.background = literal_color(border_color)
	element.add(pole)
	size := renderer.layout_min(&element)
	origin_x := context.content_origin.x - context.scroll_pixel_position.x + target_x - if flag_on_right {
		2.0
	} else {
		size.width - 2.0
	}
	origin := PixelPoint{ x: fmax(origin_x, context.content_origin.x), y: context.content_origin.y + target_y - (size.height - context.line_height) }
	renderer.prepaint(&element, origin)
	return RenderedPopover{ element: element, origin: origin }
}

// Rust L1795: render_edit_prediction_scroll_popover. The two source closures
// compute 12px from the top, or height - measured height - 12px from the bottom.
pub fn (editor &Editor) render_edit_prediction_scroll_popover(edge ScrollPopoverEdge, scroll_icon string, context &RenderContext, host &Host, mut renderer RenderHost) ?RenderedPopover {
	element := editor.render_edit_prediction_line_popover('Scroll', scroll_icon, context, host, renderer)
	size := renderer.layout_min(&element)
	cursor := context.newest_selection_head or { return none }
	line_index := cursor.row - context.visible_rows.start
	if line_index < 0 || line_index >= context.line_layouts.len { return none }
	cursor_x := renderer.x_for_index(&context.line_layouts[line_index], cursor.column)
	y := if edge == .top { 12.0 } else { context.text_bounds.size.height - size.height - 12.0 }
	origin := PixelPoint{ x: context.content_origin.x - context.scroll_pixel_position.x + cursor_x, y: context.content_origin.y + y }
	renderer.prepaint(&element, origin)
	return RenderedPopover{ element: element, origin: origin }
}

// Rust L1825: render_edit_prediction_eager_jump_popover.
pub fn (editor &Editor) render_edit_prediction_eager_jump_popover(target Point, context &RenderContext, host &Host, mut renderer RenderHost) ?RenderedPopover {
	if f64(target.row) < context.scroll_top {
		element := editor.render_edit_prediction_line_popover('Jump to Edit', 'ArrowUp', context, host, renderer)
		size := renderer.layout_min(&element)
		origin := PixelPoint{ x: context.text_bounds.origin.x + (context.text_bounds.size.width - size.width) / 2.0, y: context.text_bounds.origin.y + 2.0 }
		renderer.prepaint(&element, origin)
		return RenderedPopover{ element: element, origin: origin }
	} else if f64(target.row) + 1.0 > context.scroll_bottom {
		element := editor.render_edit_prediction_line_popover('Jump to Edit', 'ArrowDown', context, host, renderer)
		size := renderer.layout_min(&element)
		origin := PixelPoint{ x: context.text_bounds.origin.x + (context.text_bounds.size.width - size.width) / 2.0, y: context.text_bounds.origin.y + context.text_bounds.size.height - size.height - 2.0 }
		renderer.prepaint(&element, origin)
		return RenderedPopover{ element: element, origin: origin }
	}
	return editor.render_edit_prediction_end_of_line_popover('Jump to Edit', target, context, host, mut renderer)
}

// Rust L1894: render_edit_prediction_end_of_line_popover.
pub fn (editor &Editor) render_edit_prediction_end_of_line_popover(text string, target Point, context &RenderContext, host &Host, mut renderer RenderHost) ?RenderedPopover {
	target_line_end := Point{ row: target.row, column: renderer.line_len(&context.display_snapshot, target.row) }
	mut element := editor.render_edit_prediction_line_popover(text.clone(), none, context, host, renderer)
	size := renderer.layout_min(&element)
	line_origin := renderer.display_to_pixel_point(editor, &context.display_snapshot, target_line_end) or { return none }
	mut origin_x := fmax(context.content_origin.x - context.scroll_pixel_position.x + line_origin.x + 24.0, context.content_origin.x)
	mut origin_y := context.content_origin.y + line_origin.y
	max_x := context.content_origin.x + context.editor_width - size.width
	if origin_x > max_x {
		offset := context.line_height + 2.0
		mut arrow_name := ''
		if within(context.visible_rows, target.row + 2) {
			origin_y += offset
			arrow_name = 'ArrowUp'
		} else {
			origin_y -= offset
			arrow_name = 'ArrowDown'
		}
		element = editor.render_edit_prediction_line_popover(text.clone(), arrow_name, context, host, renderer)
		new_size := renderer.layout_min(&element)
		origin_x = context.content_origin.x + context.editor_width - new_size.width - 2.0
	}
	origin := PixelPoint{ x: origin_x, y: origin_y }
	renderer.prepaint(&element, origin)
	return RenderedPopover{ element: element, origin: origin }
}

fn rust_line_count(text &string) int {
	if text.len == 0 { return 0 }
	mut count := 0
	for byte in *text { if byte == `\n` { count++ } }
	if !text.ends_with('\n') { count++ }
	return count
}

// Rust L1953: render_edit_prediction_diff_popover.
// BEGIN editor_edit_prediction adapted L1999
// Fallback for providers without edit_preview
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L2030
// Workaround: For some reason, there's a gap if we don't do this
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L2112
// Place the edit popover adjacent to the edit if there is a location
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L2113
// available that is onscreen and does not obscure the cursor. Otherwise,
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L2114
// place it adjacent to the cursor.
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L2146
// Return no popover because the consumed draw plan has already been scheduled by RenderHost.defer_draw.
// END editor_edit_prediction adapted
pub fn (editor &Editor) render_edit_prediction_diff_popover(prediction &Prediction, context &RenderContext, host &Host, mut renderer RenderHost) ?RenderedPopover {
	if prediction.edits.len == 0 { return none }
	edit_start := renderer.anchor_display_point(&context.display_snapshot, prediction.edits[0].range.start)
	edit_end := renderer.anchor_display_point(&context.display_snapshot, prediction.edits[prediction.edits.len - 1].range.end)
	if !within(context.visible_rows, edit_start.row) && !within(context.visible_rows, edit_end.row) {
		return none
	}
	highlighted := if prediction.edit_preview.len > 0 {
		edit_prediction_edit_text(&prediction.snapshot, &prediction.edits, &prediction.edit_preview[0], false, &context.display_snapshot.buffer_snapshot, host)
	} else {
		// Fallback for providers without edit_preview.
		edit_prediction_fallback_text(&prediction.edits, &context.theme)
	}
	line_count := rust_line_count(&highlighted.text)
	keybind := editor.render_edit_prediction_keybind(context, host, renderer)
	has_keybind := keybind != none
	mut element := row()
	element.style.items = .start
	element.debug_selector = 'edit_prediction_diff_popover'
	mut text_cell := row()
	text_cell.style.background = literal_color(context.theme.editor_background)
	text_cell.style.border = all_edges(pixel(1.0))
	text_cell.style.shadow = RenderShadow{ kind: .extra_small }
	text_cell.style.border_color = literal_color(context.theme.border)
	text_cell.style.radius.top_left = rem(0.5)
	text_cell.style.radius.bottom_left = rem(0.5)
	if line_count > 1 { text_cell.style.radius.bottom_right = rem(0.5) }
	text_cell.style.padding.right = rem(0.25)
	text_cell.add(text_node(highlighted, &context.style))
	element.add(text_cell)
	mut keycell := row()
	keycell.id = 'edit_prediction_diff_popover_keybind'
	keycell.style.height = pixel(context.line_height + 2.0)
	keycell.style.padding.left = rem(0.375)
	keycell.style.padding.right = rem(0.375)
	keycell.style.gap = rem(0.25)
	// Workaround: For some reason, there is a gap without this negative margin.
	keycell.style.margin.left = pixel(-1.0)
	keycell.style.shadow = RenderShadow{ kind: .custom, x: 1.0, y: 1.0, blur: 2.0, color: Hsla{ a: 0.05 } }
	keycell.style.background = literal_color(edit_prediction_line_popover_bg_color(&context.theme, renderer))
	keycell.style.border = all_edges(pixel(1.0))
	keycell.style.border_color = literal_color(context.theme.border)
	keycell.style.radius.top_right = rem(0.5)
	keycell.style.radius.bottom_right = rem(0.5)
	if !has_keybind {
		apply_missing_keybind_style(mut keycell, &context.theme)
		mut info := icon('Info')
		info.style.color = color(.error)
		keycell.add(info)
	}
	if key := keybind { keycell.add(key) }
	element.add(keycell)
	longest_row := renderer.longest_row_in_range(&context.display_snapshot, RowRange{ start: edit_start.row, end: edit_end.row + 1 })
	longest_width := if within(context.visible_rows, longest_row) {
		context.line_layouts[longest_row - context.visible_rows.start].width
	} else {
		renderer.layout_line_width(&context.display_snapshot, longest_row, &context.style, context.editor_width)
	}
	right_bound := fmin(context.text_bounds.origin.x + context.text_bounds.size.width, context.viewport_size.width - context.right_margin)
	x_after_longest := context.text_bounds.origin.x + longest_width + 24.0 - context.scroll_pixel_position.x
	size := renderer.layout_min(&element)
	can_position_right := x_after_longest < context.text_bounds.origin.x + context.text_bounds.size.width && size.width <= right_bound - context.text_bounds.origin.x
	mut origin_x := 0.0
	mut origin_y := 0.0
	if can_position_right {
		origin_x = fmin(x_after_longest, right_bound - size.width)
		origin_y = context.text_bounds.origin.y + f64(edit_start.row) * context.line_height - context.scroll_pixel_position.y
	} else {
		mut candidates := []int{}
		if edit_start.row >= line_count { candidates << edit_start.row - line_count }
		candidates << edit_end.row + 1
		if cursor := context.newest_selection_head {
			if cursor.row >= line_count { candidates << cursor.row - line_count }
			candidates << cursor.row + 1
		}
		// Place the edit popover adjacent to the edit when it is onscreen and
		// does not obscure the cursor. Otherwise, place it next to the cursor.
		mut target_row := -1
		for start in candidates {
			end := start + line_count
			if !within(context.visible_rows, start) || !within(context.visible_rows, end) {
				continue
			}
			if cursor := context.newest_selection_head {
				if cursor.row >= start && cursor.row < end { continue }
			}
			target_row = start
			break
		}
		if target_row < 0 { return none }
		origin_x = context.content_origin.x - context.scroll_pixel_position.x
		origin_y = context.content_origin.y + (f64(target_row) - context.scroll_position.y) * context.line_height
	}
	origin := PixelPoint{ x: origin_x - 1.0, y: origin_y }
	renderer.defer_draw(element, origin, 1, context.text_bounds)
	// Do not return an element, since defer_draw already owns it for drawing.
	return none
}
