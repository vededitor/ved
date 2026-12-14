// Zed crates/ui/src/components/chip.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uichip

import ui
// Chips provide a container for an informative label.
//
// # Usage Example
// chip := new('This Chip')
pub struct Chip {
	label string
pub mut:
	label_color ?u32
	label_size f64 = 11
	icon ?string
	icon_color ?u32
	bg_color ?u32
	border_color ?u32
	height ?f64
	truncate bool
	tooltip ?u64
}
// Creates a new Chip component with the specified label.
pub fn new(label string) Chip { return Chip{label:label} }
// Sets the color of the label.
pub fn (mut c Chip) set_label_color(color u32) { c.label_color=color }
// Sets the size of the label.
pub fn (mut c Chip) set_label_size(size f64) { c.label_size=size }
// Sets an icon to display before the label.
pub fn (mut c Chip) set_icon(icon string) { c.icon=icon }
// Sets the color of the icon.
pub fn (mut c Chip) set_icon_color(color u32) { c.icon_color=color }
// Sets a custom background color for the callout content.
pub fn (mut c Chip) set_bg_color(color u32) { c.bg_color=color }
// Sets a custom border color for the chip.
pub fn (mut c Chip) set_border_color(color u32) { c.border_color=color }
// Sets a custom height for the chip.
pub fn (mut c Chip) set_height(height f64) { c.height=height }
// Allows the chip to shrink and truncate its label when space is limited.
pub fn (mut c Chip) set_truncate() { c.truncate=true }
pub fn (mut c Chip) set_tooltip(callback u64) { c.tooltip=callback }
pub struct Theme {
pub:
	text u32
	element_background u32
	border u32
	accent u32
	accent_tint u32
	buffer_font string
}
// Sibling icon catalog, text measurement and lazy tooltip host.
pub interface ChipHost {
	icon(name &string,color u32,frame ui.Rect) ui.Element
	measure(text &string,size f64,font &string) f64
	attach_tooltip(element ui.Element,callback u64) ui.Element
}
pub fn (c &Chip) render(frame ui.Rect,theme &Theme,host &ChipHost) ui.Element {
	height := c.height or { frame.height }
	mut x := 4.0
	mut children := []ui.Element{}
	if icon := c.icon {
		children << host.icon(&icon,c.icon_color or {theme.text},ui.rect(x,(height-12)/2,12,12))
		x+=14
	}
	natural_width := x+host.measure(&c.label,c.label_size,&theme.buffer_font)+4
	width := if c.truncate && natural_width>frame.width {frame.width} else {natural_width}
	children << ui.label('',c.label.clone(),ui.rect(x,0,width-x-4,height),ui.TextStyle{size:c.label_size,color:c.label_color or {theme.text},font_family:theme.buffer_font.clone()})
	el := ui.view(c.label.clone(),ui.rect(frame.x,frame.y,width,height),ui.BoxStyle{bg:c.bg_color or {theme.element_background},border_color:c.border_color or {theme.border},radius:4,border_left:1,border_right:1,border_top:1,border_bottom:1},children)
	if tooltip := c.tooltip { return host.attach_tooltip(el,tooltip) }
	return el
}
pub fn scope() string { return 'DataDisplay' }
pub fn description() string { return 'A small, compact label container used to display tags, statuses, or other short informative pieces of metadata, optionally with an icon.' }
pub fn preview(frame ui.Rect,theme &Theme,host &ChipHost) ui.Element {
	mut children := []ui.Element{}
	for i,title in ['Default','Customized Label Color','Customized Label Size','Customized Background Color'] {
		mut chip := new('Chip Example')
		match i {
			1 { chip.set_label_color(theme.accent) }
			2 { chip.set_label_color(theme.accent); chip.set_label_size(16) }
			3 { chip.set_bg_color(theme.accent_tint) }
			else {}
		}
		y:=f64(i)*48
		children << ui.label('',title,ui.rect(0,y,frame.width,20),ui.TextStyle{})
		children << chip.render(ui.rect(0,y+20,frame.width,24),theme,host)
	}
	return ui.view('chip-preview',frame,ui.BoxStyle{transparent:true},children)
}
