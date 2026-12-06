module aisettingitem
fn test_status_and_source_mapping() {
 assert AiSettingItemStatus.stopped.indicator_color()==none
 assert (AiSettingItemStatus.starting.indicator_color() or {panic('color')})==Color.muted
 assert (AiSettingItemStatus.running.indicator_color() or {panic('color')})==Color.success
 assert (AiSettingItemStatus.error.indicator_color() or {panic('color')})==Color.error
 assert (AiSettingItemStatus.auth_required.indicator_color() or {panic('color')})==Color.warning
 assert (AiSettingItemStatus.client_secret_required.indicator_color() or {panic('color')})==Color.warning
 assert AiSettingItemStatus.authenticating.is_animated()
 assert !AiSettingItemStatus.running.is_animated()
 assert AiSettingItemStatus.authenticating.tooltip_text()=='Waiting for Authorization…'
 label:='Server'
 assert AiSettingItemSource.registry.tooltip_text(&label)=='Server was installed from the ACP registry.'
 assert AiSettingItemSource.custom.icon_name()=='zed_src_custom'
}
fn test_builder_render_layout_actions_and_details() {
 rendered:=new_item('one','postgres',.running,.extension).detail_label('3 tools').action(button('toggle','check')).details(label('Info')).render()
 assert rendered.kind=='v_flex' && rendered.id=='one'
 assert rendered.children.len==2
 row:=&rendered.children[0]
 assert row.children.len==2
 names:=&row.children[0]
 assert names.children.len==4
 assert names.children[0].children.len==2
 assert (names.children[0].children[1].color or {panic('color')})==Color.success
 assert *(names.children[1].text or {panic('label')}).get()=='postgres'
 assert *(names.children[3].text or {panic('detail')}).get()=='3 tools'
 assert row.children[1].children[0].id=='toggle'
}
fn test_ascii_avatar_unicode_avatar_and_animation() {
 animated:=new_item('a','élan',.starting,.registry).render()
 container:=&animated.children[0].children[0].children[0]
 animation:=container.children[0].animation or {panic('animation')}
 assert animation.seconds==2 && animation.repeat
 assert animation.opacity_min==0.4 && animation.opacity_max==0.8
 avatar:=&container.children[0].children[0]
 assert *(avatar.children[0].text or {panic('avatar')}).get()=='é'
 plain:=new_item('b','zed',.stopped,.custom).render()
 assert plain.children[0].children[0].children[0].children.len==1
 ascii_avatar:=&plain.children[0].children[0].children[0].children[0]
 assert *(ascii_avatar.children[0].text or {panic('ascii')}).get()=='Z'
 empty:=new_item('c','',.stopped,.custom).render()
 question:=&empty.children[0].children[0].children[0].children[0]
 assert *(question.children[0].text or {panic('empty')}).get()=='?'
}
fn test_full_component_preview() {
 examples:=preview()
 assert examples.children.len==6
 assert scope()=='Agent'
 assert description().contains('associated actions.')
 assert *(examples.children[5].text or {panic('example')}).get()=='Error with details'
 assert examples.children[5].children[0].children[0].children.len==2
}
