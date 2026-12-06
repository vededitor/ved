// SPDX-License-Identifier: Apache-2.0
module gpuiinput

import sync.arc

pub struct Range implements Copy {
pub:
	start uint
	end   uint
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	width  f32
	height f32
}

pub struct Selection implements Copy {
pub:
	range    Range
	reversed bool
}

pub enum InputAction {
	unspecified
	enter
	done
	go
	next
	previous
	search
	send
}

pub enum Autocapitalize {
	none
	words
	sentences
	characters
}

pub struct Configuration implements Copy {
pub:
	autocorrect    bool
	suggestions    bool
	autocapitalize Autocapitalize
	input_action   InputAction
}

pub struct Window {
pub mut:
	id u64
}

pub struct App {
pub mut:
	id u64
}

pub struct Context {
pub:
	entity_id u64
	app_id    u64
}

pub struct AdjustedRange {
pub mut:
	value ?Range
}

pub struct ClipboardItem {
pub:
	text ?string
}

// The host owns native Entity/GPUI state until the last retained lease is released.
pub struct Lease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct ViewApi {
pub:
	text_for_range                 fn (u64, Range, mut AdjustedRange, mut Window, Context) ?string @[required]
	selected_text_range            fn (u64, bool, mut Window, Context) ?Selection                  @[required]
	marked_text_range              fn (u64, mut Window, Context) ?Range                   @[required]
	unmark_text                    fn (u64, mut Window, Context)                          @[required]
	replace_text_in_range          fn (u64, ?Range, &string, mut Window, Context)         @[required]
	replace_and_mark_text_in_range fn (u64, ?Range, &string, ?Range, mut Window, Context) @[required]
	bounds_for_range               fn (u64, Range, Bounds, mut Window, Context) ?Bounds   @[required]
	character_index_for_point      fn (u64, Point, mut Window, Context) ?uint             @[required]
	selection_bounds_for_range     fn (u64, Range, Bounds, mut Window, Context) []Bounds = default_selection_bounds
	set_selected_text_range        fn (u64, Range, mut Window, Context)                  = default_set_selection
	text_length_utf16              fn (u64, mut Window, Context) ?uint                   = default_text_length
	accepts_text_input             fn (u64, mut Window, Context) bool                    = default_accepts_input
	text_input_configuration       fn (u64, mut Window, Context) Configuration           = default_configuration
	text_input_editable_range      fn (u64, mut Window, Context) ?Range                  = default_editable_range
	custom_paste                   bool
	paste                          fn (u64, ClipboardItem, mut Window, Context) = unavailable_paste
}

pub fn default_selection_bounds(_ u64, _ Range, _ Bounds, mut _ Window, _ Context) []Bounds {
	return []Bounds{}
}

pub fn default_set_selection(_ u64, _ Range, mut _ Window, _ Context) {}

pub fn default_text_length(_ u64, mut _ Window, _ Context) ?uint { return none }

pub fn default_accepts_input(_ u64, mut _ Window, _ Context) bool { return true }

pub fn default_configuration(_ u64, mut _ Window, _ Context) Configuration {
	return Configuration{}
}

pub fn default_editable_range(_ u64, mut _ Window, _ Context) ?Range { return none }

pub fn unavailable_paste(_ u64, item ClipboardItem, mut _ Window, _ Context) {
	drop_owned(item)
	panic('custom input paste adapter unavailable')
}

pub struct EntityView implements Drop {
	native arc.Arc[Lease]
	api    ViewApi
}

pub fn entity_view(id u64, release fn (u64), api ViewApi) EntityView {
	return EntityView{arc.new(Lease{id, release}), api}
}

pub fn (view &EntityView) clone() EntityView { return EntityView{view.native.clone(), view.api} }

pub fn (mut view EntityView) drop() { view.native.drop() }

fn (view &EntityView) context(app &App) Context { return Context{view.native.get().id, app.id} }

pub fn (view &EntityView) text_for_range(range Range, mut adjusted AdjustedRange, mut window Window, app &App) ?string {
	return view.api.text_for_range(view.native.get().id, range, mut adjusted, mut window, view.context(app))
}

pub fn (view &EntityView) selected_text_range(ignore bool, mut window Window, app &App) ?Selection {
	return view.api.selected_text_range(view.native.get().id, ignore, mut window, view.context(app))
}

pub fn (view &EntityView) marked_text_range(mut window Window, app &App) ?Range {
	return view.api.marked_text_range(view.native.get().id, mut window, view.context(app))
}

pub fn (view &EntityView) unmark_text(mut window Window, app &App) {
	view.api.unmark_text(view.native.get().id, mut window, view.context(app))
}

pub fn (view &EntityView) paste(item ClipboardItem, mut window Window, app &App) {
	if view.api.custom_paste {
		view.api.paste(view.native.get().id, item, mut window, view.context(app))
		return
	}
	if text := item.text { view.replace_text_in_range(none, &text, mut window, app) }
}

pub fn (view &EntityView) replace_text_in_range(range ?Range, text &string, mut window Window, app &App) {
	view.api.replace_text_in_range(view.native.get().id, range, text, mut window, view.context(app))
}

pub fn (view &EntityView) replace_and_mark_text_in_range(range ?Range, text &string, selected ?Range, mut window Window, app &App) {
	view.api.replace_and_mark_text_in_range(view.native.get().id, range, text, selected, mut window, view.context(app))
}

pub fn (view &EntityView) bounds_for_range(range Range, bounds Bounds, mut window Window, app &App) ?Bounds {
	return view.api.bounds_for_range(view.native.get().id, range, bounds, mut window, view.context(app))
}

pub fn (view &EntityView) selection_bounds_for_range(range Range, bounds Bounds, mut window Window, app &App) []Bounds {
	return view.api.selection_bounds_for_range(view.native.get().id, range, bounds, mut window, view.context(app))
}

pub fn (view &EntityView) character_index_for_point(point Point, mut window Window, app &App) ?uint {
	return view.api.character_index_for_point(view.native.get().id, point, mut window, view.context(app))
}

pub fn (view &EntityView) set_selected_text_range(range Range, mut window Window, app &App) {
	view.api.set_selected_text_range(view.native.get().id, range, mut window, view.context(app))
}

pub fn (view &EntityView) text_length_utf16(mut window Window, app &App) ?uint {
	return view.api.text_length_utf16(view.native.get().id, mut window, view.context(app))
}

pub fn (view &EntityView) accepts_text_input(mut window Window, app &App) bool {
	return view.api.accepts_text_input(view.native.get().id, mut window, view.context(app))
}

pub fn (view &EntityView) text_input_configuration(mut window Window, app &App) Configuration {
	return view.api.text_input_configuration(view.native.get().id, mut window, view.context(app))
}

pub fn (view &EntityView) text_input_editable_range(mut window Window, app &App) ?Range {
	return view.api.text_input_editable_range(view.native.get().id, mut window, view.context(app))
}

pub struct ElementInputHandler {
	view   EntityView
	bounds Bounds
}

pub fn new(bounds Bounds, view EntityView) ElementInputHandler {
	return ElementInputHandler{view, bounds}
}

pub fn (handler &ElementInputHandler) selected_text_range(ignore bool, mut window Window, app &App) ?Selection {
	return handler.view.selected_text_range(ignore, mut window, app)
}

pub fn (handler &ElementInputHandler) marked_text_range(mut window Window, app &App) ?Range {
	return handler.view.marked_text_range(mut window, app)
}

pub fn (handler &ElementInputHandler) text_for_range(range Range, mut adjusted AdjustedRange, mut window Window, app &App) ?string {
	return handler.view.text_for_range(range, mut adjusted, mut window, app)
}

pub fn (handler &ElementInputHandler) replace_text_in_range(range ?Range, text &string, mut window Window, app &App) {
	handler.view.replace_text_in_range(range, text, mut window, app)
}

pub fn (handler &ElementInputHandler) replace_and_mark_text_in_range(range ?Range, text &string, selected ?Range, mut window Window, app &App) {
	handler.view.replace_and_mark_text_in_range(range, text, selected, mut window, app)
}

pub fn (handler &ElementInputHandler) unmark_text(mut window Window, app &App) {
	handler.view.unmark_text(mut window, app)
}

pub fn (handler &ElementInputHandler) paste(item ClipboardItem, mut window Window, app &App) {
	handler.view.paste(item, mut window, app)
}

pub fn (handler &ElementInputHandler) bounds_for_range(range Range, mut window Window, app &App) ?Bounds {
	return handler.view.bounds_for_range(range, handler.bounds, mut window, app)
}

pub fn (handler &ElementInputHandler) selection_bounds_for_range(range Range, mut window Window, app &App) []Bounds {
	return handler.view.selection_bounds_for_range(range, handler.bounds, mut window, app)
}

pub fn (handler &ElementInputHandler) character_index_for_point(point Point, mut window Window, app &App) ?uint {
	return handler.view.character_index_for_point(point, mut window, app)
}

pub fn (handler &ElementInputHandler) set_selected_text_range(range Range, mut window Window, app &App) {
	handler.view.set_selected_text_range(range, mut window, app)
}

pub fn (handler &ElementInputHandler) element_bounds() ?Bounds { return handler.bounds }

pub fn (handler &ElementInputHandler) text_length_utf16(mut window Window, app &App) ?uint {
	return handler.view.text_length_utf16(mut window, app)
}

pub fn (handler &ElementInputHandler) accepts_text_input(mut window Window, app &App) bool {
	return handler.view.accepts_text_input(mut window, app)
}

pub fn (handler &ElementInputHandler) prefers_ime_for_printable_keys(mut window Window, app &App) bool {
	return handler.view.accepts_text_input(mut window, app)
}

pub fn (handler &ElementInputHandler) text_input_configuration(mut window Window, app &App) Configuration {
	return handler.view.text_input_configuration(mut window, app)
}

pub fn (handler &ElementInputHandler) text_input_editable_range(mut window Window, app &App) ?Range {
	return handler.view.text_input_editable_range(mut window, app)
}
