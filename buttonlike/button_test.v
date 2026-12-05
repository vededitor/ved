// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module buttonlike

import os
import sync.arc

fn fixture_theme() Theme {
 return Theme{
  text:hsla(0,0,0.1,1),text_muted:hsla(0,0,0.2,1),text_accent:hsla(0,0,0.3,1),text_disabled:hsla(0,0,0.4,1),
  element_background:hsla(0,0,0.5,0.8),element_active:hsla(0,0,0.6,1),element_disabled:hsla(0,0,0.7,1),
  ghost_element_background:hsla(0,0,0.8,0.1),ghost_element_hover:hsla(0,0,0.9,0.2),ghost_element_active:hsla(0,0,0.4,0.3),ghost_element_disabled:hsla(0,0,0.3,0.4),
  border:hsla(0.1,1,0.5,1),border_variant:hsla(0.2,1,0.5,1),border_focused:hsla(0.3,1,0.5,1),border_disabled:hsla(0.4,1,0.5,1),
  surface_background:hsla(0.1,0.2,0.3,1),elevated_surface_background:hsla(0.2,0.3,0.4,1),background:hsla(0.3,0.4,0.5,1),
  info_background:hsla(0.1,0.5,0.8,1),info_border:hsla(0.2,0.5,0.8,1),error_background:hsla(0.3,0.5,0.8,1),error_border:hsla(0.4,0.5,0.8,1),warning_background:hsla(0.5,0.5,0.8,1),warning_border:hsla(0.6,0.5,0.8,1),success_background:hsla(0.7,0.5,0.8,1),success_border:hsla(0.8,0.5,0.8,1),
 }
}
fn test_style_tables_cover_every_variant_and_state() {
 t:=fixture_theme();custom:=hsla(0.9,0.6,0.7,1)
 variants:=[ButtonStyle{kind:.filled},ButtonStyle{kind:.tinted,tint:.error},ButtonStyle{kind:.outlined},ButtonStyle{kind:.outlined_ghost},ButtonStyle{kind:.outlined_custom,custom:custom},ButtonStyle{kind:.subtle},ButtonStyle{kind:.transparent}]
 enabled_background:=[t.element_background,t.error_background,t.element_background,Hsla{},Hsla{},t.ghost_element_background,Hsla{}]
 enabled_border:=[Hsla{},t.error_border,t.border_variant,t.border_variant,custom,Hsla{},Hsla{}]
 active_background:=[t.element_active,t.error_background,t.element_active,Hsla{},t.element_active,t.ghost_element_active,Hsla{}]
 focus_background:=[t.element_background,t.error_background,t.ghost_element_background,Hsla{},t.ghost_element_background,t.ghost_element_background,Hsla{}]
 disabled_background:=[t.element_disabled,t.error_background,t.element_disabled,Hsla{},t.element_disabled,t.ghost_element_disabled,Hsla{}]
 for index,style in variants {
  assert style.enabled(none,&t).background==enabled_background[index]
  assert style.enabled(none,&t).border_color==enabled_border[index]
  assert style.active(&t).background==active_background[index]
  assert style.focused(&t).background==focus_background[index]
  assert style.disabled(none,&t).background==disabled_background[index]
 }
 assert TintColor.accent.button_like_style(&t).background==t.info_background
 assert TintColor.warning.button_like_style(&t).border_color==t.warning_border
 assert TintColor.success.to_color()==.success
 assert ButtonStyle{kind:.tinted,tint:.warning}.to_color()==.warning
 assert ButtonStyle{}.to_color()==.default_
}
fn test_hover_alpha_elevation_and_theme_darken() {
 t:=fixture_theme();light:=Theme{...t,light:true}
 filled:=ButtonStyle{kind:.filled}
 assert filled.hovered(none,&t).background.a==f32(0.4)
 assert filled.enabled(.surface,&t).background==t.surface_background
 assert filled.enabled(.elevated_surface,&t).background==t.elevated_surface_background
 assert filled.enabled(.modal_surface,&t).background==t.background
 assert filled.enabled(.editor_surface,&t).background==t.element_background
 tinted:=ButtonStyle{kind:.tinted}
 assert tinted.hovered(none,&t).background.l==t.info_background.l-f32(0.2)
 assert tinted.hovered(none,&light).background.l==t.info_background.l-f32(0.05)
 transparent:=ButtonStyle{kind:.transparent}
 assert transparent.hovered(none,&t).label_color==t.text_muted
 assert transparent.focused(&t).label_color==t.text_accent
}
fn test_render_keeps_original_outline_geometry_and_enabled_disabled_colors() {
 t:=fixture_theme()
 mut button:=new_button(element_id('selected')).style(ButtonStyle{kind:.outlined}).selected_style(ButtonStyle{kind:.tinted,tint:.success}).toggle_state(true).tab_index(4).disabled(true)
 button=button.aria_label('Run').aria_description('Run the task').aria_value('ready').aria_keyshortcuts('Ctrl-S').aria_expanded(true)
 plan:=button.render(&t)
 assert plan.style.border_width==1
 assert plan.style.background or {panic('background')} == t.success_background
 assert plan.style.cursor or {panic('cursor')} == .not_allowed
 assert plan.hover.background==none && plan.active.background==none
 assert plan.accessibility.tab_index or {-1} == 4 && !plan.accessibility.tab_stop
 assert plan.accessibility.toggled or {panic('toggled')} == .on
 assert plan.accessibility.label or {''} == 'Run'
 assert plan.accessibility.description or {''} == 'Run the task'
 assert plan.accessibility.value or {''} == 'ready'
 assert plan.accessibility.keyshortcuts or {''} == 'Ctrl-S'
 assert plan.accessibility.expanded or {false}
 subtle:=new_button(element_id('subtle')).selected_style(ButtonStyle{kind:.outlined}).toggle_state(true).render(&t)
 assert subtle.style.border_width==0
 assert subtle.focus_visible.background!=none && subtle.focus_visible.border_color==none
}
fn test_geometry_builders_children_focus_and_component_preview() {
 t:=fixture_theme()
 sizes:=[ButtonSize.large,.medium,.default_,.compact,.none]
 heights:=[f32(2),1.75,1.375,1.125,1]
 for index,size in sizes {assert size.rems()==heights[index]}
 owner:=arc.new(NativeLease{id:9,release:empty_release})
 button:=new_rounded_left(element_id('geometry')).height(px(40)).width(px(120)).opacity(0.5).track_focus(&owner).visible_on_hover('group').child(label('first')).child(label('second'))
 plan:=button.render(&t)
 assert plan.style.height or {panic('height')} == px(40)
 assert plan.style.width or {panic('width')} == px(120)
 assert plan.style.opacity==0.5 && plan.style.text_center
 assert plan.style.corners==left_rounding
 assert plan.visible_on_hover or {''} == 'group'
 assert plan.children[0].text=='first' && plan.children[1].text=='second'
 assert owner.strong_count()==2
 automatic:=new_rounded_all(element_id('auto')).auto_height().full_width().render(&t)
 assert automatic.style.height or {panic('height')}.unit==.auto
 assert automatic.style.width or {panic('width')} == relative(1)
 preview:=component_preview(&t)
 assert preview.children.len==2 && preview.children[0].children.len==5
 assert preview.children[1].children.len==3
 assert preview.children[1].children[2].children[0].children.len==2
 assert component_scope()=='Input' && component_sort_name()=='ButtonZ'
 assert component_description().contains('prebuilt buttons')
}
struct TestRuntime {
mut:
 calls []string
 click ClickEvent
}
fn (mut h TestRuntime) prevent_default() {h.calls << 'prevent'}
fn (mut h TestRuntime) stop_propagation() {h.calls << 'stop'}
fn (mut h TestRuntime) invoke_click(id u64,event &ClickEvent) {h.calls << 'click:${id}';h.click=*event}
fn (mut h TestRuntime) invoke_toggle(id u64,state ToggleState,_ &ClickEvent,_ bool) {h.calls << 'toggle:${id}:${state}'}
fn (mut h TestRuntime) invoke_accessibility(id u64,_ &[]ActionData) {h.calls << 'a11y:${id}'}
fn (mut h TestRuntime) invoke_tooltip(id u64) NativeView {h.calls << 'tooltip:${id}';return NativeView{owner:arc.new(NativeLease{id:id,release:empty_release})}}
fn test_pointer_event_order_and_synthetic_right_click() {
 t:=fixture_theme();mut h:=TestRuntime{}
 mut plan:=new_button(element_id('events')).on_click(native_callback(1,empty_release)).on_right_click(native_callback(2,empty_release)).render(&t)
 assert plan.dispatch(&InputEvent{kind:.left_down},mut h)
 assert plan.dispatch(&InputEvent{kind:.click},mut h)
 assert plan.dispatch(&InputEvent{kind:.right_down},mut h)
 assert plan.dispatch(&InputEvent{kind:.right_up,position:Point{x:5,y:7},modifiers:Modifiers{shift:true}},mut h)
 assert h.calls==['prevent','stop','click:1','prevent','stop','stop','click:2']
 assert h.click.kind==.mouse && h.click.down.button==.right && h.click.up.button==.right
 assert h.click.down.position==Point{x:5,y:7} && h.click.up.position==Point{x:5,y:7}
 assert h.click.down.modifiers.shift && h.click.down.click_count==1 && !h.click.down.first_mouse
}
fn test_disabled_keeps_tooltips_and_accessibility_handlers() {
 t:=fixture_theme();mut h:=TestRuntime{}
 mut plan:=new_button(element_id('disabled')).disabled(true).on_click(native_callback(1,empty_release)).on_right_click(native_callback(2,empty_release)).tooltip(native_callback(3,empty_release)).hoverable_tooltip(native_callback(4,empty_release)).on_a11y_action('expand',native_callback(5,empty_release)).render(&t)
 assert !plan.dispatch(&InputEvent{kind:.click},mut h)
 assert !plan.dispatch(&InputEvent{kind:.right_down},mut h)
 assert !plan.dispatch(&InputEvent{kind:.accessibility,action:'collapse'},mut h)
 assert plan.dispatch(&InputEvent{kind:.accessibility,action:'expand'},mut h)
 _=plan.open_tooltip(false,mut h) or {panic('tooltip')}
 _=plan.open_tooltip(true,mut h) or {panic('hover tooltip')}
 assert h.calls==['a11y:5','tooltip:3','tooltip:4']
}
fn release_path() string {return os.join_path(@VMODROOT,'build','tmp','buttonlike-release-${os.getpid()}')}
fn count_release(id u64) {
 path:=release_path();previous:=os.read_file(path) or {''}
 os.write_file(path,previous+'${id},') or {panic(err)}
}
fn own_callbacks_until_plan_drops(theme &Theme) {
 plan:=new_button(element_id('captures')).on_click(native_callback(71,count_release)).tooltip(native_callback(72,count_release)).render(theme)
 assert plan.listeners.len==2
 assert !os.exists(release_path())
}
fn test_native_callback_captures_move_and_release_exactly_once() {
 path:=release_path();os.rm(path) or {}
 t:=fixture_theme();own_callbacks_until_plan_drops(&t)
 releases:=os.read_file(path) or {panic(err)}
 assert releases.count('71,')==1 && releases.count('72,')==1
 os.rm(path) or {panic(err)}
}
