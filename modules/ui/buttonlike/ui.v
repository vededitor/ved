// SPDX-License-Identifier: GPL-3.0-or-later
// Typed GPUI adapter data shared by the button and toggle ports.
module buttonlike

import sync.arc

pub struct IdData {
pub:
 key string
 debug_text string
}
pub struct ElementId implements Owned, IClone, Drop {
mut:
 owner arc.Arc[IdData]
}
pub fn element_id(key string) ElementId {
 return native_element_id('name:${key.len}:${key}', 'Name("${key}")')
}
pub fn native_element_id(key string, debug_text string) ElementId {
 return ElementId{owner:arc.new(IdData{key:key,debug_text:debug_text})}
}
pub fn (mut id ElementId) drop() { id.owner.drop() }
pub fn (id &ElementId) clone() ElementId { return ElementId{owner:id.owner.clone()} }
pub fn (id &ElementId) key() string { return id.owner.get().key.clone() }
pub fn (id &ElementId) debug_text() string { return id.owner.get().debug_text.clone() }
pub fn (id &ElementId) child(suffix string) ElementId {
 return native_element_id('child:${id.key().len}:${id.key()}:${suffix.len}:${suffix}', 'NamedChild(${id.debug_text()}, "${suffix}")')
}

pub struct NativeLease implements Owned, Drop {
pub:
 id u64
 release fn (u64) @[required]
}
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }
pub struct NativeView {
pub:
 owner arc.Arc[NativeLease]
}
pub enum CallbackKind { native no_op }
pub struct Callback implements Owned, Drop {
 kind CallbackKind
 id u64
 release fn (u64) = empty_release
}
fn empty_release(_ u64) {}
pub fn native_callback(id u64, release fn (u64)) Callback { return Callback{id:id,release:release} }
pub fn no_op_callback() Callback { return Callback{kind:.no_op} }
pub fn (mut callback Callback) drop() { callback.release(callback.id) }
pub fn (callback &Callback) callback_id() u64 { return callback.id }
pub fn (callback &Callback) is_native() bool { return callback.kind==.native }
pub fn shared_callback(callback Callback) arc.Arc[Callback] { return arc.new(callback) }

pub enum ToggleState { unselected selected indeterminate }
pub fn (state ToggleState) inverse() ToggleState { return if state==.selected {.unselected}else{.selected} }
pub enum MouseButton { left right middle }
pub enum ClickKind { mouse keyboard }
pub struct Point implements Copy { pub: x f32 y f32 }
pub struct Modifiers implements Copy { pub: control bool alt bool shift bool platform bool function bool }
pub struct MouseDownEvent implements Copy {
pub:
 button MouseButton
 position Point
 modifiers Modifiers
 click_count int=1
 first_mouse bool
}
pub struct MouseUpEvent implements Copy {
pub:
 button MouseButton
 position Point
 modifiers Modifiers
 click_count int=1
}
pub struct ClickEvent implements Copy {
pub:
 kind ClickKind
 down MouseDownEvent
 up MouseUpEvent
}
pub enum EventKind { click left_down right_down right_up accessibility }
pub struct ActionData { pub: encoded string }
pub struct InputEvent {
pub:
 kind EventKind
 click ClickEvent
 position Point
 modifiers Modifiers
 action string
 data []ActionData
}
pub interface Runtime {
mut:
 prevent_default()
 stop_propagation()
 invoke_click(callback_id u64, event &ClickEvent)
 invoke_toggle(callback_id u64, state ToggleState, event &ClickEvent, forward_click bool)
 invoke_accessibility(callback_id u64, data &[]ActionData)
 invoke_tooltip(callback_id u64) NativeView
}

pub struct Listener implements Owned {
pub mut:
 kind EventKind
 callbacks []Callback
 shared_callbacks []arc.Arc[Callback]
 prevent_default bool
 stop_propagation bool
 synthesize_right_click bool
 toggle ?ToggleState
 forward_click bool
 action string
}
pub fn (listener &Listener) dispatch(event &InputEvent, mut runtime Runtime) bool {
 if event.kind!=listener.kind { return false }
 if listener.kind==.accessibility && event.action!=listener.action { return false }
 if listener.prevent_default { runtime.prevent_default() }
 if listener.stop_propagation { runtime.stop_propagation() }
 mut click:=event.click
 if listener.synthesize_right_click {
  click=ClickEvent{kind:.mouse,down:MouseDownEvent{button:.right,position:event.position,modifiers:event.modifiers,click_count:1,first_mouse:false},up:MouseUpEvent{button:.right,position:event.position,modifiers:event.modifiers,click_count:1}}
 }
 for index in 0 .. listener.callbacks.len { listener.invoke(&listener.callbacks[index],&click,event,mut runtime) }
 for index in 0 .. listener.shared_callbacks.len { listener.invoke(listener.shared_callbacks[index].get(),&click,event,mut runtime) }
 return true
}
fn (listener &Listener) invoke(callback &Callback, click &ClickEvent, event &InputEvent, mut runtime Runtime) {
 if !callback.is_native() { return }
 if listener.kind==.accessibility { runtime.invoke_accessibility(callback.id,&event.data) }
 else if state:=listener.toggle { runtime.invoke_toggle(callback.id,state,click,listener.forward_click) }
 else { runtime.invoke_click(callback.id,click) }
}

pub enum LengthUnit { pixels rems relative auto }
pub struct Length implements Copy { pub: value f32 unit LengthUnit }
pub fn px(value f32) Length { return Length{value:value,unit:.pixels} }
pub fn rem(value f32) Length { return Length{value:value,unit:.rems} }
pub fn relative(value f32) Length { return Length{value:value,unit:.relative} }
pub enum Direction { none row column }
pub enum RoundingKind { none small xsmall full medium }
pub enum Alignment { none start center end between }
pub enum Cursor { default_ pointing_hand not_allowed text crosshair }
pub enum Role { none button switch_ combobox custom }
pub enum Toggled { off on mixed }
pub enum LabelSize { default_ small xsmall }
pub enum IconSize { default_ small xsmall }
pub enum ButtonShape { default_ square }
pub enum NodeKind { div label icon icon_button keybinding example_group example native empty }
pub struct Corners implements Copy {
pub:
 top_left bool
 top_right bool
 bottom_right bool
 bottom_left bool
}
pub struct NodeStyle implements Copy {
pub mut:
 direction Direction
 width ?Length
 height ?Length
 gap ?Length
 margin ?Length
 padding ?Length
 padding_x ?Length
 padding_y ?Length
 min_width ?Length
 min_height ?Length
 flex_grow f32
 text_color ?Hsla
 max_width ?Length
 justify Alignment
 align Alignment
 flex_none bool
 wrap bool
 text_center bool
 font_ui bool
 border_width f32
 corners Corners
 rounding RoundingKind
 background ?Hsla
 border_color ?Hsla
 opacity f32=1
 cursor ?Cursor
}
pub struct Accessibility {
pub mut:
 role Role
 label ?string
 keyshortcuts ?string
 description ?string
 value ?string
 expanded ?bool
 toggled ?Toggled
 tab_index ?i64
 tab_stop bool=true
}
pub struct Node implements Owned {
pub mut:
 kind NodeKind
 ids []ElementId
 text string
 label_size LabelSize
 label_color Color
 icon_size IconSize
 button_shape ButtonShape
 button_style ?ButtonStyle
 keystrokes []string
 keybinding_secondary bool
 retained_handles []arc.Arc[NativeLease]
 group string
 hover_group string
 visible_on_hover ?string
 style NodeStyle
 hover NodeStyle
 focus_visible NodeStyle
 active NodeStyle
 accessibility Accessibility
 children []Node
 listeners []Listener
 tooltip []Callback
 hoverable_tooltip []Callback
 shared_tooltip []arc.Arc[Callback]
 tooltip_text ?string
 focus_handles []arc.Arc[NativeLease]
 native_handles []NativeLease
}
pub fn node(kind NodeKind) Node { return Node{kind:kind} }
pub fn row() Node { return Node{style:NodeStyle{direction:.row,align:.center}} }
pub fn column() Node { return Node{style:NodeStyle{direction:.column}} }
pub fn label(text string) Node { return Node{kind:.label,text:text} }
pub fn icon(name string) Node { return Node{kind:.icon,text:name} }
pub fn (mut node Node) dispatch(event &InputEvent, mut runtime Runtime) bool {
 mut handled:=false
 for index in 0 .. node.listeners.len { if node.listeners[index].dispatch(event,mut runtime) { handled=true } }
 return handled
}
pub fn (node &Node) open_tooltip(hoverable bool,mut runtime Runtime) ?NativeView {
 if hoverable { if node.hoverable_tooltip.len>0 { return runtime.invoke_tooltip(node.hoverable_tooltip[0].id) } }
 else {
  if node.tooltip.len>0 { return runtime.invoke_tooltip(node.tooltip[0].id) }
  if node.shared_tooltip.len>0 { return runtime.invoke_tooltip(node.shared_tooltip[0].get().id) }
 }
 return none
}
pub fn single_example(title string, child Node) Node { return Node{kind:.example,text:title,children:[child]} }
pub fn example_group(title string, children []Node) Node { return Node{kind:.example_group,text:title,children:children} }
