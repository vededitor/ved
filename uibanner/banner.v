// Zed crates/ui/src/components/banner.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1194.
module uibanner

import ui

pub enum Severity { info success warning error }
pub struct Theme {
pub:
	muted u32
	info_background u32
	border u32
	success u32
	warning u32
	warning_background u32
	warning_border u32
	error_color u32
	surface u32
}
pub struct Appearance { pub: icon string; icon_color u32; background u32; border u32 }
// Banners provide informative and brief messages without interrupting the user.
// This component offers four severity levels that can be used depending on the message.
//
// Usage example (V UI):
// mut banner := new()
// banner.severity(.success)
// banner.child(ui.label('', 'This is a success message', ui.rect(0,0,240,24), ui.TextStyle{}))
// banner.action_slot(ui.label('learn-more', 'Learn More ↗', ui.rect(0,0,100,24), ui.TextStyle{}))
pub struct Banner {
mut:
	level Severity
	children []ui.Element
	action ?ui.Element
	wrap bool
}
// Creates a new Banner component with default styling.
pub fn new() Banner { return Banner{} }
// Sets the severity of the banner.
pub fn (mut banner Banner) severity(level Severity) { banner.level = level }
// A slot for actions, such as CTA or dismissal buttons.
pub fn (mut banner Banner) action_slot(element ui.Element) { banner.action = element }
// Sets whether the banner content should wrap.
pub fn (mut banner Banner) wrap_content(wrap bool) { banner.wrap = wrap }
pub fn (mut banner Banner) child(element ui.Element) { banner.children << element }
pub fn (mut banner Banner) extend(elements []ui.Element) {
	mut remaining := elements
	remaining.reverse_in_place()
	for remaining.len > 0 { banner.children << remaining.pop() }
}
fn blend(color u32, base u32, opacity f64) u32 {
	mut out := u32(0)
	for shift in [0,8,16] {
		fg := f64((color >> shift) & 255)
		bg := f64((base >> shift) & 255)
		out |= u32(fg * opacity + bg * (1 - opacity)) << shift
	}
	return out
}
pub fn appearance(level Severity, theme Theme) Appearance {
	return match level {
		.info { Appearance{icon: 'ⓘ', icon_color: theme.muted, background: blend(theme.info_background,theme.surface,0.5), border: blend(theme.border,theme.surface,0.5)} }
		.success { Appearance{icon: '✓', icon_color: theme.success, background: blend(theme.success,theme.surface,0.1), border: blend(theme.success,theme.surface,0.2)} }
		.warning { Appearance{icon: '⚠', icon_color: theme.warning, background: blend(theme.warning_background,theme.surface,0.5), border: blend(theme.warning_border,theme.surface,0.4)} }
		.error { Appearance{icon: '⊗', icon_color: theme.error_color, background: blend(theme.error_color,theme.surface,0.1), border: blend(theme.error_color,theme.surface,0.2)} }
	}
}
pub fn (banner Banner) render(frame ui.Rect, theme Theme, line_height f64) ui.Element {
	style := appearance(banner.level, theme)
	mut action_elements := []ui.Element{}
	mut action_width := f64(0)
	mut action_height := f64(0)
	if action := banner.action {
		action_width = action.frame.width + 4
		action_height = action.frame.height
		action_elements << action
	}
	mut children := [ui.label('', style.icon, ui.rect(8, 2, 18, line_height), ui.TextStyle{color: style.icon_color, size: 12, align: .center})]
	mut x := f64(32)
	mut y := f64(2)
	mut row_height := line_height
	mut remaining := banner.children
	remaining.reverse_in_place()
	for remaining.len > 0 {
		item := remaining.pop()
		width := item.frame.width
		height := item.frame.height
		if banner.wrap && x > 32 && x + width > frame.width - action_width - 8 {
			x = 32
			y += row_height
			row_height = line_height
		}
		children << ui.view('', ui.rect(x,y,width,height), ui.BoxStyle{transparent: true}, [item])
		x += width
		if height > row_height { row_height = height }
	}
	mut height := y + row_height + 2
	if action_height + 4 > height { height = action_height + 4 }
	if action_elements.len > 0 {
		children << ui.view('', ui.rect(frame.width - action_width, 2, action_width, action_height), ui.BoxStyle{transparent: true}, action_elements)
	}
	return ui.view('banner', ui.rect(frame.x,frame.y,frame.width,height), ui.BoxStyle{bg: style.background, border_color: style.border, border_left: 1, border_right: 1, border_top: 1, border_bottom: 1, radius: 4}, children)
}
pub fn scope() string { return 'DataDisplay' }
pub fn description() string {
	return 'A non-blocking, severity-aware message strip used to surface informative, success, warning, or error messages without interrupting the user.'
}
fn example(frame ui.Rect, level Severity, message string, action_id string, action_label string, theme Theme) ui.Element {
	mut banner := new()
	banner.severity(level)
	banner.child(ui.label('', message, ui.rect(0,0,frame.width-160,24), ui.TextStyle{}))
	if action_id.len > 0 { banner.action_slot(ui.Element{kind: .button, id: action_id.clone(), action_id: action_id, text: action_label, frame: ui.rect(0,0,112,24), enabled: true}) }
	return banner.render(frame,theme,24)
}
pub fn preview(frame ui.Rect, theme Theme) ui.Element {
	return ui.view('banner-preview', frame, ui.BoxStyle{transparent: true}, [
		ui.label('', 'Default', ui.rect(0,0,frame.width,20),ui.TextStyle{}),
		example(ui.rect(0,20,frame.width,28),.info,'This is a default banner with no customization','','',theme),
		ui.label('', 'Info', ui.rect(0,56,frame.width,20),ui.TextStyle{}),
		example(ui.rect(0,76,frame.width,28),.info,'This is an informational message','learn-more','Learn More ↗',theme),
		ui.label('', 'Success', ui.rect(0,112,frame.width,20),ui.TextStyle{}),
		example(ui.rect(0,132,frame.width,28),.success,'Operation completed successfully','dismiss','Dismiss',theme),
		ui.label('', 'Warning', ui.rect(0,168,frame.width,20),ui.TextStyle{}),
		example(ui.rect(0,188,frame.width,28),.warning,'Your settings file uses deprecated settings','update','Update Settings',theme),
		ui.label('', 'Error', ui.rect(0,224,frame.width,20),ui.TextStyle{}),
		example(ui.rect(0,244,frame.width,28),.error,'Connection error: unable to connect to server','reconnect','Retry',theme)
	])
}
