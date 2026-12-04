// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync.arc

pub enum ConnectionErrorKind {
	unknown
	unsupported_extension
	maximum_request_length
	fd_passing
	parse
	insufficient_memory
	io
	other
}

pub struct ConnectionFailure implements Owned {
pub:
	kind   ConnectionErrorKind
	detail string
}

pub struct RequestOutcome implements Owned {
pub mut:
	tokens   []Resource
	failures []ConnectionFailure
}

pub enum RequestKind {
	create_colormap
	create_window
	change_property
	get_geometry
	configure_window
	sync_initialize
	sync_create_counter
	sync_set_counter
	select_xinput_events
	destroy_window
	get_property
	get_wm_hints
	set_wm_hints
	set_size_hints
	send_event
	ungrab_pointer
	query_pointer
	translate_coordinates
	map_window
	bell
}

pub struct WmHints implements Copy {
pub:
	input         ?bool
	initial_state ?int
	icon_pixmap   ?u32
	icon_window   ?u32
	icon_position ?IntPoint
	icon_mask     ?u32
	window_group  ?u32
pub mut:
	urgent bool
}

pub struct SizeHints implements Copy {
pub:
	min_size ?IntSize
	max_size ?IntSize
}

pub struct SyncValue implements Copy {
pub:
	lo u32
	hi i32
}

pub struct ClientMessage implements Copy {
pub:
	format u8 = 32
	window u32
	atom   u32
	data   [5]u32
}

pub struct WindowAttributes implements Copy {
pub:
	border_pixel      u32
	colormap          u32
	override_redirect bool
	event_mask        u32
}

pub struct Configure implements Copy {
pub:
	x      ?i32
	y      ?i32
	width  ?u32
	height ?u32
}

pub struct XRequest implements Owned {
pub:
	kind            RequestKind
	window          u32
	root            u32
	depth           u8
	visual          u32
	colormap        u32
	position        IntPoint
	size            IntSize
	attributes      WindowAttributes
	configure       Configure
	property        u32
	type_atom       u32
	format          u8
	value8          []u8
	value32         []u32
	property_offset u32
	property_length u32
	protocol_major  u8
	protocol_minor  u8
	counter         u32
	counter_value   SyncValue
	device_id       u16
	xinput_mask     u32
	hints           WmHints
	size_hints      SizeHints
	message         ClientMessage
	event_mask      u32
	time            u32
	volume          i8
}

pub struct GeometryReply implements Copy {
pub:
	x      i16
	y      i16
	width  u16
	height u16
}

pub struct PointerReply implements Copy {
pub:
	root_x i16
	root_y i16
	win_x  i16
	win_y  i16
}

pub struct CoordinatesReply implements Copy {
pub:
	dst_x i16
	dst_y i16
}

pub struct PropertyReply implements Owned {
pub:
	value_len u32
	value     []u8
}

pub struct XReply implements Owned {
pub:
	geometry     GeometryReply
	pointer      PointerReply
	coordinates  CoordinatesReply
	property     PropertyReply
	has_wm_hints bool
	wm_hints     WmHints
}

pub enum RendererQuery {
	device_lost
	needs_redraw
}

pub enum RendererUpdateKind {
	transparency
	drawable_size
	subpixel_layout
}

pub struct RendererUpdate implements Copy {
pub:
	kind    RendererUpdateKind
	enabled bool
	size    IntSize
}

pub struct RendererConfig implements Copy {
pub:
	size        IntSize
	transparent bool
}

pub struct ClientSnapshot implements Copy {
pub:
	modifiers            Modifiers
	capslock             bool
	has_gpu              bool
	dual_source_blending bool
}

pub struct WindowLookup implements Owned {
pub mut:
	windows []WindowPtr
}

pub enum InputOperation {
	replace_text
	replace_and_mark
	unmark
	marked_range
	selected_range
	bounds_for_range
}

pub struct InputRequest implements Owned {
pub:
	kind                  InputOperation
	text                  string
	range                 ?TextRange
	ignore_disabled_input bool
}

pub struct InputReply implements Copy {
pub:
	range  ?TextRange
	bounds ?Bounds
}

pub struct InputHandler implements Owned {
pub:
	native Resource
}

pub struct Host implements Copy {
pub:
	request                   fn (&arc.Arc[x11window.Resource], XRequest) RequestOutcome = missing_request
	check                     fn (&Resource) !       = missing_check
	reply                     fn (&Resource) !XReply = missing_reply
	flush                     fn (&arc.Arc[x11window.Resource]) []ConnectionFailure = missing_flush
	screen                    fn (&arc.Arc[x11window.Resource], int) !Screen        = missing_screen
	generate_id               fn (&arc.Arc[x11window.Resource]) !u32                = missing_id
	process_id                fn () u32              = missing_process_id
	log                       fn (LogLevel, &string) = no_log
	display_new               fn (&arc.Arc[x11window.Resource], f32, int) !Display = missing_display
	renderer_new              fn (&arc.Arc[x11window.Resource], RawIdentifiers, RendererConfig, &[]arc.Arc[x11window.Resource]) !Resource = missing_renderer
	renderer_update           fn (&Resource, RendererUpdate)                        = missing_renderer_update
	renderer_query            fn (&Resource, RendererQuery) bool                    = missing_renderer_query
	renderer_max_texture_size fn (&Resource) u32                                    = missing_renderer_max
	renderer_recover          fn (&Resource, RawIdentifiers) !                      = missing_renderer_recover
	renderer_draw             fn (&Resource, &Scene)                                = missing_renderer_draw
	renderer_atlas            fn (&Resource) arc.Arc[x11window.Resource]            = missing_renderer_atlas
	renderer_specs            fn (&Resource) ?GpuSpecs                              = missing_renderer_specs
	client_snapshot           fn (&arc.Arc[x11window.Resource]) ClientSnapshot      = missing_client_snapshot
	client_get_window         fn (&arc.Arc[x11window.Resource], u32) WindowLookup   = missing_client_window
	client_drop_window        fn (&arc.Arc[x11window.Resource], u32)                = missing_drop_window
	client_ime_position       fn (&arc.Arc[x11window.Resource], Bounds)             = missing_ime_position
	input                     fn (&Resource, InputRequest) InputReply               = missing_input
	enqueue_close             fn (&arc.Arc[x11window.Resource], CloseJob) !Resource = missing_enqueue
	detach                    fn (Resource)              = missing_detach
	a11y_new                  fn (A11yHandlers) Resource = missing_a11y_new
	a11y_focus                fn (&Resource, bool)       = missing_a11y_focus
	a11y_update_if_active     fn (&Resource, TreeUpdate) = missing_a11y_update
	a11y_bounds               fn (&Resource, Rect, Rect) = missing_a11y_bounds
}

fn missing_request(_ &arc.Arc[x11window.Resource], request XRequest) RequestOutcome {
	drop_owned(request)
	return RequestOutcome{ failures: [ConnectionFailure{ kind: .other, detail: 'missing X11 request adapter' }] }
}

fn missing_check(_ &Resource) ! { return error('missing X11 cookie check adapter') }

fn missing_reply(_ &Resource) !XReply { return error('missing X11 cookie reply adapter') }

fn missing_flush(_ &arc.Arc[x11window.Resource]) []ConnectionFailure {
	return [ConnectionFailure{ kind: .other, detail: 'missing X11 flush adapter' }]
}

fn missing_screen(_ &arc.Arc[x11window.Resource], _ int) !Screen {
	return error('missing X11 setup adapter')
}

fn missing_id(_ &arc.Arc[x11window.Resource]) !u32 { return error('missing X11 id adapter') }

fn missing_process_id() u32 { panic('missing process-id adapter') }

fn no_log(_ LogLevel, _ &string) {}

fn missing_display(_ &arc.Arc[x11window.Resource], _ f32, _ int) !Display {
	return error('missing X11 display adapter')
}

fn missing_renderer(_ &arc.Arc[x11window.Resource], _ RawIdentifiers, _ RendererConfig, _ &[]arc.Arc[x11window.Resource]) !Resource {
	return error('missing WgpuRenderer adapter')
}

fn missing_renderer_update(_ &Resource, _ RendererUpdate) {
	panic('missing renderer update adapter')
}

fn missing_renderer_query(_ &Resource, _ RendererQuery) bool {
	panic('missing renderer query adapter')
}

fn missing_renderer_max(_ &Resource) u32 { panic('missing renderer maximum texture adapter') }

fn missing_renderer_recover(_ &Resource, _ RawIdentifiers) ! {
	return error('missing renderer recovery adapter')
}

fn missing_renderer_draw(_ &Resource, _ &Scene) { panic('missing renderer draw adapter') }

fn missing_renderer_atlas(_ &Resource) arc.Arc[x11window.Resource] {
	panic('missing renderer atlas adapter')
}

fn missing_renderer_specs(_ &Resource) ?GpuSpecs { return none }

fn missing_client_snapshot(_ &arc.Arc[x11window.Resource]) ClientSnapshot {
	panic('missing X11 client snapshot adapter')
}

fn missing_client_window(_ &arc.Arc[x11window.Resource], _ u32) WindowLookup {
	return WindowLookup{}
}

fn missing_drop_window(_ &arc.Arc[x11window.Resource], _ u32) {
	panic('missing X11 client window-removal adapter')
}

fn missing_ime_position(_ &arc.Arc[x11window.Resource], _ Bounds) {
	panic('missing X11 client IME-position adapter')
}

fn missing_input(_ &Resource, request InputRequest) InputReply {
	drop_owned(request)
	panic('missing platform input-handler adapter')
}

fn missing_enqueue(_ &arc.Arc[x11window.Resource], job CloseJob) !Resource {
	drop_owned(job)
	return error('missing foreground executor adapter')
}

fn missing_detach(task Resource) {
	drop_owned(task)
	panic('missing foreground task detach adapter')
}

fn missing_a11y_new(handlers A11yHandlers) Resource {
	drop_owned(handlers)
	panic('missing accesskit adapter constructor')
}

fn missing_a11y_focus(_ &Resource, _ bool) { panic('missing accesskit focus adapter') }

fn missing_a11y_update(_ &Resource, update TreeUpdate) {
	drop_owned(update)
	panic('missing accesskit tree adapter')
}

fn missing_a11y_bounds(_ &Resource, _ Rect, _ Rect) { panic('missing accesskit bounds adapter') }

fn (host &Host) log_message(level LogLevel, message string) { host.log(level, &message) }

pub fn handle_connection_error(failure &ConnectionFailure) string {
	return match failure.kind {
		.unknown { 'X11 connection: Unknown error' }
		.unsupported_extension { 'X11 connection: Unsupported extension' }
		.maximum_request_length { 'X11 connection: Maximum request length exceeded' }
		.fd_passing { panic('X11 connection: File descriptor passing failed') }
		.parse { 'Parse error in X11 response: ${failure.detail}' }
		.insufficient_memory { panic('X11 connection: Insufficient memory') }
		.io { 'X11 connection: IOError: ${failure.detail}' }
		.other { failure.detail.clone() }
	}
}

fn take_request_token(mut outcome RequestOutcome) Resource { return outcome.tokens.pop() }

fn request(host &Host, connection &arc.Arc[x11window.Resource], message XRequest) !Resource {
	mut outcome := host.request(connection, message)
	defer { drop_owned(outcome) }
	if outcome.failures.len > 0 { return error(handle_connection_error(&outcome.failures[0])) }
	if outcome.tokens.len != 1 { return error('X11 request adapter returned no cookie') }
	return take_request_token(mut outcome)
}

pub fn check_reply(host &Host, connection &arc.Arc[x11window.Resource], context string, message XRequest) ! {
	token := request(host, connection, message) or { return error('${context}: ${err.msg()}') }
	defer { drop_owned(token) }
	host.check(&token) or { return error('${context}: ${err.msg()}') }
}

pub fn get_reply(host &Host, connection &arc.Arc[x11window.Resource], context string, message XRequest) !XReply {
	token := request(host, connection, message) or { return error('${context}: ${err.msg()}') }
	defer { drop_owned(token) }
	return host.reply(&token) or { return error('${context}: ${err.msg()}') }
}

pub fn xcb_flush(host &Host, connection &arc.Arc[x11window.Resource]) {
	failures := host.flush(connection)
	for i := 0; i < failures.len; i++ {
		host.log_message(.error, 'X11 flush failed: ${handle_connection_error(&failures[i])}')
	}
	drop_owned(failures)
}

fn log_check(host &Host, connection &arc.Arc[x11window.Resource], context string, message XRequest) {
	check_reply(host, connection, context, message) or { host.log_message(.error, err.msg()) }
}

pub fn query_render_extent(host &Host, connection &arc.Arc[x11window.Resource], window u32) !IntSize {
	reply := get_reply(host, connection, 'X11 GetGeometry failed.', XRequest{ kind: .get_geometry, window: window })!
	defer { drop_owned(reply) }
	return IntSize{ width: i32(reply.geometry.width), height: i32(reply.geometry.height) }
}

pub fn set_wm_hints_urgency(host &Host, connection &arc.Arc[x11window.Resource], window u32, urgent bool) {
	mut hints := WmHints{}
	mut outcome := host.request(connection, XRequest{ kind: .get_wm_hints, window: window })
	if outcome.failures.len > 0 {
		host.log_message(.debug, 'failed to request X11 WM_HINTS before setting urgency: ${outcome.failures[0].detail}')
	} else if outcome.tokens.len > 0 {
		token := take_request_token(mut outcome)
		mut replies := []XReply{}
		if reply := host.reply(&token) {
			replies << reply
		} else {
			host.log_message(.debug, 'failed to read X11 WM_HINTS before setting urgency: ${err.msg()}')
		}
		if replies.len > 0 && replies[0].has_wm_hints { hints = replies[0].wm_hints }
		drop_owned(replies)
		drop_owned(token)
	}
	drop_owned(outcome)
	if !urgent && !hints.urgent { return }
	hints.urgent = urgent
	log_check(host, connection, 'X11 ChangeProperty for WM_HINTS urgency failed.', XRequest{ kind: .set_wm_hints, window: window, hints: hints })
	xcb_flush(host, connection)
}

// XInput and core X11 bit positions are represented explicitly at this boundary.
pub const xinput_all_device_groups = u16(1)
pub const xinput_all_devices = u16(0)
pub const creation_event_mask = u32((1 << 15) | (1 << 17) | (1 << 21) | (1 << 0) | (1 << 1) | (1 << 22) | (1 << 16))
pub const root_event_mask = u32((1 << 20) | (1 << 19))
pub const pointer_event_mask = u32((1 << 6) | (1 << 4) | (1 << 5) | (1 << 7) | (1 << 8))
pub const gesture_event_mask = u32((1 << 27) | (1 << 28) | (1 << 29))
pub const device_event_mask = u32((1 << 11) | (1 << 1))
