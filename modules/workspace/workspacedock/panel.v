// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

pub struct PanelApi {
pub:
	persistent_name         fn (&NativeResource) string             = missing_panel_name
	panel_key               fn (&NativeResource) string             = missing_panel_key
	focus_handle            fn (&NativeResource) FocusHandle        = missing_panel_focus
	activation_focus_handle fn (&NativeResource) ?FocusHandle       = default_activation_focus
	position                fn (&NativeResource) DockPosition       = missing_panel_position
	position_is_valid       fn (&NativeResource, DockPosition) bool = missing_valid_position
	set_position            fn (&NativeResource, DockPosition)      = missing_set_position
	default_size            fn (&NativeResource) f32                = missing_default_size
	min_size                fn (&NativeResource) ?f32               = default_min_size
	initial_size_state      fn (&NativeResource) PanelSizeState     = default_initial_size_state
	size_state_changed      fn (&NativeResource)                    = default_size_state_changed
	supports_flexible_size  fn (&NativeResource) bool               = default_supports_flexible
	has_flexible_size       fn (&NativeResource) bool               = default_has_flexible
	set_flexible_size       fn (&NativeResource, bool)              = default_set_flexible
	icon                    fn (&NativeResource) ?string            = missing_icon
	icon_tooltip            fn (&NativeResource) ?string            = missing_icon_tooltip
	toggle_action           fn (&NativeResource) Action             = missing_toggle_action
	icon_label              fn (&NativeResource) ?string            = default_icon_label
	is_zoomed               fn (&NativeResource) bool               = default_is_zoomed
	starts_open             fn (&NativeResource) bool               = default_starts_open
	set_zoomed              fn (&NativeResource, bool)              = default_set_zoomed
	set_active              fn (&NativeResource, bool)              = default_set_active
	pane                    fn (&NativeResource) ?u64               = default_pane
	remote_id               fn (&NativeResource) ?int               = default_remote_id
	activation_priority     fn (&NativeResource) u32                = missing_priority
	enabled                 fn (&NativeResource) bool               = default_enabled
	hide_button_setting     fn (&NativeResource) ?HideStatusItem    = default_hide_button_setting
}

fn missing_panel_name(_r &NativeResource) string {
	panic('workspacedock: missing Panel.persistent_name adapter')
}

fn missing_panel_key(_r &NativeResource) string {
	panic('workspacedock: missing Panel.panel_key adapter')
}

fn missing_panel_focus(_r &NativeResource) FocusHandle {
	panic('workspacedock: missing Panel.focus_handle adapter')
}

fn default_activation_focus(_r &NativeResource) ?FocusHandle { return none }

fn missing_panel_position(_r &NativeResource) DockPosition {
	panic('workspacedock: missing Panel.position adapter')
}

fn missing_valid_position(_r &NativeResource, _position DockPosition) bool {
	panic('workspacedock: missing Panel.position_is_valid adapter')
}

fn missing_set_position(_r &NativeResource, _position DockPosition) {
	panic('workspacedock: missing Panel.set_position adapter')
}

fn missing_default_size(_r &NativeResource) f32 {
	panic('workspacedock: missing Panel.default_size adapter')
}

fn default_min_size(_r &NativeResource) ?f32 { return none }

fn default_initial_size_state(_r &NativeResource) PanelSizeState { return PanelSizeState{} }

fn default_size_state_changed(_r &NativeResource) {}

fn default_supports_flexible(_r &NativeResource) bool { return false }

fn default_has_flexible(_r &NativeResource) bool { return false }

fn default_set_flexible(_r &NativeResource, _flexible bool) {}

fn missing_icon(_r &NativeResource) ?string { panic('workspacedock: missing Panel.icon adapter') }

fn missing_icon_tooltip(_r &NativeResource) ?string {
	panic('workspacedock: missing Panel.icon_tooltip adapter')
}

fn missing_toggle_action(_r &NativeResource) Action {
	panic('workspacedock: missing Panel.toggle_action adapter')
}

fn default_icon_label(_r &NativeResource) ?string { return none }

fn default_is_zoomed(_r &NativeResource) bool { return false }

fn default_starts_open(_r &NativeResource) bool { return false }

fn default_set_zoomed(_r &NativeResource, _zoomed bool) {}

fn default_set_active(_r &NativeResource, _active bool) {}

fn default_pane(_r &NativeResource) ?u64 { return none }

fn default_remote_id(_r &NativeResource) ?int { return none }

fn missing_priority(_r &NativeResource) u32 {
	panic('workspacedock: missing Panel.activation_priority adapter')
}

fn default_enabled(_r &NativeResource) bool { return true }

fn default_hide_button_setting(_r &NativeResource) ?HideStatusItem { return none }

pub fn (p &PanelHandle) panel_id() u64 { return p.owner.get().id }

pub fn (p &PanelHandle) persistent_name() string {
	s := p.owner.get()
	return s.api.persistent_name(&s.resource)
}

pub fn (p &PanelHandle) panel_key() string {
	s := p.owner.get()
	return s.api.panel_key(&s.resource)
}

pub fn (p &PanelHandle) panel_focus_handle() FocusHandle {
	s := p.owner.get()
	return s.api.focus_handle(&s.resource)
}

pub fn (p &PanelHandle) activation_focus_handle() FocusHandle {
	s := p.owner.get()
	return s.api.activation_focus_handle(&s.resource) or { p.panel_focus_handle() }
}

pub fn (p &PanelHandle) position() DockPosition {
	s := p.owner.get()
	return s.api.position(&s.resource)
}

pub fn (p &PanelHandle) position_is_valid(position DockPosition) bool {
	s := p.owner.get()
	return s.api.position_is_valid(&s.resource, position)
}

pub fn (p &PanelHandle) set_position(position DockPosition) {
	s := p.owner.get()
	s.api.set_position(&s.resource, position)
}

pub fn (p &PanelHandle) default_size() f32 {
	s := p.owner.get()
	return s.api.default_size(&s.resource)
}

pub fn (p &PanelHandle) min_size() ?f32 {
	s := p.owner.get()
	return s.api.min_size(&s.resource)
}

pub fn (p &PanelHandle) initial_size_state() PanelSizeState {
	s := p.owner.get()
	return s.api.initial_size_state(&s.resource)
}

pub fn (p &PanelHandle) size_state_changed() {
	s := p.owner.get()
	s.api.size_state_changed(&s.resource)
}

pub fn (p &PanelHandle) supports_flexible_size() bool {
	s := p.owner.get()
	return s.api.supports_flexible_size(&s.resource)
}

pub fn (p &PanelHandle) has_flexible_size() bool {
	s := p.owner.get()
	return s.api.has_flexible_size(&s.resource)
}

pub fn (p &PanelHandle) set_flexible_size(flexible bool) {
	s := p.owner.get()
	s.api.set_flexible_size(&s.resource, flexible)
}

pub fn (p &PanelHandle) icon() ?string {
	s := p.owner.get()
	return s.api.icon(&s.resource)
}

pub fn (p &PanelHandle) icon_tooltip() ?string {
	s := p.owner.get()
	return s.api.icon_tooltip(&s.resource)
}

pub fn (p &PanelHandle) toggle_action() Action {
	s := p.owner.get()
	return s.api.toggle_action(&s.resource)
}

pub fn (p &PanelHandle) icon_label() ?string {
	s := p.owner.get()
	return s.api.icon_label(&s.resource)
}

pub fn (p &PanelHandle) is_zoomed() bool {
	s := p.owner.get()
	return s.api.is_zoomed(&s.resource)
}

pub fn (p &PanelHandle) starts_open() bool {
	s := p.owner.get()
	return s.api.starts_open(&s.resource)
}

pub fn (p &PanelHandle) set_zoomed(zoomed bool) {
	s := p.owner.get()
	s.api.set_zoomed(&s.resource, zoomed)
}

pub fn (p &PanelHandle) set_active(active bool) {
	s := p.owner.get()
	s.api.set_active(&s.resource, active)
}

pub fn (p &PanelHandle) pane() ?u64 {
	s := p.owner.get()
	return s.api.pane(&s.resource)
}

pub fn (p &PanelHandle) remote_id() ?int {
	s := p.owner.get()
	return s.api.remote_id(&s.resource)
}

pub fn (p &PanelHandle) activation_priority() u32 {
	s := p.owner.get()
	return s.api.activation_priority(&s.resource)
}

pub fn (p &PanelHandle) enabled() bool {
	s := p.owner.get()
	return s.api.enabled(&s.resource)
}

pub fn (p &PanelHandle) hide_button_setting() ?HideStatusItem {
	s := p.owner.get()
	return s.api.hide_button_setting(&s.resource)
}

pub fn (p &PanelHandle) to_any() AnyView { return AnyView{ panel: p.clone() } }

pub fn (p &PanelHandle) is_type(key &string) bool { return p.owner.get().type_key == *key }

pub fn (p &PanelHandle) move_to_next_position() {
	current := p.position()
	mut found := false
	mut next := DockPosition.left
	for position in [DockPosition.left, .bottom, .right] {
		if !p.position_is_valid(position) { continue }
		if found {
			next = position
			break
		}
		if position == current { found = true }
	}
	p.set_position(next)
}
