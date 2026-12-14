// Zed crates/component/src/component_layout.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module componentlayout

import ui
pub struct Theme {
pub:
	text u32
	text_muted u32
	border u32
	surface u32
	rem f64 = 16
}
// A single example of a component.
pub struct ComponentExample {
pub:
	variant_name string
	element ui.Element
pub mut:
	description ?string
	width ?f64
}
pub fn single_example(variant_name string,element ui.Element) ComponentExample {
	return ComponentExample{variant_name:variant_name,element:element}
}
pub fn (mut example ComponentExample) set_description(description string) { example.description=description }
pub fn (mut example ComponentExample) set_width(width f64) { example.width=width }
// Owned render elements move into their final V UI parent.
pub fn (example ComponentExample) render(frame ui.Rect,theme Theme) ui.Element {
	width := example.width or { frame.width }
	mut children := []ui.Element{}
	y := 8.0
	children << ui.label('',example.variant_name.clone(),ui.rect(0,y,width,theme.rem+6),ui.TextStyle{size:theme.rem,color:theme.text})
	mut header := y+theme.rem+6
	if description := example.description {
		children << ui.label('',description,ui.rect(0,header,width,theme.rem),ui.TextStyle{size:theme.rem*0.875,color:theme.text_muted})
		header += theme.rem
	}
	header += 12
	element_width := example.element.frame.width
	element_height := example.element.frame.height
	height := if element_height+64>100 {element_height+64} else {100.0}
	// Diagonal surface pattern is supplied by the native renderer; use a
	// flat themed surface in the fallback V UI element.
	children << ui.view('',ui.rect(0,header,width,height),ui.BoxStyle{bg:theme.surface,radius:12,border_color:theme.border,border_left:1,border_right:1,border_top:1,border_bottom:1},[
		ui.view('',ui.rect((width-element_width)/2,(height-element_height)/2,element_width,element_height),ui.BoxStyle{transparent:true},[example.element])
	])
	return ui.view('',ui.rect(frame.x,frame.y,width,header+height),ui.BoxStyle{transparent:true},children)
}
// A group of component examples.
pub struct ComponentExampleGroup {
pub:
	examples []ComponentExample
pub mut:
	title ?string
	width ?f64
}
pub fn example_group(examples []ComponentExample) ComponentExampleGroup { return ComponentExampleGroup{examples:examples} }
pub fn example_group_with_title(title string,examples []ComponentExample) ComponentExampleGroup { return ComponentExampleGroup{title:title,examples:examples} }
pub fn (mut group ComponentExampleGroup) set_width(width f64) { group.width=width }
pub fn (group ComponentExampleGroup) render(frame ui.Rect,theme Theme) ui.Element {
	width := group.width or { frame.width }
	mut children := []ui.Element{}
	mut y := 0.0
	if title := group.title {
		children << ui.label('',title.to_upper(),ui.rect(0,16,width/2,18),ui.TextStyle{size:10,color:theme.text_muted})
		children << ui.view('',ui.rect(width/2+12,25,width/2-12,1),ui.BoxStyle{bg:theme.border},[])
		y=50
	}
	for example in group.examples {
		element := example.render(ui.rect(0,y,width,0),theme)
		y += element.frame.height+24
		children << element
	}
	return ui.view('',ui.rect(frame.x,frame.y,width,y),ui.BoxStyle{transparent:true},children)
}
