// SPDX-License-Identifier: Apache-2.0
module anchorexample

import ui
import math

pub enum Anchor {
 top_left
 top_center
 top_right
 left_center
 right_center
 bottom_left
 bottom_center
 bottom_right
}

pub struct Point {
pub:
 x f64
 y f64
}
pub struct ButtonDemo {
pub:
 label string
 corner ?Anchor
}
pub struct AnchorDemo {
pub mut:
 hovered_button ?int
}

pub fn resolved_position(corner Anchor,width f64,height f64) Point {
 // Reflect the anchor along the vertical axis before offsetting the
 // button-local origin by minus the button height.
 return match corner {
  .top_left { Point{0,0} }
  .top_center { Point{width/2,0} }
  .top_right { Point{width,0} }
  .left_center { Point{width,-height/2} }
  .right_center { Point{0,-height/2} }
  .bottom_left { Point{0,-height} }
  .bottom_center { Point{width/2,-height} }
  .bottom_right { Point{width,-height} }
 }
}

pub fn buttons() []ButtonDemo {
 return [
  ButtonDemo{'TopLeft',Anchor.top_left},
  ButtonDemo{'TopCenter',Anchor.top_center},
  ButtonDemo{'TopRight',Anchor.top_right},
  ButtonDemo{'LeftCenter',Anchor.left_center},
  ButtonDemo{'Center',none},
  ButtonDemo{'RightCenter',Anchor.right_center},
  ButtonDemo{'BottomLeft',Anchor.bottom_left},
  ButtonDemo{'BottomCenter',Anchor.bottom_center},
  ButtonDemo{'BottomRight',Anchor.bottom_right},
 ]
}
pub fn (mut demo AnchorDemo) on_hover(index int,hovered bool) {
 if index < 0 || index >= 9 || index == 4 { return }
 if hovered { demo.hovered_button=index }
 else if demo.hovered_button == index { demo.hovered_button=none }
}
fn popup_origin(anchor Anchor,point Point,width f64,height f64,frame ui.Rect) Point {
 dx := match anchor {
  .top_center,.bottom_center { width/2 }
  .top_right,.bottom_right,.right_center { width }
  else { f64(0) }
 }
 dy := match anchor {
  .left_center,.right_center { height/2 }
  .bottom_left,.bottom_center,.bottom_right { height }
  else { f64(0) }
 }
 return Point{math.max(0,math.min(frame.width-width,point.x-dx)),math.max(0,math.min(frame.height-height,point.y-dy))}
}

// V UI host forwards hover events with the button index; overlay is rendered
// after ordinary children, equivalent to the source's deferred anchored view.
pub fn (demo &AnchorDemo) render(frame ui.Rect) ui.Element {
 data := buttons()
 bw := f64(120)
 bh := f64(65)
 gap := f64(24)
 start_x := (frame.width-(bw*3+gap*2))/2
 start_y := (frame.height-(bh*3+gap*2))/2
 mut children := []ui.Element{}
 children << ui.label('','Popover with Anchor',ui.rect(0,start_y-48,frame.width,28),ui.TextStyle{align:.center,size:16})
 for i in 0 .. data.len {
  if i == 4 { continue }
  x := start_x + f64(i%3)*(bw+gap)
  y := start_y + f64(i/3)*(bh+gap)
  hovered := demo.hovered_button == i
  children << ui.Element{kind:.view,id:'anchor-${i}',hoverable:true,frame:ui.rect(x,y,bw,bh),box:ui.BoxStyle{bg:if hovered {u32(0)} else {u32(0xffffff)},border_color:0,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:8},children:[
   ui.label('',data[i].label.clone(),ui.rect(0,0,bw,bh),ui.TextStyle{align:.center,color:if hovered {u32(0xffffff)} else {u32(0)}})
  ]}
 }
 if i := demo.hovered_button {
  if i >= 0 && i < data.len {
   if anchor := data[i].corner {
    p := resolved_position(anchor,bw,bh)
    local := Point{start_x+f64(i%3)*(bw+gap)+p.x,start_y+f64(i/3)*(bh+gap)+bh+p.y}
    pos := popup_origin(anchor,local,100,28,frame)
    children << ui.view('anchor-popup',ui.rect(pos.x,pos.y,100,28),ui.BoxStyle{bg:0x404040,radius:4},[
     ui.label('',data[i].label.clone(),ui.rect(0,0,100,28),ui.TextStyle{color:0xffffff,align:.center,size:12})
    ])
   }
  }
 }
 return ui.view('anchor-demo',frame,ui.BoxStyle{bg:0xffffff},children)
}
pub interface ExampleHost {
mut:
 load_fonts() bool
 open_centered(f64,f64,AnchorDemo) !
 activate(bool)
}
pub fn run_example(mut host ExampleHost) ! {
 if !host.load_fonts() { return }
 host.open_centered(750,600,AnchorDemo{})!
 host.activate(true)
}
