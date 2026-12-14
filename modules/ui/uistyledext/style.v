// Zed crates/ui/src/traits/styled_ext.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uistyledext

import ui
import modules.ui.uielevation

pub enum Direction {
	horizontal
	vertical
}
pub struct Theme {
pub:
	elevated_surface_background u32
	border u32
	border_variant u32
	surface_shadow ui.BoxShadow
	elevated_shadow ui.BoxShadow
	modal_shadow ui.BoxShadow
}
// Extends GPUI Styled with Zed-specific styling methods, represented here
// by V UI box and layout data.
// gate on rust-analyzer so rust-analyzer never needs to expand this macro, it takes up to 10 seconds to expand due to inefficiencies in rust-analyzers proc-macro srv
// V does not need the Rust reflection macro.
pub struct StyledExt {
pub mut:
	direction Direction
	flex bool
	center_items bool
	box ui.BoxStyle
}
fn (mut s StyledExt) elevated(theme Theme,index uielevation.ElevationIndex,borderless bool) {
	shadow := match index {
		.surface { theme.surface_shadow }
		.elevated_surface { theme.elevated_shadow }
		.modal_surface { theme.modal_shadow }
		else { ui.BoxShadow{} }
	}
	width := if borderless {0.0} else {1.0}
	s.box=ui.BoxStyle{...s.box,bg:theme.elevated_surface_background,radius:8,border_color:theme.border_variant,border_left:width,border_right:width,border_top:width,border_bottom:width,shadow:shadow}
}
// Horizontally stacks elements.
//
// Sets flex(), flex_row(), items_center()
pub fn (mut s StyledExt) h_flex() { s.flex=true; s.direction=.horizontal; s.center_items=true }
// Vertically stacks elements.
//
// Sets flex(), flex_col()
pub fn (mut s StyledExt) v_flex() { s.flex=true; s.direction=.vertical }
// The Surface elevation level, located above the app background, is the standard level for all elements
//
// Sets bg(), rounded_lg(), border(), border_color(), shadow()
//
// Example Elements: Title Bar, Panel, Tab Bar, Editor
pub fn (mut s StyledExt) elevation_1(theme Theme) { s.elevated(theme,.surface,false) }
// See elevation_1.
//
// Renders a borderless version elevation_1.
pub fn (mut s StyledExt) elevation_1_borderless(theme Theme) { s.elevated(theme,.surface,true) }
// Non-Modal Elevated Surfaces appear above the Surface layer and is used for things that should appear above most UI elements like an editor or panel, but not elements like popovers, context menus, modals, etc.
//
// Sets bg(), rounded_lg(), border(), border_color(), shadow()
//
// Examples: Notifications, Palettes, Detached/Floating Windows, Detached/Floating Panels
pub fn (mut s StyledExt) elevation_2(theme Theme) { s.elevated(theme,.elevated_surface,false) }
// See elevation_2.
//
// Renders a borderless version elevation_2.
pub fn (mut s StyledExt) elevation_2_borderless(theme Theme) { s.elevated(theme,.elevated_surface,true) }
// Modal Surfaces are used for elements that should appear above all other UI elements and are located above the wash layer. This is the maximum elevation at which UI elements can be rendered in their default state.
// Elements rendered at this layer should have an enforced behavior: Any interaction outside of the modal will either dismiss the modal or prompt an action (Save your progress, etc) then dismiss the modal.
//
// If the element does not have this behavior, it should be rendered at the Elevated Surface layer.
//
// Sets bg(), rounded_lg(), border(), border_color(), shadow()
//
// Examples: Settings Modal, Channel Management, Wizards/Setup UI, Dialogs
pub fn (mut s StyledExt) elevation_3(theme Theme) { s.elevated(theme,.modal_surface,false) }
// See elevation_3.
//
// Renders a borderless version elevation_3.
pub fn (mut s StyledExt) elevation_3_borderless(theme Theme) { s.elevated(theme,.modal_surface,true) }
// The theme's primary border color.
pub fn (mut s StyledExt) border_primary(theme Theme) { s.box=ui.BoxStyle{...s.box,border_color:theme.border} }
// The theme's secondary or muted border color.
pub fn (mut s StyledExt) border_muted(theme Theme) { s.box=ui.BoxStyle{...s.box,border_color:theme.border_variant} }
// Sets the background color to red for debugging when building UI.
pub fn (mut s StyledExt) debug_bg_red() { s.box=ui.BoxStyle{...s.box,bg:0xff0000} }
// Sets the background color to green for debugging when building UI.
pub fn (mut s StyledExt) debug_bg_green() { s.box=ui.BoxStyle{...s.box,bg:0x00ff00} }
// Sets the background color to blue for debugging when building UI.
pub fn (mut s StyledExt) debug_bg_blue() { s.box=ui.BoxStyle{...s.box,bg:0x0000ff} }
// Sets the background color to yellow for debugging when building UI.
pub fn (mut s StyledExt) debug_bg_yellow() { s.box=ui.BoxStyle{...s.box,bg:0xffff00} }
// Sets the background color to cyan for debugging when building UI.
pub fn (mut s StyledExt) debug_bg_cyan() { s.box=ui.BoxStyle{...s.box,bg:0x00ffaa} }
// Sets the background color to magenta for debugging when building UI.
pub fn (mut s StyledExt) debug_bg_magenta() { s.box=ui.BoxStyle{...s.box,bg:0xff00ff} }
// Frame placement is delegated to the V UI layout host.
