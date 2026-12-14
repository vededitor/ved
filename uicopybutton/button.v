// Zed crates/ui/src/components/button/copy_button.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uicopybutton

import ui
pub const copied_state_duration_ms = i64(2000)
pub struct CopyButtonState {
mut:
	copied_at ?i64
}
pub fn (s &CopyButtonState) is_copied(now_ms i64) bool {
	if at := s.copied_at { return now_ms - at < copied_state_duration_ms }
	return false
}
pub fn (mut s CopyButtonState) mark_copied(now_ms i64) { s.copied_at = now_ms }
pub enum IconSize {
	xsmall
	small
	medium
	xlarge
}
pub struct CopyButton {
pub:
	id string
	message string
pub mut:
	icon_size IconSize = .small
	disabled bool
	tooltip_label string = 'Copy'
	visible_on_hover ?string
	custom_on_click ?u64
}
pub fn new(id string, message string) CopyButton {
	return CopyButton{id: id, message: message}
}
// V UI application owns keyed state, icon rendering, callbacks and timers.
pub interface CopyHost {
	now_ms() i64
	state(id &string) CopyButtonState
	hovered(group &string) bool
	icon_button(id &string, icon &string, color u32, size IconSize, disabled bool, tooltip &string, frame ui.Rect) ui.Element
mut:
	save_state(id &string, state CopyButtonState)
	invoke(callback u64)
	stop_propagation()
	write_clipboard(message string)
	notify_after(id &string, delay_ms i64)
}
pub fn (b &CopyButton) click(mut host CopyHost) {
	if b.disabled { return }
	mut state := host.state(&b.id)
	state.mark_copied(host.now_ms())
	host.save_state(&b.id, state)
	if callback := b.custom_on_click { host.invoke(callback) } else {
		host.stop_propagation()
		host.write_clipboard(b.message.clone())
	}
	host.notify_after(&b.id, copied_state_duration_ms)
}
pub fn (b &CopyButton) render(frame ui.Rect, host &CopyHost) ui.Element {
	if group := b.visible_on_hover {
		if !host.hovered(&group) { return ui.view('', frame, ui.BoxStyle{transparent: true}, []) }
	}
	state := host.state(&b.id)
	copied := state.is_copied(host.now_ms())
	icon := if copied { 'Check' } else { 'Copy' }
	color := if copied { u32(0x66bb77) } else { u32(0x999999) }
	tooltip := if copied { 'Copied!' } else { b.tooltip_label.clone() }
	return host.icon_button(&b.id, &icon, color, b.icon_size, b.disabled, &tooltip, frame)
}
pub fn scope() string { return 'Input' }
pub fn description() string { return 'An icon button that encapsulates the logic to copy a string into the clipboard.' }
pub fn preview(frame ui.Rect, host &CopyHost) ui.Element {
	label := "Here's an example label"
	mut children := []ui.Element{}
	for i, heading in ['Default', 'Multiple Icon Sizes', 'Custom Tooltip Label', 'Visible On Hover'] {
		y := f64(i) * 50
		children << ui.label('', heading, ui.rect(0, y, frame.width, 20), ui.TextStyle{})
		children << ui.label('', label, ui.rect(0, y + 20, 180, 24), ui.TextStyle{size: 12})
		match i {
			0 { b := new('preview-default', label); children << b.render(ui.rect(180, y+20, 24,24), host) }
			1 {
				for j, size in [IconSize.xsmall, .medium, .xlarge] {
					mut b := new('preview-size-${j}', label)
					b.icon_size = size
					children << b.render(ui.rect(180+f64(j)*32,y+20,32,24),host)
				}
			}
			2 {
				mut b := new('preview-tooltip', label)
				b.tooltip_label = 'Custom tooltip label'
				children << b.render(ui.rect(180,y+20,24,24),host)
			}
			else {
				mut b := new('preview-hover',label)
				b.visible_on_hover = 'container'
				children << b.render(ui.rect(180,y+20,24,24),host)
			}
		}
	}
	return ui.view('copy-button-preview',frame,ui.BoxStyle{transparent:true},children)
}
