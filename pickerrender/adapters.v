// SPDX-License-Identifier: GPL-3.0-or-later
module pickerrender

import sync.arc

pub enum Layout {
	hidden
	below
	right
}

pub enum EditorPosition {
	start
	end
}

pub enum DocumentationSide {
	left
	right
}

pub enum HeadKind {
	editor
	empty
}

pub enum ContainerKind {
	list
	uniform_list
}

pub enum ShapeKind {
	resizing
	horizontally_centered
}

pub enum ResizeEdge {
	left
	right
	bottom
	left_corner
	right_corner
	middle
}

pub struct Point implements IClone, Copy {
pub:
	x f32
	y f32
}

pub struct Size implements IClone, Copy {
pub:
	width  f32
	height f32
}

pub struct Bounds implements IClone, Copy {
pub:
	origin Point
	size   Size
}

pub struct RelativeSize implements IClone, Copy {
pub:
	viewport_fraction f32
	rems              f32
}

pub struct PositionAndShape implements IClone, Copy {
pub:
	left    f32
	right   f32
	top     f32
	bottom  f32
	preview f32
}

pub struct Centered implements IClone, Copy {
pub:
	width        RelativeSize
	height       RelativeSize
	preview_size f32
}

pub struct Shape implements IClone, Copy {
pub:
	kind     ShapeKind
	position PositionAndShape
	centered Centered
}

pub struct SizeBounds implements IClone, Copy {
pub:
	max_width   RelativeSize
	max_height  RelativeSize
	min_results Size
	min_preview Size
}

pub struct ResizeControl implements IClone, Copy {
pub:
	edge   ResizeEdge
	layout Layout
}

pub enum Action {
	select_next
	select_previous
	editor_move_down
	editor_move_up
	select_first
	select_last
	select_child
	select_parent
	cancel
	confirm
	secondary_confirm
	confirm_completion
	confirm_input
	toggle_preview
	set_preview_right
	set_preview_below
	set_preview_hidden
	toggle_actions_menu
	toggle_multi_select
	multi_select_next
}

pub interface ResourceApi {
	release(id u64)
}

struct NativeResource implements Drop {
	id u64
mut:
	api      arc.Arc[ResourceApi]
	released bool
}

fn (mut resource NativeResource) drop() {
	if !resource.released {
		resource.api.get().release(resource.id)
		resource.released = true
	}
	resource.api.drop()
}

pub struct Handle implements IClone {
	owner arc.Arc[NativeResource]
}

pub fn handle(id u64, api ResourceApi) Handle {
	return Handle{arc.new(NativeResource{ id: id, api: arc.new(api) })}
}

pub fn (value &Handle) clone() Handle { return Handle{value.owner.clone()} }

pub fn (value &Handle) id() u64 { return value.owner.get().id }

pub struct ElementContainer implements IClone {
pub:
	kind   ContainerKind
	handle Handle
}

pub struct ScrollbarSpec implements IClone {
pub:
	vertical  bool = true
	container ElementContainer
}

pub interface EditorApi {
	render() Element
}

pub struct EditorHandle implements IClone, Drop {
	api arc.Arc[EditorApi]
}

pub fn editor_handle(api EditorApi) EditorHandle { return EditorHandle{arc.new(api)} }

pub fn (value &EditorHandle) clone() EditorHandle { return EditorHandle{value.api.clone()} }

pub fn (mut value EditorHandle) drop() { value.api.drop() }

pub struct Head {
pub:
	kind   HeadKind
	editor EditorHandle
	empty  Element
}

pub fn editor_head(editor EditorHandle) Head {
	return Head{ kind: .editor, editor: editor, empty: element(.div, [], []) }
}

pub fn empty_head(empty Element) Head {
	return Head{ kind: .empty, editor: editor_handle(MissingServices{}), empty: empty }
}

pub interface PreviewBackend {
	render(layout Layout) Element
	adjust_to_new_size()
}

pub struct Preview {
pub:
	layout  Layout
	backend arc.Arc[PreviewBackend]
}

pub fn preview(layout Layout, backend PreviewBackend) Preview {
	return Preview{layout, arc.new(backend)}
}

pub interface AsideBackend {
	render() Element
}

pub struct DocumentationAside implements Drop {
pub:
	side DocumentationSide
mut:
	backend arc.Arc[AsideBackend]
}

pub fn documentation_aside(side DocumentationSide, backend AsideBackend) DocumentationAside {
	return DocumentationAside{ side: side, backend: arc.new(backend) }
}

pub fn (mut aside DocumentationAside) drop() { aside.backend.drop() }

pub struct EditorRender implements Drop {
pub:
	custom  bool
	content Element = element(.div, [], [])
}

pub fn (mut value EditorRender) drop() { value.content.drop() }

pub struct AsideResult {
pub:
	present bool
	aside   DocumentationAside = documentation_aside(.left, MissingServices{})
}

pub interface PickerDelegate {
	render_editor(editor &EditorHandle) EditorRender
	editor_position() EditorPosition
	searchbar_trailer() []Element
	supports_multi_select() bool
	documentation_aside() AsideResult
	match_count() u64
	render_header() []Element
	no_matches_text() ?string
	documentation_aside_index() ?u64
	name() string
}

// Geometry and other picker methods are defined in sibling Rust modules.
// Typed adapters preserve their input/output values and invocation order.
pub interface RenderHost {
	ui_font_size() f32
	viewport_size() Size
	rem_size() f32
	has_active_drag() bool
	preview_layout_rendered(shape Shape, requested ?Layout, bounds SizeBounds) ?Layout
	apply_results_size(shape Shape, layout ?Layout, bounds SizeBounds, fill_height bool) []Style
	results_max_height(shape Shape, bounds SizeBounds, fill_height bool) ?f32
	height(shape Shape, layout Layout, bounds SizeBounds) f32
	results_height(shape Shape, layout Layout, bounds SizeBounds) f32
	preview_height(shape Shape, layout Layout, bounds SizeBounds) f32
	preview_width(shape Shape, layout Layout, bounds SizeBounds) f32
	apply_height(shape Shape, layout Layout, bounds SizeBounds) []Style
	horizontal_offset(shape Shape) f32
	render_resize(control ResizeControl) Element
	render_element_container(container &ElementContainer) Element
	render_footer() []Element
	focus_handle() Handle
	tooltip_for_action(title string, action Action, focus_id u64) Element
	dispatch_picker_action(action Action)
	dispatch_window_action(action Action)
	centered_and_relative(position PositionAndShape, layout ?Layout) Centered
	store_shape_for_this_layout(name string, layout ?Layout, centered Centered)
}

pub struct MissingServices {}

pub fn (services &MissingServices) render() Element {
	panic('missing erased editor/aside renderer')
}

pub fn (services &MissingServices) release(id u64) { panic('missing native picker handle release') }

struct MissingPreview {}

fn (preview &MissingPreview) render(layout Layout) Element {
	panic('missing preview backend render')
}

fn (preview &MissingPreview) adjust_to_new_size() { panic('missing preview resize adapter') }

pub fn (services &MissingServices) render_editor(editor &EditorHandle) EditorRender {
	panic('missing PickerDelegate.render_editor adapter')
}

pub fn (services &MissingServices) editor_position() EditorPosition {
	panic('missing PickerDelegate.editor_position adapter')
}

pub fn (services &MissingServices) searchbar_trailer() []Element {
	panic('missing PickerDelegate.searchbar_trailer adapter')
}

pub fn (services &MissingServices) supports_multi_select() bool {
	panic('missing PickerDelegate.supports_multi_select adapter')
}

pub fn (services &MissingServices) documentation_aside() AsideResult {
	panic('missing PickerDelegate.documentation_aside adapter')
}

pub fn (services &MissingServices) match_count() u64 {
	panic('missing PickerDelegate.match_count adapter')
}

pub fn (services &MissingServices) render_header() []Element {
	panic('missing PickerDelegate.render_header adapter')
}

pub fn (services &MissingServices) no_matches_text() ?string {
	panic('missing PickerDelegate.no_matches_text adapter')
}

pub fn (services &MissingServices) documentation_aside_index() ?u64 {
	panic('missing PickerDelegate.documentation_aside_index adapter')
}

pub fn (services &MissingServices) name() string { panic('missing PickerDelegate.name adapter') }

pub fn (services &MissingServices) ui_font_size() f32 {
	panic('missing RenderHost.ui_font_size adapter')
}

pub fn (services &MissingServices) viewport_size() Size {
	panic('missing RenderHost.viewport_size adapter')
}

pub fn (services &MissingServices) rem_size() f32 { panic('missing RenderHost.rem_size adapter') }

pub fn (services &MissingServices) has_active_drag() bool {
	panic('missing RenderHost.has_active_drag adapter')
}

pub fn (services &MissingServices) preview_layout_rendered(shape Shape, requested ?Layout, bounds SizeBounds) ?Layout {
	panic('missing RenderHost.preview_layout_rendered adapter')
}

pub fn (services &MissingServices) apply_results_size(shape Shape, layout ?Layout, bounds SizeBounds, fill_height bool) []Style {
	panic('missing RenderHost.apply_results_size adapter')
}

pub fn (services &MissingServices) results_max_height(shape Shape, bounds SizeBounds, fill_height bool) ?f32 {
	panic('missing RenderHost.results_max_height adapter')
}

pub fn (services &MissingServices) height(shape Shape, layout Layout, bounds SizeBounds) f32 {
	panic('missing RenderHost.height adapter')
}

pub fn (services &MissingServices) results_height(shape Shape, layout Layout, bounds SizeBounds) f32 {
	panic('missing RenderHost.results_height adapter')
}

pub fn (services &MissingServices) preview_height(shape Shape, layout Layout, bounds SizeBounds) f32 {
	panic('missing RenderHost.preview_height adapter')
}

pub fn (services &MissingServices) preview_width(shape Shape, layout Layout, bounds SizeBounds) f32 {
	panic('missing RenderHost.preview_width adapter')
}

pub fn (services &MissingServices) apply_height(shape Shape, layout Layout, bounds SizeBounds) []Style {
	panic('missing RenderHost.apply_height adapter')
}

pub fn (services &MissingServices) horizontal_offset(shape Shape) f32 {
	panic('missing RenderHost.horizontal_offset adapter')
}

pub fn (services &MissingServices) render_resize(control ResizeControl) Element {
	panic('missing RenderHost.render_resize adapter')
}

pub fn (services &MissingServices) render_element_container(container &ElementContainer) Element {
	panic('missing RenderHost.render_element_container adapter')
}

pub fn (services &MissingServices) render_footer() []Element {
	panic('missing RenderHost.render_footer adapter')
}

pub fn (services &MissingServices) focus_handle() Handle {
	panic('missing RenderHost.focus_handle adapter')
}

pub fn (services &MissingServices) tooltip_for_action(title string, action Action, focus_id u64) Element {
	panic('missing RenderHost.tooltip_for_action adapter')
}

pub fn (services &MissingServices) dispatch_picker_action(action Action) {
	panic('missing RenderHost.dispatch_picker_action adapter')
}

pub fn (services &MissingServices) dispatch_window_action(action Action) {
	panic('missing RenderHost.dispatch_window_action adapter')
}

pub fn (services &MissingServices) centered_and_relative(position PositionAndShape, layout ?Layout) Centered {
	panic('missing RenderHost.centered_and_relative adapter')
}

pub fn (services &MissingServices) store_shape_for_this_layout(name string, layout ?Layout, centered Centered) {
	panic('missing RenderHost.store_shape_for_this_layout adapter')
}
