// SPDX-License-Identifier: GPL-3.0-or-later
// Typed adapters for GPUI primitives that have not been linked to this port yet.
module threaditem

pub struct Hsla implements Copy {
pub:
 h f32
 s f32
 l f32
 a f32 = 1
}
pub fn (c Hsla) opacity(factor f32) Hsla { return Hsla{h:c.h,s:c.s,l:c.l,a:c.a*factor} }
// The native renderer supplies theme colors and performs the actual compositing.
// Preserve the blend inputs instead of substituting a flattened approximation.
pub struct Blend implements Copy {
pub:
 background Hsla
 surface Hsla
 overlay ?Hsla
}
pub enum ColorKind { text muted error warning accent custom }
pub struct Color implements Copy {
pub:
 kind ColorKind
 custom Hsla
}
pub fn custom_color(c Hsla) Color { return Color{kind:.custom,custom:c} }
pub struct Theme implements Copy {
pub:
 opaque_window bool = true
 background Hsla
 surface_background Hsla
 ghost_element_selected Hsla
 ghost_element_hover Hsla
 ghost_element_active Hsla
 panel_focused_border Hsla
 border_variant Hsla
 text_muted Hsla
 icon_muted Hsla
}
pub enum NodeKind { row column label highlighted_label icon external_svg icon_button gradient diff_stat empty example example_group }
pub enum Size { normal small xsmall }
pub enum AnimationKind { none rotate pulse }
pub struct Animation implements Copy {
pub:
 kind AnimationKind
 duration_seconds f32
 repeat bool
 opacity_start f32
 opacity_end f32
}
pub struct Gradient implements Copy {
pub:
 base Blend
 hover Blend
 active Blend
 width_px f32
 right_px f32
 stop f32
}
pub struct Style implements Copy {
pub mut:
 width_full bool
 width_rem f32
 height_rem f32
 min_width_zero bool
 flex_one bool
 flex_none bool
 no_shrink bool
 relative bool
 overflow_hidden bool
 gap_rem f32
 padding_x_rem f32
 padding_y_rem f32
 padding_right_rem f32
 justify_between bool
 justify_center bool
 invisible bool
 truncate bool
 border_px f32
 border_right_px f32
 border_color ?Hsla
 background ?Hsla
 hover_background ?Hsla
 active_background ?Hsla
 rounded_small bool
 pointer bool
}
pub enum EventKind { click hover left_down }
pub struct InputEvent implements Copy {
pub:
 kind EventKind
 hovered bool
 click_count int = 1
}
pub interface Runtime {
mut:
 stop_propagation()
 invoke(callback_id u64, event &InputEvent)
}
fn no_release(_ u64) {}
pub struct Callback implements Owned, Drop {
pub:
 id u64
mut:
 release fn (u64) = no_release
}
pub fn callback(id u64, release fn (u64)) Callback { return Callback{id:id,release:release} }
pub fn (mut c Callback) drop() { c.release(c.id) }
pub struct Listener implements Owned {
pub mut:
 kind EventKind
 callbacks []Callback
 stop_propagation bool
}
pub struct Node implements Owned {
pub mut:
 kind NodeKind
 id string
 text string
 color Color
 size Size
 highlights []int
 style Style
 group string
 animation Animation
 gradient ?Gradient
 added uint
 removed uint
 tooltip []Node
 children []Node
 listeners []Listener
}
pub fn (node &Node) dispatch(event &InputEvent, mut runtime Runtime) bool {
 mut found:=false
 for i in 0 .. node.listeners.len {
  listener:=&node.listeners[i]
  if listener.kind!=event.kind { continue }
  found=true
  if listener.stop_propagation { runtime.stop_propagation() }
  for j in 0 .. listener.callbacks.len { runtime.invoke(listener.callbacks[j].id,event) }
 }
 return found
}
pub fn label(text string) Node { return Node{kind:.label,text:text} }
pub fn icon(name string) Node { return Node{kind:.icon,text:name} }
pub fn (node &'a Node) text_view['a]() &'a string { return &node.text }
