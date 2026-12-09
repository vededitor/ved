// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/examples/gradient.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gradientexample

pub enum ColorSpace { srgb oklab }
pub enum Color { white black red blue green yellow }
pub struct Stop { pub: color Color position f32 }
pub struct Gradient { pub: angle f32 from Stop to Stop color_space ColorSpace }
pub struct Node {
pub:
 kind string
 id string
 text string
 styles []string
 background ?Color
 gradient ?Gradient
 children []Node
 action string
 active_opacity f32 = 1
}
pub struct Point { pub: x f32 y f32 }
pub struct Bounds { pub: x f32 y f32 width f32 height f32 }
pub struct PaintedPath { pub: points []Point gradient Gradient }
pub struct GradientViewer {
pub mut:
 color_space ColorSpace = .srgb
}
pub fn new() GradientViewer { return GradientViewer{} }
pub fn (mut v GradientViewer) toggle_color_space() {
 v.color_space = if v.color_space == .oklab { .srgb } else { .oklab }
}
fn tile(space ColorSpace, angle f32, from Color, from_position f32, to Color, to_position f32) Node {
 return Node{kind: 'div', styles: ['flex_1', 'rounded_xl'], gradient: Gradient{angle: angle, from: Stop{color: from, position: from_position}, to: Stop{color: to, position: to_position}, color_space: space}}
}
pub fn (v &GradientViewer) render() Node {
 s := v.color_space
 return Node{kind: 'div', background: .white, styles: ['size_full', 'p_4', 'flex', 'flex_col', 'gap_3'], children: [
  Node{kind: 'div', styles: ['flex','gap_2','justify_between','items_center'], children: [
   Node{kind: 'text', text: 'Gradient Examples'},
   Node{kind: 'div', styles: ['flex','gap_2','items_center'], children: [
    Node{kind: 'div', id: 'method', styles: ['flex','px_3','py_1','text_sm','text_white'], background: .black, text: if s == .oklab { 'Oklab' } else { 'sRGB' }, action: 'toggle_color_space', active_opacity: 0.8},
   ]},
  ]},
  Node{kind: 'div', styles: ['flex','flex_1','gap_3'], children: [
   Node{kind: 'div', styles: ['size_full','rounded_xl','flex','items_center','justify_center','text_white'], background: .red, text: 'Solid Color'},
   Node{kind: 'div', styles: ['size_full','rounded_xl','flex','items_center','justify_center','text_white'], background: .blue, text: 'Solid Color'},
  ]},
  Node{kind: 'div', styles: ['flex','flex_1','gap_3','h_24','text_white'], children: [tile(s,45,.red,0,.blue,1),tile(s,135,.red,0,.green,1),tile(s,225,.green,0,.blue,1),tile(s,315,.green,0,.yellow,1)]},
  Node{kind: 'div', styles: ['flex','flex_1','gap_3','h_24','text_white'], children: [tile(s,0,.red,0,.white,1),tile(s,90,.blue,0,.white,1),tile(s,180,.green,0,.white,1),tile(s,360,.yellow,0,.white,1)]},
  tile(s,0,.green,0.05,.yellow,0.95),
  tile(s,90,.blue,0.05,.red,0.95),
  Node{kind: 'div', styles: ['flex','flex_1','gap_3'], children: [
   Node{kind: 'div', styles: ['flex','flex_1','gap_3'], children: [tile(s,90,.blue,0.5,.red,0.5)]},
   tile(s,180,.green,0,.blue,0.5),
  ]},
  Node{kind: 'div', styles: ['h_24'], children: [Node{kind: 'canvas', action: 'paint_gradient_path'}]},
 ]}
}
pub fn (v &GradientViewer) paint_gradient_path(bounds Bounds) PaintedPath {
 width := bounds.width * f32(0.8)
 height := f32(80)
 // Preserve the source coordinate calculation: x is relative to the canvas
 // width; the original callback adds bounds.origin.y but not bounds.origin.x.
 x := bounds.width / 2 - width / 2
 y := bounds.y
 return PaintedPath{points: [Point{x:x,y:y+height},Point{x:x+height,y:y+30},Point{x:x+width-height,y:y+30},Point{x:x+width,y:y+height},Point{x:x,y:y+height}], gradient: Gradient{angle:180,from:Stop{color:.red,position:0},to:Stop{color:.blue,position:1},color_space:v.color_space}}
}
// UI2 owns the native window, callbacks and paint primitives. The host must
// invoke toggle_color_space, notify a redraw, and use paint_gradient_path for
// the canvas action. No Rust GPUI runtime or widgets are imported.
pub interface Ui2Host {
mut:
 load_fonts() bool
 open_window(focus bool, content Node) !
 activate(ignore_other_apps bool)
 web_init()
}
pub struct MissingUi2Host {}
pub fn (mut _ MissingUi2Host) load_fonts() bool { return false }
pub fn (mut _ MissingUi2Host) open_window(_ bool, _ Node) ! { return error('UI2 gradient window host is not attached') }
pub fn (mut _ MissingUi2Host) activate(_ bool) {}
pub fn (mut _ MissingUi2Host) web_init() {}
pub fn run_example(mut host Ui2Host) ! {
 if !host.load_fonts() { return }
 viewer := new()
 host.open_window(true, viewer.render())!
 host.activate(true)
}
pub fn main_example(mut host Ui2Host) ! { run_example(mut host)! }
pub fn start(mut host Ui2Host) ! { host.web_init(); run_example(mut host)! }
