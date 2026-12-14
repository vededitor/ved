module picker

import sync.arc

pub const default_modal_width = f32(34)
pub const default_modal_max_height = f32(24)

pub enum Direction {
	up
	down
}

pub enum ScrollBehavior {
	reveal_selected
	preserve_offset
}

pub enum PreviewLayout {
	hidden
	below
	right
}

pub enum EditorPosition {
	start
	end
}

pub enum ContainerKind {
	list
	uniform_list
}

pub enum HeadKind {
	editor
	empty
}

pub enum PresentationKind {
	modal
	popover
	embedded
}

pub enum Action {
	confirm_completion
	toggle_preview
	set_preview_right
	set_preview_below
	set_preview_hidden
	toggle_actions_menu
	toggle_multi_select
	multi_select_next
	confirm
	secondary_confirm
	confirm_input
	cancel
	select_next
	select_previous
	select_first
	select_last
	cycle_selection
	select_child
	select_parent
	editor_move_up
	editor_move_down
}

pub struct ConfirmInput {
pub:
	secondary bool
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct RelativeSize {
pub:
	viewport_fraction f32
	rems              f32
}

pub fn rems(value f32) RelativeSize { return RelativeSize{ rems: value } }

pub fn viewport(value f32) RelativeSize { return RelativeSize{ viewport_fraction: value } }

pub fn (value RelativeSize) as_rems() ?f32 {
	if value.viewport_fraction != 0 { return none }
	return value.rems
}

pub struct Centered {
pub mut:
	width        RelativeSize
	height       RelativeSize
	preview_size f32
}

pub struct PositionAndShape {
pub:
	left    f32
	right   f32
	top     f32
	bottom  f32
	preview f32
}

pub enum ShapeKind {
	horizontally_centered
	resizing
}

pub struct Shape {
pub mut:
	kind     ShapeKind
	centered Centered
	position PositionAndShape
}

pub struct SizeBounds {
pub mut:
	max_width   RelativeSize
	max_height  RelativeSize
	min_results Size
	min_preview Size
}

pub struct Presentation {
pub:
	kind      PresentationKind
	resizable bool
}

pub struct ScrollOffset {
pub:
	item_index int
	offset     f32
}

// The hidden view keeps the caller's standard dimensions; both visible
// preview layouts use shape::Centered::default() (60% with a 30% divider).
pub fn default_shape_for_layout(hidden Centered, layout PreviewLayout) Centered {
	return if layout == .hidden {
		hidden
	} else {
		Centered{ width: viewport(0.6), height: viewport(0.6), preview_size: 0.3 }
	}
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing picker native resource release dependency') }
}

@[markused]
fn (mut resource NativeResource) drop() {
	if resource.released { return }
	resource.released = true
	resource.release(resource.id)
}

pub struct NativeHandle {
pub:
	resource NativeResource
	raw      u64
}

pub struct Object implements IClone, Drop {
	owner arc.Arc[picker.NativeHandle]
}

pub fn new_object(resource NativeResource, raw u64) Object {
	return Object{ owner: arc.new(NativeHandle{ resource: resource, raw: raw }) }
}

pub fn (object &Object) raw() u64 { return object.owner.get().raw }

pub fn (object &Object) strong_count() uint { return object.owner.strong_count() }

@[markused]
fn (mut object Object) drop() { object.owner.drop() }

pub struct SharedText {
pub:
	value string
}

pub struct TextOwner implements IClone, Drop {
	owner arc.Arc[picker.SharedText]
}

pub fn shared_text(value string) TextOwner {
	return TextOwner{ owner: arc.new(SharedText{ value: value }) }
}

pub fn (text &TextOwner) text() string { return text.owner.get().value.clone() }

pub fn (text &TextOwner) strong_count() uint { return text.owner.strong_count() }

@[markused]
fn (mut text TextOwner) drop() { text.owner.drop() }

pub struct Task implements Owned, Drop {
pub:
	resource NativeResource
	poll     fn (&NativeResource) !bool = missing_task_poll
}

fn missing_task_poll(_ &NativeResource) !bool {
	return error('missing picker delegate Task polling dependency')
}

@[markused]
fn (mut task Task) drop() { task.resource.drop() }

pub fn (task &Task) is_ready() !bool { return task.poll(&task.resource) }

pub struct Picker implements IClone, Drop {
	owner arc.Arc[picker.PickerCell]
}

pub struct WeakPicker implements IClone, Drop {
	owner arc.Weak[picker.PickerCell]
}

pub struct MatchJob implements IClone, Drop {
	owner arc.Arc[picker.MatchJobCell]
}

pub struct WeakMatchJob implements IClone, Drop {
	owner arc.Weak[picker.MatchJobCell]
}

pub struct Snapshot {
pub:
	head_kind                     HeadKind
	container_kind                ContainerKind
	preview_layout                ?PreviewLayout
	pending_update                bool
	confirm_on_update             ?bool
	select_instead_of_open        bool
	shape                         Shape
	default_shape                 Centered
	size_bounds                   SizeBounds
	show_scrollbar                bool
	presentation                  Presentation
	shape_loaded_from_persistence bool
	reopenable                    bool
}

struct Head {
	kind HeadKind
mut:
	objects []Object
}

struct Container {
	kind    ContainerKind
	objects []Object
}

struct Preview {
mut:
	layout  PreviewLayout
	backend Object
}

struct State {
mut:
	head                          Head
	container                     Container
	previews                      []Preview
	pending                       []PendingUpdate
	confirm_on_update             ?bool
	select_instead_of_open        bool
	shape                         Shape
	default_shape                 Centered
	size_bounds                   SizeBounds
	show_scrollbar                bool
	presentation                  Presentation
	shape_loaded_from_persistence bool
	actions_menu                  []Object
	reopenable                    bool = true
	generation                    u64
}
