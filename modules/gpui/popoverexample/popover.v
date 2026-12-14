// SPDX-License-Identifier: Apache-2.0
module popoverexample

import ui
import math

// An example of floating layers, including a nested deferred popover.
pub struct HelloWorld {pub mut: open bool; secondary_open bool}
pub fn (mut example HelloWorld) click(id &string) {
 match *id {
  'popover1' {example.open=true}
  'secondary-btn' {if example.open {example.secondary_open=true}}
  else {}
 }
}
pub fn (mut example HelloWorld) mouse_down_out(level int) {
 // Nested popovers have higher priority. Dismiss the nested one before
 // the first-level popover, which has no outside handler while it is open.
 if level==2 {example.secondary_open=false}
 else if level==1 && !example.secondary_open {example.open=false}
}
fn button(id string,label string,frame ui.Rect) ui.Element {
 return ui.Element{kind:.button,id:id.clone(),action_id:id,text:label,frame:frame,enabled:true}
}
fn anchored(frame ui.Rect,window ui.Rect) ui.Rect {
 return ui.rect(math.max(8,math.min(window.width-frame.width-8,frame.x)),math.max(8,math.min(window.height-frame.height-8,frame.y)),frame.width,frame.height)
}
fn popover(id string,frame ui.Rect,text string,border u32,children []ui.Element) ui.Element {
 mut elements:=[ui.label('',text,ui.rect(12,12,frame.width-24,frame.height-24),ui.TextStyle{size:13,color:0})]
 mut pending:=children
 pending.reverse_in_place()
 for pending.len>0 {elements << pending.pop()}
 return ui.view(id,frame,ui.BoxStyle{bg:0xffffff,border_color:border,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:6},elements)
}
fn line(color u32,x f64,y f64) ui.Element {
 // A 25%-opaque color composited on the white example backdrop.
 mut mixed:=u32(0)
 for shift in [0,8,16] {mixed|=(((color>>shift)&255)+3*255)/4<<shift}
 return ui.view('',ui.rect(x,y,480,8),ui.BoxStyle{bg:mixed},[]ui.Element{})
}
pub fn (example &HelloWorld) render(frame ui.Rect) ui.Element {
 x:=(frame.width-300)/2
 y:=(frame.height-150)/2
 mut children:=[]ui.Element{}
 children << button('popover0','Opened Popover',ui.rect(x,y,140,30))
 children << button('popover1','Open Popover',ui.rect(x+156,y,140,30))
 children << ui.label('','Here is an example text rendered, to ensure the Popover will float above this contents.',ui.rect(0,y+42,frame.width,24),ui.TextStyle{align:.center})
 for i,color in [u32(0xff0000),0xffff00,0x0000ff,0x00ff00] {children << line(color,(frame.width-480)/2,y+76+f64(i)*20)}
 // Render deferred layers after content, lowest priority first.
 children << popover('default-popover',anchored(ui.rect(x,y+30,384,76),frame),'This is a default opened Popover, we can use deferred to render it in a floating layer.',0xcccccc,[]ui.Element{})
 if example.open {
  primary:=anchored(ui.rect(x+156,y+30,384,126),frame)
  children << popover('first-popover',primary,'This is first level Popover, we can use deferred to render it in a floating layer.\nClick outside to close.',0xcccccc,[button('secondary-btn','Child Popover',ui.rect(12,86,130,28))])
  if example.secondary_open {
   // Nested deferred: priority 2, on top of first-level priority 1.
   children << popover('second-popover',anchored(ui.rect(primary.x+12,primary.y+114,300,64),frame),'This is second level Popover with nested deferred!',0x0000ff,[]ui.Element{})
  }
 }
 return ui.view('popover-example',frame,ui.BoxStyle{bg:0xffffff},children)
}
// The V UI host forwards click/outside events and manages the window.
pub interface Host {mut: load_fonts() bool; open_window(HelloWorld) !; activate(bool)}
pub fn run_example(mut host Host) ! {
 if !host.load_fonts(){return}
 host.open_window(HelloWorld{})!
 host.activate(true)
}
