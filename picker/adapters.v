module picker

import sync.arc

// NativeOp names imported GPUI/head/preview/shape/persistence operations. No
// operation performs view selection, matching, action routing, or row layout.
pub enum NativeOp {
	new_editor_head
	new_empty_head
	with_editor_head
	new_uniform_scroll
	new_list_state
	new_actions_menu
	head_focus_handle
	focus
	register_reopenable
	deregister_reopenable
	editor_text
	editor_set_text
	editor_move_to_end
	editor_select_all
	editor_set_placeholder
	menu_is_focused
	menu_is_deployed
	menu_toggle
	window_is_active
	notify
	propagate_action
	stop_propagation
	prevent_default
	emit_dismiss
	load_preview_layout
	load_shape
	store_preview_layout
	size_bounds_default
	shape_would_clamp_width
	shape_results_position
	list_measure_all
	list_reset
	list_logical_scroll_top
	list_scroll_to
	list_reveal
	uniform_scroll_nearest
	is_scrolled_to_end
	uniform_top_index
	preview_clear
	preview_update
	run_selected_effect
	spacing_base_04_rem
	key_binding
	log_error
}

pub struct NativeCall {
pub:
	op          NativeOp
	objects     []Object
	object      u64
	other       u64
	name        string
	text        string
	count       int
	index       int
	flag        bool
	scalar      f32
	layout      ?PreviewLayout
	shape       Shape
	size_bounds SizeBounds
	offset      ScrollOffset
	action      Action
}

pub struct NativeReply {
pub:
	boolean          bool
	optional_boolean ?bool
	text             string
	count            int
	scalar           f32
	layout           ?PreviewLayout
	shape            ?Shape
	size_bounds      SizeBounds
	offset           ScrollOffset
	position         PositionAndShape
pub mut:
	objects []Object
}

pub struct Backend {
pub:
	resource  NativeResource
	call      fn (&NativeResource, &NativeCall) !NativeReply     = missing_native_call
	bind_head fn (&NativeResource, u64, HeadListener) !          = missing_head_bind
	schedule  fn (&NativeResource, WeakMatchJob) !NativeResource = missing_schedule
}

fn missing_native_call(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing picker imported dependency: ${call.op}')
}

fn missing_head_bind(_ &NativeResource, _ u64, _ HeadListener) ! {
	return error('missing picker head event-subscription dependency')
}

fn missing_schedule(_ &NativeResource, _ WeakMatchJob) !NativeResource {
	return error('missing picker GPUI task scheduling dependency')
}

struct Environment implements IClone, Drop {
	owner arc.Arc[picker.Backend]
}

@[markused]
fn (mut environment Environment) drop() { environment.owner.drop() }

fn (environment &Environment) call(call NativeCall) !NativeReply {
	defer { drop_owned(call) }
	return environment.owner.get().call(&environment.owner.get().resource, &call)
}

fn (view &Picker) native(call NativeCall) !NativeReply {
	return view.owner.get().backend.call(call)
}

fn (view &Picker) notify() ! { view.native(NativeCall{ op: .notify })! }

fn (view &Picker) propagate_action() ! { view.native(NativeCall{ op: .propagate_action })! }

fn (view &Picker) log_dependency_error(message string) {
	view.native(NativeCall{ op: .log_error, text: message }) or { return }
}

fn take_object(mut reply NativeReply, operation string) !Object {
	if reply.objects.len != 1 {
		return error('picker ${operation} dependency must return exactly one retained object')
	}
	return reply.objects.pop()
}

fn (view &Picker) object(call NativeCall) !Object {
	operation := call.op.str()
	mut reply := view.native(call)!
	defer { drop_owned(reply) }
	return take_object(mut reply, operation)
}

fn (view &Picker) head_object() Object {
	guard := view.owner.get().borrow_mut()
	result := guard.data.head.objects[0].clone()
	drop_owned(guard)
	return result
}

fn (view &Picker) container_object() Object {
	guard := view.owner.get().borrow_mut()
	result := guard.data.container.objects[0].clone()
	drop_owned(guard)
	return result
}

fn (view &Picker) menu_object() Object {
	guard := view.owner.get().borrow_mut()
	result := guard.data.actions_menu[0].clone()
	drop_owned(guard)
	return result
}

pub enum DelegateMethod {
	match_count
	selected_index
	separators_after_indices
	set_hovered_index
	set_selected_index
	select_history
	can_select
	select_on_hover
	selected_index_changed
	placeholder_text
	no_matches_text
	update_matches
	finalize_update_matches
	confirm_update_query
	confirm
	supports_multi_select
	is_item_selected
	toggle_item_selected
	selected_item_count
	clear_selection
	confirm_multi
	confirm_input
	dismissed
	should_dismiss
	confirm_completion
	select_child
	select_parent
	editor_position
	has_another_open_menu
	searchbar_trailer
	render_editor
	try_get_preview_data_for_match
	preview_layout_changed
	render_match
	render_match_with_checkbox
	render_header
	render_footer
	actions_menu
	documentation_aside
	documentation_aside_index
}

pub struct DelegateRequest {
pub:
	method     DelegateMethod
	index      int
	query      string
	direction  Direction
	secondary  bool
	selected   bool
	horizontal bool
	timeout_ms u64
	objects    []Object
	elements   []Element
}

pub struct DelegateReply {
pub:
	count          int
	boolean        bool
	optional_text  ?string
	indices        []int
	position       EditorPosition
	optional_index ?int
pub mut:
	objects  []Object
	texts    []TextOwner
	tasks    []Task
	elements []Element
	actions  []PickerAction
}

// The action payload belongs to the imported footer module. A native object
// may carry its framework Action, while label/order remain typed values.
pub struct PickerAction implements IClone {
pub:
	label   string
	action  Action
	objects []Object
}

pub struct Delegate {
pub:
	resource   NativeResource
	name_value string
	overrides  []DelegateMethod
	call       fn (&NativeResource, &Picker, &DelegateRequest) !DelegateReply = missing_delegate_call
}

fn missing_delegate_call(_ &NativeResource, _ &Picker, request &DelegateRequest) !DelegateReply {
	return error('missing picker delegate dependency: ${request.method}')
}

fn (delegate &Delegate) invoke(view &Picker, request DelegateRequest) !DelegateReply {
	defer { drop_owned(request) }
	return delegate.call(&delegate.resource, view, &request)
}

fn (delegate &Delegate) has(method DelegateMethod) bool { return method in delegate.overrides }

pub fn (delegate &Delegate) name() string { return delegate.name_value.clone() }

pub fn (view &'a Picker) delegate['a]() &'a Delegate { return &view.owner.get().delegate }

// GPUI supplies editor/focus events through this owned weak listener. Holding
// a subscription never keeps a Picker alive, exactly as cx.listener does.
pub enum HeadEvent {
	buffer_edited
	blurred
	empty_blurred
}

pub struct HeadListener implements IClone {
	view WeakPicker
}

pub fn (listener &HeadListener) dispatch(event HeadEvent) ! {
	if target := listener.view.upgrade() {
		defer { drop_owned(target) }
		if event == .empty_blurred {
			target.on_empty_head_blur()!
		} else {
			target.on_editor_event(event)!
		}
	}
}
