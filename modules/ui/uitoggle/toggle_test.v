// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module uitoggle

import modules.ui.buttonlike as ui
import sync.arc
import os
import math

fn fixture_theme() ui.Theme {return ui.Theme{text:ui.hsla(0,0,1,1),text_selected:ui.hsla(0.3,0.4,0.5,1),text_disabled:ui.hsla(0,0,0.4,1),text_accent:ui.hsla(0.5,0.6,0.7,1),element_background:ui.hsla(0,0,0.3,1),ghost_element_background:ui.hsla(0,0,0.2,0),element_disabled:ui.hsla(0,0,0.1,1),border:ui.hsla(0,0,0.5,1),border_variant:ui.hsla(0,0,0.6,1),border_focused:ui.hsla(0,0,0.7,1),info:ui.hsla(0.1,0.4,0.5,1),surface_background:ui.hsla(0,0,0.4,1),editor_background:ui.hsla(0,0,0.2,1)}}
fn release_none(_ u64) {}
struct Runtime {
mut:
 calls []string
 states []ui.ToggleState
 forwarded []bool
}
fn (mut h Runtime) prevent_default() {h.calls << 'prevent'}
fn (mut h Runtime) stop_propagation() {h.calls << 'stop'}
fn (mut h Runtime) invoke_click(id u64,_ &ui.ClickEvent) {h.calls << 'click:${id}'}
fn (mut h Runtime) invoke_toggle(id u64,state ui.ToggleState,_ &ui.ClickEvent,forward bool) {h.calls << 'toggle:${id}';h.states << state;h.forwarded << forward}
fn (mut h Runtime) invoke_accessibility(id u64,_ &[]ui.ActionData) {h.calls << 'a11y:${id}'}
fn (mut h Runtime) invoke_tooltip(id u64) ui.NativeView {h.calls << 'tooltip:${id}';return ui.NativeView{owner:arc.new(ui.NativeLease{id:id,release:release_none})}}
fn test_checkbox_styles_fill_and_disabled_border() {
 t:=fixture_theme();custom:=ui.hsla(0.4,0.5,0.6,0.8)
 ghost:=checkbox(ui.element_id('ghost'),.selected)
 assert ghost.bg_color(&t)==t.ghost_element_background && ghost.border_color(&t)==t.border
 filled:=new_checkbox(ui.element_id('filled'),.selected).fill()
 assert filled.bg_color(&t)==t.element_background
 elevation:=new_checkbox(ui.element_id('elevated'),.selected).elevation(.editor_surface).fill()
 assert elevation.bg_color(&t)==t.surface_background
 colored:=new_checkbox(ui.element_id('colored'),.selected).style(ToggleStyle{kind:.custom,color:custom}).fill()
 assert colored.bg_color(&t)==custom.opacity(0.2) && colored.border_color(&t)==custom.opacity(0.3)
 disabled:=new_checkbox(ui.element_id('disabled'),.selected).disabled(true).style(ToggleStyle{kind:.custom,color:custom}).render(&t)
 assert disabled.children[0].children[0].style.background or {panic('background')} == t.element_disabled.opacity(0.6)
 assert disabled.children[0].children[0].style.border_color or {panic('border')} == t.border_variant
}
fn test_checkbox_icon_placeholder_label_and_visualization_rules() {
 t:=fixture_theme()
 empty:=new_checkbox(ui.element_id('empty'),.unselected).render(&t)
 assert empty.children[0].children[0].children.len==0
 selected:=new_checkbox(ui.element_id('selected'),.selected).label('Choice').label_size(.small).label_color(.accent).render(&t)
 assert selected.children[0].children[0].children[0].text=='Check'
 assert selected.children[1].text=='Choice' && selected.children[1].label_color==.accent
 placeholder:=new_checkbox(ui.element_id('placeholder'),.selected).placeholder(true).render(&t)
 assert placeholder.children[0].children[0].children.len==1
 assert placeholder.children[0].children[0].children[0].style.width or {panic('dot')} == ui.px(4)
 mixed:=new_checkbox(ui.element_id('mixed'),.indeterminate).placeholder(true).render(&t)
 assert mixed.children[0].children[0].children.len==2 && mixed.children[0].children[0].children[1].text=='Dash'
 visual:=new_checkbox(ui.element_id('visual'),.selected).visualization_only(true).on_click(ui.no_op_callback()).render(&t)
 assert visual.style.cursor or {panic('cursor')} == .default_
 assert visual.children[0].children[0].hover.border_color==none
 assert visual.listeners.len==1
}
fn test_checkbox_callback_inverse_extended_event_and_disabled_gate() {
 t:=fixture_theme();mut h:=Runtime{}
 mut ordinary:=new_checkbox(ui.element_id('normal'),.indeterminate).on_click(ui.native_callback(1,release_none)).render(&t)
 assert ordinary.dispatch(&ui.InputEvent{kind:.click},mut h)
 mut extended:=new_checkbox(ui.element_id('extended'),.selected).on_click_ext(ui.native_callback(2,release_none)).render(&t)
 assert extended.dispatch(&ui.InputEvent{kind:.click},mut h)
 mut disabled:=new_checkbox(ui.element_id('disabled'),.unselected).disabled(true).on_click(ui.native_callback(3,release_none)).tooltip(ui.native_callback(4,release_none)).render(&t)
 assert !disabled.dispatch(&ui.InputEvent{kind:.click},mut h)
 _=disabled.open_tooltip(false,mut h) or {panic('tooltip')}
 assert h.calls==['toggle:1','toggle:2','tooltip:4']
 assert h.states==[ui.ToggleState.selected,.unselected] && h.forwarded==[false,true]
}
fn test_switch_colors_hover_blending_and_scaled_geometry() {
 t:=fixture_theme();light:=ui.Theme{...t,light:true,ui_font_size:20,density:.compact}
 color:=SwitchColor{}
 on,border:=color.get_colors(true,&t)
 assert on==t.info.opacity(0.4) && border==t.text_accent.opacity(0.2)
 off,off_border:=color.get_colors(false,&t)
 assert off==t.element_disabled && off_border==t.border
 custom:=ui.hsla(0,0,0.2,1)
 plan:=switch(ui.element_id('custom'),.selected).color(SwitchColor{kind:.custom,color:custom}).render(&light)
 track:=&plan.children[0].children[0].children[0]
 assert track.style.justify==.end
 assert track.style.padding_x or {panic('padding')} == ui.px(1.25)
 assert math.abs((track.hover.background or {panic('hover')}).l-f32(0.392))<0.00001
 assert track.children[0].style.opacity==1
 assert SwitchColor{}.to_color()==.accent
 assert SwitchColor{kind:.custom}.to_color()==.default_
}
fn test_switch_hidden_label_accessibility_keybinding_and_position() {
 t:=fixture_theme()
 hidden:=new_switch(ui.element_id('hidden'),.indeterminate).label('Visible name only when positioned').render(&t)
 assert hidden.children.len==1
 assert hidden.children[0].accessibility.label or {''} == 'Visible name only when positioned'
 assert hidden.children[0].accessibility.toggled or {panic('toggled')} == .mixed
 start:=new_switch(ui.element_id('start'),.selected).label('Start').label_position(.start).aria_label('Override').aria_description('Help').full_width(true).key_binding(KeyBinding{keystrokes:['cmd-s'],shortcut_text:'Ctrl-S'}).render(&t)
 assert start.children.len==3 && start.children[0].text=='Start'
 assert start.children[1].accessibility.label or {''} == 'Override'
 assert start.children[1].accessibility.description or {''} == 'Help'
 assert start.children[1].accessibility.keyshortcuts or {''} == 'Ctrl-S'
 assert start.children[1].keystrokes==['cmd-s'] && start.children[2].kind==.keybinding
 assert start.style.width or {panic('width')} == ui.relative(1)
 end:=new_switch(ui.element_id('end'),.unselected).label('End').label_position(.end).label_size(.default_).render(&t)
 assert end.children[1].text=='End' && end.children[1].label_size==.default_
}
fn test_switch_keyboard_and_pointer_share_callback_and_disabled_removes_both() {
 t:=fixture_theme();mut h:=Runtime{}
 value:=new_switch(ui.element_id('enabled'),.selected).tab_index(7).on_click(ui.native_callback(8,release_none))
 weak:=value.on_click_value[0].downgrade()
 mut plan:=value.render(&t)
 retained:=weak.upgrade() or {panic('released')}
 assert retained.strong_count()==3
 assert plan.children[0].accessibility.tab_index or {-1} == 7
 assert plan.children[0].focus_visible.border_color or {panic('focus')} == t.border_focused
 assert plan.dispatch(&ui.InputEvent{kind:.click},mut h)
 assert plan.children[0].dispatch(&ui.InputEvent{kind:.click},mut h)
 assert h.calls==['toggle:8','toggle:8'] && h.states==[ui.ToggleState.unselected,.unselected]
 disabled:=new_switch(ui.element_id('disabled'),.selected).tab_index(7).disabled(true).on_click(ui.native_callback(9,release_none)).render(&t)
 assert disabled.listeners.len==0 && disabled.children[0].listeners.len==0
 assert disabled.children[0].accessibility.tab_index==none
 assert disabled.children[0].children[0].children[0].children[0].style.opacity==f32(0.2)
}
fn test_switch_field_label_description_tooltip_branches_and_info_click() {
 t:=fixture_theme();mut h:=Runtime{}
 mut plan:=new_switch_field(ui.element_id('field'),'Label','Description',.unselected,ui.native_callback(11,release_none)).tooltip(ui.native_callback(12,release_none)).tab_index(3).render(&t)
 assert plan.children[0].style.direction==.column && plan.children[0].children[1].text=='Description'
 assert plan.children[0].children[0].children[0].text=='Label'
 assert plan.children[0].children[0].children[1].kind==.icon_button
 assert plan.children[0].children[0].children[1].dispatch(&ui.InputEvent{kind:.click},mut h)
 assert h.calls==['stop']
 _=plan.children[0].children[0].children[1].open_tooltip(false,mut h) or {panic('tooltip')}
 assert plan.dispatch(&ui.InputEvent{kind:.click},mut h)
 assert h.calls==['stop','tooltip:12','toggle:11'] && h.states==[ui.ToggleState.selected]
 no_description:=new_switch_field(ui.element_id('no-desc'),'Label',none,.selected,ui.no_op_callback()).render(&t)
 assert no_description.children[0].kind==.label
 no_label:=new_switch_field(ui.element_id('no-label'),none,'Description',.selected,ui.no_op_callback()).tooltip(ui.native_callback(13,release_none)).render(&t)
 assert no_label.children[0].children.len==1 && no_label.children[0].children[0].text=='Description'
 empty:=new_switch_field(ui.element_id('empty'),none,none,.selected,ui.no_op_callback()).render(&t)
 assert empty.children[0].kind==.empty
 disabled:=new_switch_field(ui.element_id('disabled'),'Label',none,.selected,ui.no_op_callback()).disabled(true).tab_index(4).render(&t)
 assert disabled.listeners.len==0 && disabled.hover.cursor==none
 assert disabled.children[1].children[0].accessibility.tab_index==none
}
fn test_all_component_previews_preserve_groups_and_content() {
 t:=fixture_theme()
 check:=checkbox_preview(&t);toggles:=switch_preview(&t);fields:=switch_field_preview(&t)
 assert check.children.len==5 && check.children[0].children.len==4 && check.children[1].children.len==4
 assert toggles.children.len==5 && toggles.children[3].children.len==4
 assert toggles.children[4].children[0].children[0].children[0].keystrokes==['cmd-s']
 assert fields.children.len==5 && fields.children[4].children.len==2
 assert fields.children[4].children[0].children[0].children[0].children[0].children[1].tooltip_text or {''} == 'This is content for this tooltip!'
 assert checkbox_scope()==switch_scope() && switch_scope()==switch_field_scope()
 assert checkbox_description().contains('multiple choice') && switch_description_text().contains('binary') && switch_field_description().contains('description')
}
fn release_path() string {return os.join_path(@VMODROOT,'build','tmp','uitoggle-release-${os.getpid()}')}
fn counted_release(id u64) {path:=release_path();old:=os.read_file(path) or {''};os.write_file(path,old+'${id},') or {panic(err)}}
fn build_and_release(theme &ui.Theme) {
 plan:=new_switch(ui.element_id('owned'),.selected).on_click(ui.native_callback(81,counted_release)).tab_index(1).render(theme)
 assert plan.listeners.len==1 && plan.children[0].listeners.len==1
 assert !os.exists(release_path())
}
fn test_shared_native_callback_releases_once_after_both_render_handlers_drop() {
 path:=release_path();os.rm(path) or {}
 t:=fixture_theme();build_and_release(&t)
 releases:=os.read_file(path) or {panic(err)}
 assert releases=='81,'
 os.rm(path) or {panic(err)}
}
