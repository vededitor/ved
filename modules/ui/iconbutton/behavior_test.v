// vtest vflags: -ownership
module iconbutton
import modules.ui.buttonlike
import sync.arc

fn palette() buttonlike.Theme {return buttonlike.Theme{text:buttonlike.hsla(0,0,0.4,1),text_muted:buttonlike.hsla(0,0,0.2,1),text_accent:buttonlike.hsla(0.5,1,0.5,1),text_disabled:buttonlike.hsla(0,0,0.1,1),text_selected:buttonlike.hsla(0,1,0.8,1)}}
fn test_color_precedence_and_hover_alpha() {
 theme:=palette()
 normal:=new_button('n','Check').alpha(0.25).hover_color(.muted).render(&theme,FixedIconMetrics{})
 assert normal.icon.color.a==0.25
 assert (normal.icon.hover_color or {panic('missing hover')}).a==0.25
 selected:=new_button('s','Check').toggle_state(true).selected_icon('Star').selected_icon_color(buttonlike.Color.accent).alpha(0.25).hover_color(.muted).render(&theme,FixedIconMetrics{})
 assert selected.icon.name=='Star'
 assert selected.icon.color==theme.text_accent
 assert selected.icon.hover_color==none
 disabled:=new_button('d','Check').disabled(true).toggle_state(true).selected_style(buttonlike.ButtonStyle{kind:.tinted,tint:.accent}).render(&theme,FixedIconMetrics{})
 assert disabled.icon.color==theme.text_disabled
 assert disabled.icon.hover_color==none
}
fn test_square_geometry_and_accessibility_builders() {
 theme:=palette()
 output:=new_button('id','Check').shape(.square).icon_size(IconSize{kind:.small}).width(buttonlike.px(99)).aria_label('Expand').aria_expanded(true).tab_index(3).render(&theme,FixedIconMetrics{small:27})
 assert (output.base.style.width or {panic('width')}).value==27
 assert (output.base.style.height or {panic('height')}).value==27
 assert output.base.accessibility.label==?string('Expand')
 assert output.base.accessibility.expanded==?bool(true)
 assert output.base.accessibility.tab_index==?i64(3)
 assert output.debug_selector=='ICON-Check'
}
fn test_indicator_and_background_override() {
 theme:=palette()
 color:=buttonlike.hsla(0.2,0.3,0.4,0.5)
 output:=new_button('id','Check').indicator(Indicator{kind:'dot',color:.success}).indicator_border_color(color).active_background(color).hover_background(color).render(&theme,FixedIconMetrics{})
 assert (output.icon.indicator or {panic('indicator')}).kind=='dot'
 assert output.icon.indicator_border_color==?buttonlike.Hsla(color)
 assert output.base.active.background==?buttonlike.Hsla(color)
 assert output.base.hover.background==?buttonlike.Hsla(color)
}
fn release_nothing(_ u64) {}
fn retained_focus() arc.Weak[buttonlike.NativeLease] {
 mut lease:=arc.new(buttonlike.NativeLease{id:1,release:release_nothing})
 weak:=lease.downgrade()
 theme:=palette()
 output:=new_button('f','Check').track_focus(&lease).render(&theme,FixedIconMetrics{})
 lease.drop()
 assert output.base.focus_handles[0].strong_count()==1
 return weak
}
fn test_focus_owner_is_retained_and_dropped() {weak:=retained_focus();assert weak.upgrade()==none}
fn test_preview_covers_every_group() {theme:=palette();groups:=preview(&theme);assert groups.len==5;assert groups[0].examples.len==5;assert groups[3].examples.len==4}

fn test_indicator_and_custom_icon_dimensions() {
 theme:=palette()
 indicator:=new_button('i','Check').shape(.square).icon_size(IconSize{kind:.indicator}).render(&theme,FixedIconMetrics{})
 assert (indicator.base.style.width or {panic('width')}).value==10
 custom:=new_button('c','Check').shape(.square).icon_size(IconSize{kind:.custom,custom_rems:2}).render(&theme,FixedIconMetrics{rem_size:18})
 assert (custom.base.style.width or {panic('width')}).value==108
 assert custom.icon.size.custom_rems==2
}
