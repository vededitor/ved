// SPDX-License-Identifier: Apache-2.0
module windowpositioningexample

import ui

pub struct Display {
pub:
 id u64
 bounds ui.Rect
}

pub struct WindowOptions {
pub:
 // Set the window bounds in screen coordinates.
 bounds ui.Rect
 // Specify the display to create the window on the correct screen.
 display_id u64
 transparent bool = true
 focus bool
 show bool = true
 popup bool = true
 movable bool
 titlebar bool
}

pub struct WindowContent {
pub:
 text string
 bounds ui.Rect
 bg u32
}

pub struct WindowSpec {
pub:
 options WindowOptions
 content WindowContent
}

pub fn build_window_options(display_id u64, bounds ui.Rect) WindowOptions {
 return WindowOptions{display_id: display_id, bounds: bounds}
}

fn window_spec(display u64, label string, x f64, y f64, bg u32) WindowSpec {
 bounds := ui.rect(x,y,350,75)
 return WindowSpec{
  options:build_window_options(display,bounds)
  content:WindowContent{text:'${label} ${display}',bounds:bounds,bg:bg}
 }
}

// Create windows at each corner, edge center and screen center.
pub fn positions(screen Display) []WindowSpec {
 b := screen.bounds
 left := b.x + 150
 right := b.x + b.width - 350 - 150
 top := b.y + 150
 bottom := b.y + b.height - 75 - 150
 middle_x := b.x + (b.width-350)/2
 middle_y := b.y + (b.height-75)/2
 return [
  window_spec(screen.id,'Top Left',left,top,0xff0000),
  window_spec(screen.id,'Top Right',right,top,0xff0000),
  window_spec(screen.id,'Bottom Left',left,bottom,0x0000ff),
  window_spec(screen.id,'Bottom Right',right,bottom,0x0000ff),
  window_spec(screen.id,'Top Center',middle_x,top,0),
  window_spec(screen.id,'Left Center',left,middle_y,0),
  window_spec(screen.id,'Center',middle_x,middle_y,0),
  window_spec(screen.id,'Right Center',right,middle_y,0),
  window_spec(screen.id,'Bottom Center',middle_x,bottom,0),
 ]
}

pub fn (content &WindowContent) render(actual ui.Rect) ui.Element {
 b := content.bounds
 return ui.view('window-position',ui.rect(0,0,actual.width,actual.height),ui.BoxStyle{bg:content.bg},[
  ui.label('',content.text.clone(),ui.rect(0,2,actual.width,24),ui.TextStyle{color:0xffffff,align:.center,size:15}),
  ui.label('','origin: ${b.x}, ${b.y} size: ${b.width}, ${b.height}',ui.rect(0,26,actual.width,20),ui.TextStyle{color:0xffffff,align:.center,size:12}),
  ui.label('','cx.bounds() origin: ${actual.x}, ${actual.y} size ${actual.width}, ${actual.height}',ui.rect(0,46,actual.width,20),ui.TextStyle{color:0xffffff,align:.center,size:12}),
 ])
}

// V UI platform host supplies display enumeration, fonts, popup creation
// and native or web event-loop initialization. WindowSpec moves to the host.
pub interface WindowHost {
mut:
 load_fonts() bool
 displays() []Display
 open_window(WindowSpec) !
}
pub fn run_example(mut host WindowHost) ! {
 if !host.load_fonts() { return }
 for display in host.displays() {
  mut specs := positions(display)
  specs.reverse_in_place()
  for specs.len > 0 { host.open_window(specs.pop())! }
 }
}
