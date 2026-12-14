// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/ui/src/components/toggle.rs.
module uitoggle

import modules.ui.buttonlike as ui
import sync.arc

pub enum ToggleStyleKind { ghost elevation_based custom }
pub struct ToggleStyle implements Copy {
pub:
 kind ToggleStyleKind
 elevation ui.ElevationIndex
 color ui.Hsla
}
pub enum SwitchColorKind { accent custom }
pub struct SwitchColor implements Copy {
pub:
 kind SwitchColorKind
 color ui.Hsla
}
pub fn (color SwitchColor) get_colors(is_on bool,theme &ui.Theme) (ui.Hsla,ui.Hsla) {
 if !is_on {return theme.element_disabled,theme.border}
 if color.kind==.accent {return theme.info.opacity(0.4),theme.text_accent.opacity(0.2)}
 return color.color,color.color.opacity(0.6)
}
pub fn (color SwitchColor) to_color() ui.Color {return if color.kind==.accent {.accent}else{.default_}}
pub enum SwitchLabelPosition { start end }
pub fn default_switch_label_position() SwitchLabelPosition {return .end}

// A native keybinding snapshot owns its display resource and resolved shortcut.
// The native bridge obtains shortcut_text from keyboard_shortcut_text(window, app).
pub struct KeyBinding implements Owned, IClone {
pub:
 keystrokes []string
 secondary bool
 shortcut_text ?string
 retained []arc.Arc[ui.NativeLease]
}
pub fn (binding &KeyBinding) clone() KeyBinding {
 mut owners:=[]arc.Arc[ui.NativeLease]{}
 for index in 0 .. binding.retained.len {owners << binding.retained[index].clone()}
 mut text:=?string(none);if binding.shortcut_text!=none {text=binding.shortcut_text.clone()}
 return KeyBinding{keystrokes:binding.keystrokes.clone(),secondary:binding.secondary,shortcut_text:text,retained:owners}
}
pub fn (binding &KeyBinding) keyboard_shortcut_text() ?string {if binding.shortcut_text!=none {return binding.shortcut_text.clone()};return none}
pub fn (binding KeyBinding) render() ui.Node {
 mut owned:=binding
 mut owners:=[]arc.Arc[ui.NativeLease]{}
 for owned.retained.len>0 {owners << owned.retained.pop_left()}
 return ui.Node{kind:.keybinding,keystrokes:owned.keystrokes.clone(),keybinding_secondary:owned.secondary,retained_handles:owners}
}
pub struct Checkbox implements Owned {
mut:
 id ui.ElementId @[required]
 toggle_state ui.ToggleState
 style_value ToggleStyle
 disabled_value bool
 placeholder_value bool
 filled bool
 visualization bool
 label_value ?string
 label_size_value ui.LabelSize
 label_color_value ui.Color=.muted
 tooltip_value []ui.Callback
 on_click_value []ui.Callback
 forward_click bool
}
pub struct Switch implements Owned {
mut:
 id ui.ElementId @[required]
 toggle_state ui.ToggleState
 disabled_value bool
 on_click_value []arc.Arc[ui.Callback]
 label_value ?string
 label_position_value ?SwitchLabelPosition
 label_size_value ui.LabelSize=.small
 label_color_value ui.Color
 full_width_value bool
 key_binding_value []KeyBinding
 color_value SwitchColor
 tab_index_value ?i64
 aria_label_value ?string
 aria_description_value ?string
}
pub struct SwitchField implements Owned {
mut:
 id ui.ElementId @[required]
 label_value ?string
 description_value ?string
 toggle_state ui.ToggleState
 on_click_value arc.Arc[ui.Callback] @[required]
 disabled_value bool
 color_value SwitchColor
 tooltip_value []arc.Arc[ui.Callback]
 tooltip_text_value ?string
 tab_index_value ?i64
}
pub fn checkbox(id ui.ElementId,state ui.ToggleState) Checkbox {return new_checkbox(id,state)}
pub fn switch(id ui.ElementId,state ui.ToggleState) Switch {return new_switch(id,state)}
pub fn new_checkbox(id ui.ElementId,state ui.ToggleState) Checkbox {return Checkbox{id:id,toggle_state:state}}
pub fn new_switch(id ui.ElementId,state ui.ToggleState) Switch {return Switch{id:id,toggle_state:state}}
pub fn new_switch_field(id ui.ElementId,label ?string,description ?string,state ui.ToggleState,callback ui.Callback) SwitchField {
 return SwitchField{id:id,label_value:label,description_value:description,toggle_state:state,on_click_value:ui.shared_callback(callback)}
}
pub fn (checkbox Checkbox) on_click(callback ui.Callback) Checkbox {mut owned:=checkbox;owned.on_click_value=[callback];owned.forward_click=false;return owned}
pub fn (checkbox Checkbox) on_click_ext(callback ui.Callback) Checkbox {mut owned:=checkbox;owned.on_click_value=[callback];owned.forward_click=true;return owned}
pub fn (checkbox Checkbox) fill() Checkbox {mut owned:=checkbox;owned.filled=true;return owned}
pub fn (checkbox Checkbox) elevation(elevation ui.ElevationIndex) Checkbox {mut owned:=checkbox;owned.style_value=ToggleStyle{kind:.elevation_based,elevation:elevation};return owned}
pub fn (checkbox Checkbox) tooltip(callback ui.Callback) Checkbox {mut owned:=checkbox;owned.tooltip_value=[callback];return owned}
pub fn (switch Switch) on_click(callback ui.Callback) Switch {mut owned:=switch;owned.on_click_value=[ui.shared_callback(callback)];return owned}
fn (switch Switch) shared_handler(callback &arc.Arc[ui.Callback]) Switch {mut owned:=switch;owned.on_click_value=[callback.clone()];return owned}
pub fn (switch Switch) key_binding(binding ?KeyBinding) Switch {mut owned:=switch;owned.key_binding_value.clear();if value:=binding {owned.key_binding_value << value};return owned}
pub fn (field SwitchField) tooltip(callback ui.Callback) SwitchField {mut owned:=field;owned.tooltip_value=[ui.shared_callback(callback)];owned.tooltip_text_value=none;return owned}
pub fn checkbox_container_size() f32 {return 20}

pub fn (field SwitchField) tooltip_text(text string) SwitchField {mut owned:=field;owned.tooltip_value.clear();owned.tooltip_text_value=text;return owned}
