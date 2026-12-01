// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

// Required native contracts and optional methods retain typed arguments/results.
// The default_* functions are the exact source default bodies for backend delegation.

pub interface Platform {
	platform_info() PlatformInfo
	background_executor() BackgroundExecutor
	foreground_executor() ForegroundExecutor
	text_system() SharedService[PlatformTextSystem]
	run(on_finish_launching OnceCallback)
	quit()
	set_initial_windowing(request WindowingRequest)
	request_windowing(request WindowingRequest) Task[Unit]
	restart(binary_path ?string, arguments []string)
	activate(ignoring_other_apps bool)
	set_activation_policy(policy ActivationPolicy)
	hide()
	hide_other_apps()
	unhide_other_apps()
	displays() []SharedService[PlatformDisplay]
	primary_display() ?SharedService[PlatformDisplay]
	on_displays_changed(callback OwnedCallback[Unit, Unit])
	active_window() ?WindowHandle
	window_stack() ?[]WindowHandle
	is_screen_capture_supported() bool
	screen_capture_sources() Task[[]SharedService[ScreenCaptureSource]]
	open_window(handle WindowHandle, options WindowParams) !PlatformWindow
	window_appearance() WindowAppearance
	set_window_appearance(appearance ?WindowAppearance)
	button_layout() ?WindowButtonLayout
	text_scale_factor() f32
	on_text_scale_factor_change(callback OwnedCallback[Unit, Unit])
	open_url(url &string)
	on_open_urls(callback OwnedCallback[[]string, Unit])
	register_url_scheme(url &string) Task[Unit]
	prompt_for_paths(options PathPromptOptions) Task[?[]string]
	prompt_for_new_path(directory &string, suggested_name ?&string) Task[?string]
	can_select_mixed_files_and_dirs() bool
	reveal_path(path &string)
	open_with_system(path &string)
	on_quit(callback OwnedCallback[Unit, bool])
	on_reopen(callback OwnedCallback[Unit, Unit])
	on_system_sleep(callback OwnedCallback[Unit, Unit])
	on_system_wake(callback OwnedCallback[Unit, Unit])
	on_app_lifecycle(callback OwnedCallback[AppLifecyclePhase, Unit])
	on_memory_warning(callback OwnedCallback[Unit, Unit])
	gestures() ?SharedService[PlatformGestures]
	set_menus(menus []Menu, keymap &Keymap)
	get_menus() ?[]OwnedMenu
	set_dock_menu(menu []MenuItem, keymap &Keymap)
	perform_dock_menu_action(action int)
	add_recent_document(path &string)
	update_jump_list(menus []MenuItem, entries [][]string) Task[[][]string]
	on_app_menu_action(callback OwnedCallback[&Action, Unit])
	on_will_open_app_menu(callback OwnedCallback[Unit, Unit])
	on_validate_app_menu_command(callback OwnedCallback[&Action, bool])
	debug_state() string
	thermal_state() ThermalState
	on_thermal_state_change(callback OwnedCallback[Unit, Unit])
	prevent_idle_sleep(reason &string) Task[ActivityGuard]
	power_mode() PowerMode
	on_power_mode_change(callback OwnedCallback[Unit, Unit])
	set_app_identity(identifier &string, name &string)
	show_system_notification(notification SystemNotification)
	dismiss_system_notification(tag &string) Task[Unit]
	on_system_notification_response(callback OwnedCallback[SystemNotificationResponse, Unit])
	compositor_name() string
	graphical_environment() ?GraphicalEnvironment
	app_path() !string
	path_for_auxiliary_executable(name &string) !string
	set_cursor_style(style CursorStyle)
	hide_cursor_until_mouse_moves()
	is_cursor_visible() bool
	should_auto_hide_scrollbars() bool
	read_from_clipboard() ?ClipboardItem
	write_to_clipboard(item ClipboardItem)
	read_from_clipboard_async() Task[ClipboardReadResult]
	read_from_primary() ?ClipboardItem
	write_to_primary(item ClipboardItem)
	read_from_find_pasteboard() ?ClipboardItem
	write_to_find_pasteboard(item ClipboardItem)
	write_credentials(url &string, username &string, password &[]u8) Task[Unit]
	write_credentials_if_not_exists(url &string, username &string, password &[]u8) Task[bool]
	read_credentials(url &string) Task[?Credentials]
	delete_credentials(url &string) Task[Unit]
	keyboard_layout() PlatformKeyboardLayout
	keyboard_mapper() SharedService[PlatformKeyboardMapper]
	on_keyboard_layout_change(callback OwnedCallback[Unit, Unit])
}

pub interface PlatformWindow {
	bounds() Bounds
	is_maximized() bool
	window_bounds() WindowBounds
	content_size() Size
	visual_viewport_bounds() Bounds
	on_visual_viewport_changed(callback OwnedCallback[Unit, Unit])
	prepare_frame() bool
	scale_factor() f32
	appearance() WindowAppearance
	display() ?SharedService[PlatformDisplay]
	mouse_position() Point
	modifiers() Modifiers
	capslock() Capslock
	prompt(level PromptLevel, msg &string, detail ?&string, answers &[]PromptButton) ?Task[int]
	activate()
	request_attention()
	is_active() bool
	visibility() WindowVisibility
	is_hovered() bool
	background_appearance() WindowBackgroundAppearance
	set_background_appearance(background_appearance WindowBackgroundAppearance)
	minimize()
	zoom()
	toggle_fullscreen()
	is_fullscreen() bool
	debug_state() string
	frame_waker() ?SharedCallback[Unit, Unit]
	on_request_frame(callback OwnedCallback[RequestFrameOptions, Unit])
	on_input(callback OwnedCallback[PlatformInput, DispatchEventResult])
	on_active_status_change(callback OwnedCallback[bool, Unit])
	on_visibility_change(callback OwnedCallback[WindowVisibility, Unit])
	on_hover_status_change(callback OwnedCallback[bool, Unit])
	on_resize(callback OwnedCallback[ResizeRequest, Unit])
	on_moved(callback OwnedCallback[Unit, Unit])
	on_display_changed(callback OwnedCallback[Unit, Unit])
	on_should_close(callback OwnedCallback[Unit, bool])
	on_hit_test_window_control(callback OwnedCallback[Unit, WindowControlHit])
	on_close(callback OnceCallback)
	attach_native_view(id NativeViewId, view NativeViewPointer) ?NativeLease
	set_focused_native_view(id ?NativeViewId)
	on_hit_test_native_view(callback OwnedCallback[Point, NativeViewHit])
	on_native_view_focused(callback OwnedCallback[NativeViewId, Unit])
	on_key_down_before_native_view(callback OwnedCallback[KeyDownEvent, bool])
	on_appearance_changed(callback OwnedCallback[Unit, Unit])
	on_button_layout_changed(callback OwnedCallback[Unit, Unit])
	draw(scene &Scene)
	schedule_frame()
	sprite_atlas() SharedService[PlatformAtlas]
	is_subpixel_rendering_supported() bool
	get_title() string
	tabbed_windows() ?[]SystemWindowTab
	tab_bar_visible() bool
	set_document_path(path ?&string)
	toggle_simple_fullscreen()
	is_simple_fullscreen() bool
	set_traffic_light_position(position Point)
	set_native_titlebar_visibility(visible bool)
	show_character_palette()
	titlebar_double_click(is_resizable bool, is_minimizable bool)
	on_move_tab_to_new_window(callback OwnedCallback[Unit, Unit])
	on_merge_all_windows(callback OwnedCallback[Unit, Unit])
	on_select_previous_tab(callback OwnedCallback[Unit, Unit])
	on_select_next_tab(callback OwnedCallback[Unit, Unit])
	on_toggle_tab_bar(callback OwnedCallback[Unit, Unit])
	merge_all_windows()
	move_tab_to_new_window()
	toggle_window_tab_overview()
	set_tabbing_identifier(identifier ?string)
	native_window_state() ?[]u8
	restore_native_window_state(state &[]u8)
	get_raw_handle() RawWindowHandle
	inner_window_bounds() WindowBounds
	request_decorations(decorations WindowDecorations)
	show_window_menu(position Point)
	start_window_move()
	can_start_external_drag() bool
	start_external_drag(payload &ExternalDragPayload) bool
	start_window_resize(edge ResizeEdge)
	set_exclusive_zone(zone f32)
	set_exclusive_edge(edge u32)
	set_input_region(region ?&[]Bounds)
	window_decorations() Decorations
	window_controls() WindowControls
	set_client_inset(inset f32)
	set_client_corner_radii(radii Corners)
	gpu_specs() ?GpuSpecs
	update_ime_position(bounds Bounds)
	insets() WindowInsets
	on_insets_changed(callback OwnedCallback[WindowInsets, Unit])
	set_back_handler(callback OwnedCallback[Unit, Unit])
	set_back_enabled(enabled bool)
	show_soft_keyboard()
	hide_soft_keyboard()
	text_input_state_changed(change TextInputStateChange)
	play_system_bell()
	a11y_init(callbacks A11yCallbacks)
	a11y_tree_update(tree_update TreeUpdate)
	a11y_update_window_bounds()
mut:
	resize(size Size)
	set_input_handler(input_handler PlatformInputHandler)
	take_input_handler() ?PlatformInputHandler
	set_text_input_configuration(configuration TextInputConfiguration)
	set_title(title &string)
	set_edited(edited bool)
	set_app_id(app_id &string)
	map_window() !
	as_test() ?&TestWindow
}

pub interface PlatformDisplay {
	id() DisplayId
	uuid() !string
	bounds() Bounds
	refresh_interval() ?Duration
	visible_bounds() Bounds
	default_bounds() Bounds
}

pub interface ScreenCaptureSource {
	metadata() !SourceMetadata
	stream(foreground_executor &ForegroundExecutor, frame_callback OwnedCallback[ScreenCaptureFrame, Unit]) Task[ScreenCaptureStream]
}

pub interface ScreenCaptureStream {
	metadata() !SourceMetadata
}

pub interface PlatformDispatcher {
	is_main_thread() bool
	dispatch(runnable RunnableVariant, priority Priority)
	dispatch_on_main_thread(runnable RunnableVariant, priority Priority)
	dispatch_after(duration Duration, runnable RunnableVariant)
	dispatch_on_main_thread_when_idle(runnable RunnableVariant, timeout ?Duration)
	idle_time_remaining() ?Duration
	spawn_realtime(f OnceCallback)
	now() Instant
	increase_timer_resolution() TimerResolutionGuard
	prevent_app_nap(reason &string) ActivityGuard
	as_test() ?&TestDispatcher
	as_threaded() ?&ThreadedDispatcher
}

pub interface PlatformTextSystem {
	add_fonts(fonts [][]u8) !
	set_missing_glyph_sink(sink ?SharedService[MissingGlyphSink])
	all_font_names() []string
	font_id(descriptor &Font) !FontId
	prewarm_fonts(font_ids &[]FontId)
	font_metrics(font_id FontId) FontMetrics
	typographic_bounds(font_id FontId, glyph_id GlyphId) !Bounds
	advance(font_id FontId, glyph_id GlyphId) !Size
	glyph_for_char(font_id FontId, ch rune) ?GlyphId
	glyph_raster_bounds(params &RenderGlyphParams) !DeviceBounds
	rasterize_glyph(params &RenderGlyphParams, raster_bounds DeviceBounds) !RasterizedGlyph
	layout_line(text &string, font_size f32, runs &[]FontRun) LineLayout
	recommended_rendering_mode(font_id FontId, font_size f32) TextRenderingMode
	glyph_dilation_for_color(color Hsla) u8
}

pub interface PlatformHeadlessRenderer {
	sprite_atlas() SharedService[PlatformAtlas]
mut:
	render_scene_to_image(scene &Scene, size DeviceSize) !Frame
	render_scene(scene &Scene, size DeviceSize) !
}
