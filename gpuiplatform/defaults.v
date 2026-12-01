// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

pub fn default_platform_set_initial_windowing(request WindowingRequest) {
	_ = request
}

pub fn default_platform_set_activation_policy(policy ActivationPolicy) {
	_ = policy
}

pub fn default_platform_window_stack() ?[]WindowHandle {
	return none
}

pub fn default_platform_is_screen_capture_supported() bool {
	return false
}

pub fn default_platform_set_window_appearance(appearance ?WindowAppearance) {
	_ = appearance
}

pub fn default_platform_button_layout() ?WindowButtonLayout {
	return none
}

pub fn default_platform_text_scale_factor() f32 {
	return 1.0
}

pub fn default_platform_on_text_scale_factor_change(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_on_app_lifecycle(callback OwnedCallback[AppLifecyclePhase, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_on_memory_warning(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_gestures() ?SharedService[PlatformGestures] {
	return none
}

pub fn default_platform_get_menus() ?[]OwnedMenu {
	return none
}

pub fn default_platform_perform_dock_menu_action(action int) {
	_ = action
}

pub fn default_platform_add_recent_document(path &string) {
	_ = path
}

pub fn default_platform_debug_state() string {
	return 'null'
}

pub fn default_platform_power_mode() PowerMode {
	return .unknown
}

pub fn default_platform_on_power_mode_change(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_set_app_identity(identifier &string, name &string) {
	drop_owned(identifier)
	_ = name
}

pub fn default_platform_show_system_notification(notification SystemNotification) {
	drop_owned(notification)
}

pub fn default_platform_dismiss_system_notification(tag &string) Task[Unit] {
	return ready_task(Unit{})
}

pub fn default_platform_on_system_notification_response(callback OwnedCallback[SystemNotificationResponse, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_compositor_name() string {
	return ''
}

pub fn default_platform_graphical_environment() ?GraphicalEnvironment {
	return none
}

pub fn default_platform_window_on_visual_viewport_changed(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_prepare_frame() bool {
	return false
}

pub fn default_platform_window_set_text_input_configuration(configuration TextInputConfiguration) {
	_ = configuration
}

pub fn default_platform_window_request_attention() {
}

pub fn default_platform_window_debug_state() string {
	return 'null'
}

pub fn default_platform_window_frame_waker() ?SharedCallback[Unit, Unit] {
	return none
}

pub fn default_platform_window_attach_native_view(id NativeViewId, view NativeViewPointer) ?NativeLease {
	return none
}

pub fn default_platform_window_set_focused_native_view(id ?NativeViewId) {
	_ = id
}

pub fn default_platform_window_on_hit_test_native_view(callback OwnedCallback[Point, NativeViewHit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_native_view_focused(callback OwnedCallback[NativeViewId, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_key_down_before_native_view(callback OwnedCallback[KeyDownEvent, bool]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_button_layout_changed(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_schedule_frame() {
}

pub fn default_platform_window_get_title() string {
	return ''
}

pub fn default_platform_window_tabbed_windows() ?[]SystemWindowTab {
	return none
}

pub fn default_platform_window_tab_bar_visible() bool {
	return false
}

pub fn default_platform_window_set_edited(edited bool) {
	_ = edited
}

pub fn default_platform_window_set_document_path(path ?&string) {
	_ = path
}

pub fn default_platform_window_toggle_simple_fullscreen() {
}

pub fn default_platform_window_is_simple_fullscreen() bool {
	return false
}

pub fn default_platform_window_set_traffic_light_position(position Point) {
	_ = position
}

pub fn default_platform_window_set_native_titlebar_visibility(visible bool) {
	_ = visible
}

pub fn default_platform_window_show_character_palette() {
}

pub fn default_platform_window_titlebar_double_click(is_resizable bool, is_minimizable bool) {
	_ = is_resizable
	_ = is_minimizable
}

pub fn default_platform_window_on_move_tab_to_new_window(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_merge_all_windows(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_select_previous_tab(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_select_next_tab(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_on_toggle_tab_bar(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_merge_all_windows() {
}

pub fn default_platform_window_move_tab_to_new_window() {
}

pub fn default_platform_window_toggle_window_tab_overview() {
}

pub fn default_platform_window_set_tabbing_identifier(identifier ?string) {
	drop_owned(identifier)
}

pub fn default_platform_window_native_window_state() ?[]u8 {
	return none
}

pub fn default_platform_window_restore_native_window_state(state &[]u8) {
	_ = state
}

pub fn default_platform_window_request_decorations(decorations WindowDecorations) {
	_ = decorations
}

pub fn default_platform_window_show_window_menu(position Point) {
	_ = position
}

pub fn default_platform_window_start_window_move() {
}

pub fn default_platform_window_can_start_external_drag() bool {
	return false
}

pub fn default_platform_window_start_external_drag(payload &ExternalDragPayload) bool {
	return false
}

pub fn default_platform_window_start_window_resize(edge ResizeEdge) {
	_ = edge
}

pub fn default_platform_window_set_exclusive_zone(zone f32) {
	_ = zone
}

pub fn default_platform_window_set_exclusive_edge(edge u32) {
	_ = edge
}

pub fn default_platform_window_set_input_region(region ?&[]Bounds) {
	_ = region
}

pub fn default_platform_window_window_decorations() Decorations {
	return Decorations{}
}

pub fn default_platform_window_set_app_id(app_id &string) {
	_ = app_id
}

pub fn default_platform_window_map_window() ! {
}

pub fn default_platform_window_window_controls() WindowControls {
	return WindowControls{}
}

pub fn default_platform_window_set_client_inset(inset f32) {
	_ = inset
}

pub fn default_platform_window_set_client_corner_radii(radii Corners) {
	_ = radii
}

pub fn default_platform_window_insets() WindowInsets {
	return WindowInsets{}
}

pub fn default_platform_window_on_insets_changed(callback OwnedCallback[WindowInsets, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_set_back_handler(callback OwnedCallback[Unit, Unit]) {
	cancel_callback(callback)
}

pub fn default_platform_window_set_back_enabled(enabled bool) {
	_ = enabled
}

pub fn default_platform_window_show_soft_keyboard() {
}

pub fn default_platform_window_hide_soft_keyboard() {
}

pub fn default_platform_window_text_input_state_changed(change TextInputStateChange) {
	_ = change
}

pub fn default_platform_window_play_system_bell() {
}

pub fn default_platform_window_a11y_init(callbacks A11yCallbacks) {
	drop_a11y_callbacks(callbacks)
}

pub fn default_platform_window_a11y_tree_update(tree_update TreeUpdate) {
	drop_owned(tree_update)
}

pub fn default_platform_window_a11y_update_window_bounds() {
}

pub fn default_platform_window_as_test() ?&TestWindow {
	return none
}

pub fn default_platform_dispatcher_idle_time_remaining() ?Duration {
	return none
}

pub fn default_platform_dispatcher_as_test() ?&TestDispatcher {
	return none
}

pub fn default_platform_dispatcher_as_threaded() ?&ThreadedDispatcher {
	return none
}

pub fn default_platform_text_system_set_missing_glyph_sink(sink ?SharedService[MissingGlyphSink]) {
	drop_owned(sink)
}

pub fn default_platform_text_system_prewarm_fonts(font_ids &[]FontId) {
	_ = font_ids
}

pub fn default_platform_text_system_glyph_dilation_for_color(color Hsla) u8 {
	return 0
}
