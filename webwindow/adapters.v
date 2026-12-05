// SPDX-License-Identifier: Apache-2.0
// Typed leaf contracts for missing DOM, JS, WGPU, IME and sibling GPUI modules.
module webwindow

// All hooks are stateless. Owning handles, WindowRef values and WindowClosure
// captures transfer exactly as their parameter types indicate. Empty handles
// encode absent optional native objects; required unconnected hooks panic.
pub struct Host {
pub:
	document                      fn (&NativeHandle) NativeHandle                               = missing_document
	body                          fn (&NativeHandle) NativeHandle                               = missing_body
	create_element                fn (&NativeHandle, &string) !NativeHandle                     = missing_create_element
	as_canvas                     fn (NativeHandle) !NativeHandle                               = missing_as_canvas
	set_tab_index                 fn (&NativeHandle, int)                                       = missing_set_tab_index
	set_style_property            fn (&NativeHandle, &string, &string) !                        = missing_set_style_property
	append_child                  fn (&NativeHandle, &NativeHandle) !                           = missing_append_child
	device_pixel_ratio            fn (&NativeHandle) f64                                        = missing_device_pixel_ratio
	max_texture_dimension         fn (&NativeHandle) u32                                        = missing_max_texture_dimension
	renderer_new                  fn (&NativeHandle, NativeHandle, SurfaceConfig) !NativeHandle = missing_renderer_new
	match_media                   fn (&NativeHandle, &string) !NativeHandle                     = missing_match_media
	media_matches                 fn (&NativeHandle) bool = missing_media_matches
	ime_new                       fn (&NativeHandle, &NativeHandle, bool) !NativeHandle  = missing_ime_new
	viewport_new                  fn (&NativeHandle) !NativeHandle                       = missing_viewport_new
	viewport_update               fn (&NativeHandle, &NativeHandle, &NativeHandle) !bool = missing_viewport_update
	display_new                   fn (NativeHandle) NativeHandle                         = missing_display_new
	is_mac_platform               fn (&NativeHandle) bool                                = missing_is_mac_platform
	default_click_state           fn () NativeHandle                                     = missing_default_click_state
	default_touch_ids             fn () NativeHandle                                     = missing_default_touch_ids
	make_closure                  fn (WindowClosure) NativeHandle                        = missing_make_closure
	resize_observer_new           fn (&NativeHandle) !NativeHandle                       = missing_resize_observer_new
	observer_unobserve            fn (&NativeHandle, &NativeHandle)                      = missing_observer_unobserve
	observer_observe              fn (&NativeHandle, &NativeHandle, bool)                = missing_observer_observe
	observe_safe_area             fn (&NativeHandle, &NativeHandle)                      = missing_observe_safe_area
	register_event_listeners      fn (WindowRef) NativeHandle                            = missing_register_event_listeners
	listen                        fn (NativeHandle, &string, WindowClosure) NativeHandle = missing_listen
	add_event_listener            fn (&NativeHandle, &string, &NativeHandle) !           = missing_add_event_listener
	remove_event_listener         fn (&NativeHandle, &string, &NativeHandle) !           = missing_remove_event_listener
	request_animation_frame       fn (&NativeHandle, &NativeHandle) !i32                 = missing_request_animation_frame
	cancel_animation_frame        fn (&NativeHandle, i32) !                   = missing_cancel_animation_frame
	observer_disconnect           fn (&NativeHandle)                          = missing_observer_disconnect
	remove_element                fn (&NativeHandle)                          = missing_remove_element
	ime_remove                    fn (&NativeHandle)                          = missing_ime_remove
	has_focus                     fn (&NativeHandle) !bool                    = missing_has_focus
	global                        fn () NativeHandle                          = missing_global
	reflect_get                   fn (&NativeHandle, &string) !NativeHandle   = missing_reflect_get
	as_string                     fn (&NativeHandle) ?string                  = missing_as_string
	own_property_descriptor       fn (&NativeHandle, &string) NativeHandle    = missing_own_property_descriptor
	is_undefined                  fn (&NativeHandle) bool                     = missing_is_undefined
	viewport_set_canvas_height    fn (&NativeHandle, &NativeHandle, &string)  = missing_viewport_set_canvas_height
	ime_apply_configuration       fn (&NativeHandle, &TextInputConfiguration) = missing_ime_apply_configuration
	show_virtual_keyboard         fn (WindowRef)                        = missing_show_virtual_keyboard
	set_virtual_keyboard_enabled  fn (&WindowRef, bool)                 = missing_set_virtual_keyboard_enabled
	ime_blur                      fn (&NativeHandle)                    = missing_ime_blur
	ime_focus                     fn (&NativeHandle)                    = missing_ime_focus
	ime_keyboard_enabled          fn (&NativeHandle) bool               = missing_ime_keyboard_enabled
	set_timeout                   fn (&NativeHandle, NativeHandle) !i32 = missing_set_timeout
	viewport_visible_bounds       fn (&NativeHandle) Bounds             = missing_viewport_visible_bounds
	viewport_insets               fn (&NativeHandle) WindowInsets       = missing_viewport_insets
	ime_set_read_only             fn (&NativeHandle, bool)              = missing_ime_set_read_only
	ime_is_focused                fn (&NativeHandle) bool               = missing_ime_is_focused
	focus_ime_mirror              fn (WindowRef)                        = missing_focus_ime_mirror
	document_set_title            fn (&NativeHandle, &string)           = missing_document_set_title
	document_fullscreen           fn (&NativeHandle) bool               = missing_document_fullscreen
	exit_fullscreen               fn (&NativeHandle)                    = missing_exit_fullscreen
	request_fullscreen            fn (&NativeHandle) !                  = missing_request_fullscreen
	canvas_width                  fn (&NativeHandle) u32                = missing_canvas_width
	canvas_height                 fn (&NativeHandle) u32                = missing_canvas_height
	canvas_set_width              fn (&NativeHandle, u32)               = missing_canvas_set_width
	canvas_set_height             fn (&NativeHandle, u32)               = missing_canvas_set_height
	renderer_update_size          fn (&NativeHandle, DrawableSize)      = missing_renderer_update_size
	renderer_draw                 fn (&NativeHandle, &Scene)            = missing_renderer_draw
	renderer_atlas                fn (&NativeHandle) NativeHandle       = missing_renderer_atlas
	renderer_dual_source_blending fn (&NativeHandle) bool               = missing_renderer_dual_source_blending
	renderer_gpu_specs            fn (&NativeHandle) ?GpuSpecs          = missing_renderer_gpu_specs
	warn                          fn (&string) = missing_warn
}

fn missing_document(_ &NativeHandle) NativeHandle {
	panic('web native adapter document is not connected')
}

fn missing_body(_ &NativeHandle) NativeHandle {
	panic('web native adapter body is not connected')
}

fn missing_create_element(_ &NativeHandle, _ &string) !NativeHandle {
	panic('web native adapter create_element is not connected')
}

fn missing_as_canvas(_ NativeHandle) !NativeHandle {
	panic('web native adapter as_canvas is not connected')
}

fn missing_set_tab_index(_ &NativeHandle, _ int) {
	panic('web native adapter set_tab_index is not connected')
}

fn missing_set_style_property(_ &NativeHandle, _ &string, _ &string) ! {
	panic('web native adapter set_style_property is not connected')
}

fn missing_append_child(_ &NativeHandle, _ &NativeHandle) ! {
	panic('web native adapter append_child is not connected')
}

fn missing_device_pixel_ratio(_ &NativeHandle) f64 {
	panic('web native adapter device_pixel_ratio is not connected')
}

fn missing_max_texture_dimension(_ &NativeHandle) u32 {
	panic('web native adapter max_texture_dimension is not connected')
}

fn missing_renderer_new(_ &NativeHandle, _ NativeHandle, _ SurfaceConfig) !NativeHandle {
	panic('web native adapter renderer_new is not connected')
}

fn missing_match_media(_ &NativeHandle, _ &string) !NativeHandle {
	panic('web native adapter match_media is not connected')
}

fn missing_media_matches(_ &NativeHandle) bool {
	panic('web native adapter media_matches is not connected')
}

fn missing_ime_new(_ &NativeHandle, _ &NativeHandle, _ bool) !NativeHandle {
	panic('web native adapter ime_new is not connected')
}

fn missing_viewport_new(_ &NativeHandle) !NativeHandle {
	panic('web native adapter viewport_new is not connected')
}

fn missing_viewport_update(_ &NativeHandle, _ &NativeHandle, _ &NativeHandle) !bool {
	panic('web native adapter viewport_update is not connected')
}

fn missing_display_new(_ NativeHandle) NativeHandle {
	panic('web native adapter display_new is not connected')
}

fn missing_is_mac_platform(_ &NativeHandle) bool {
	panic('web native adapter is_mac_platform is not connected')
}

fn missing_default_click_state() NativeHandle {
	panic('web native adapter default_click_state is not connected')
}

fn missing_default_touch_ids() NativeHandle {
	panic('web native adapter default_touch_ids is not connected')
}

fn missing_make_closure(_ WindowClosure) NativeHandle {
	panic('web native adapter make_closure is not connected')
}

fn missing_resize_observer_new(_ &NativeHandle) !NativeHandle {
	panic('web native adapter resize_observer_new is not connected')
}

fn missing_observer_unobserve(_ &NativeHandle, _ &NativeHandle) {
	panic('web native adapter observer_unobserve is not connected')
}

fn missing_observer_observe(_ &NativeHandle, _ &NativeHandle, _ bool) {
	panic('web native adapter observer_observe is not connected')
}

fn missing_observe_safe_area(_ &NativeHandle, _ &NativeHandle) {
	panic('web native adapter observe_safe_area is not connected')
}

fn missing_register_event_listeners(_ WindowRef) NativeHandle {
	panic('web native adapter register_event_listeners is not connected')
}

fn missing_listen(_ NativeHandle, _ &string, _ WindowClosure) NativeHandle {
	panic('web native adapter listen is not connected')
}

fn missing_add_event_listener(_ &NativeHandle, _ &string, _ &NativeHandle) ! {
	panic('web native adapter add_event_listener is not connected')
}

fn missing_remove_event_listener(_ &NativeHandle, _ &string, _ &NativeHandle) ! {
	panic('web native adapter remove_event_listener is not connected')
}

fn missing_request_animation_frame(_ &NativeHandle, _ &NativeHandle) !i32 {
	panic('web native adapter request_animation_frame is not connected')
}

fn missing_cancel_animation_frame(_ &NativeHandle, _ i32) ! {
	panic('web native adapter cancel_animation_frame is not connected')
}

fn missing_observer_disconnect(_ &NativeHandle) {
	panic('web native adapter observer_disconnect is not connected')
}

fn missing_remove_element(_ &NativeHandle) {
	panic('web native adapter remove_element is not connected')
}

fn missing_ime_remove(_ &NativeHandle) {
	panic('web native adapter ime_remove is not connected')
}

fn missing_has_focus(_ &NativeHandle) !bool {
	panic('web native adapter has_focus is not connected')
}

fn missing_global() NativeHandle {
	panic('web native adapter global is not connected')
}

fn missing_reflect_get(_ &NativeHandle, _ &string) !NativeHandle {
	panic('web native adapter reflect_get is not connected')
}

fn missing_as_string(_ &NativeHandle) ?string {
	panic('web native adapter as_string is not connected')
}

fn missing_own_property_descriptor(_ &NativeHandle, _ &string) NativeHandle {
	panic('web native adapter own_property_descriptor is not connected')
}

fn missing_is_undefined(_ &NativeHandle) bool {
	panic('web native adapter is_undefined is not connected')
}

fn missing_viewport_set_canvas_height(_ &NativeHandle, _ &NativeHandle, _ &string) {
	panic('web native adapter viewport_set_canvas_height is not connected')
}

fn missing_ime_apply_configuration(_ &NativeHandle, _ &TextInputConfiguration) {
	panic('web native adapter ime_apply_configuration is not connected')
}

fn missing_show_virtual_keyboard(_ WindowRef) {
	panic('web native adapter show_virtual_keyboard is not connected')
}

fn missing_set_virtual_keyboard_enabled(_ &WindowRef, _ bool) {
	panic('web native adapter set_virtual_keyboard_enabled is not connected')
}

fn missing_ime_blur(_ &NativeHandle) {
	panic('web native adapter ime_blur is not connected')
}

fn missing_ime_focus(_ &NativeHandle) {
	panic('web native adapter ime_focus is not connected')
}

fn missing_ime_keyboard_enabled(_ &NativeHandle) bool {
	panic('web native adapter ime_keyboard_enabled is not connected')
}

fn missing_set_timeout(_ &NativeHandle, _ NativeHandle) !i32 {
	panic('web native adapter set_timeout is not connected')
}

fn missing_viewport_visible_bounds(_ &NativeHandle) Bounds {
	panic('web native adapter viewport_visible_bounds is not connected')
}

fn missing_viewport_insets(_ &NativeHandle) WindowInsets {
	panic('web native adapter viewport_insets is not connected')
}

fn missing_ime_set_read_only(_ &NativeHandle, _ bool) {
	panic('web native adapter ime_set_read_only is not connected')
}

fn missing_ime_is_focused(_ &NativeHandle) bool {
	panic('web native adapter ime_is_focused is not connected')
}

fn missing_focus_ime_mirror(_ WindowRef) {
	panic('web native adapter focus_ime_mirror is not connected')
}

fn missing_document_set_title(_ &NativeHandle, _ &string) {
	panic('web native adapter document_set_title is not connected')
}

fn missing_document_fullscreen(_ &NativeHandle) bool {
	panic('web native adapter document_fullscreen is not connected')
}

fn missing_exit_fullscreen(_ &NativeHandle) {
	panic('web native adapter exit_fullscreen is not connected')
}

fn missing_request_fullscreen(_ &NativeHandle) ! {
	panic('web native adapter request_fullscreen is not connected')
}

fn missing_canvas_width(_ &NativeHandle) u32 {
	panic('web native adapter canvas_width is not connected')
}

fn missing_canvas_height(_ &NativeHandle) u32 {
	panic('web native adapter canvas_height is not connected')
}

fn missing_canvas_set_width(_ &NativeHandle, _ u32) {
	panic('web native adapter canvas_set_width is not connected')
}

fn missing_canvas_set_height(_ &NativeHandle, _ u32) {
	panic('web native adapter canvas_set_height is not connected')
}

fn missing_renderer_update_size(_ &NativeHandle, _ DrawableSize) {
	panic('web native adapter renderer_update_size is not connected')
}

fn missing_renderer_draw(_ &NativeHandle, _ &Scene) {
	panic('web native adapter renderer_draw is not connected')
}

fn missing_renderer_atlas(_ &NativeHandle) NativeHandle {
	panic('web native adapter renderer_atlas is not connected')
}

fn missing_renderer_dual_source_blending(_ &NativeHandle) bool {
	panic('web native adapter renderer_dual_source_blending is not connected')
}

fn missing_renderer_gpu_specs(_ &NativeHandle) ?GpuSpecs {
	panic('web native adapter renderer_gpu_specs is not connected')
}

fn missing_warn(_ &string) {
	panic('web native adapter warn is not connected')
}
