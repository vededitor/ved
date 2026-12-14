// vtest vflags: -ownership -gc none
module threaditem

fn test_status_and_agent_icon_precedence() {
 theme:=Theme{}
 for status in [AgentThreadStatus.completed,.unconfirmed,.running,.waiting_for_confirmation,.error] {
  row:=new_thread_item('id','Title').icon('AiClaude').notified(true).status(status).render(&theme)
  expected:=match status {.completed{'Circle'} .unconfirmed{'Info'} .running{'LoadCircle'} .waiting_for_confirmation{'Warning'} .error{'Close'}}
  assert row.children[0].children[0].children[0].children[0].text==expected
  assert row.tooltip.len==if status in [.error,.waiting_for_confirmation]{1}else{0}
 }
 character:=new_thread_item('char','Title').icon_char('X').custom_icon_from_external_svg('icon.svg').render(&theme)
 assert character.children[0].children[0].children[0].children[0].text=='X'
 svg:=new_thread_item('svg','Title').custom_icon_from_external_svg('icon.svg').render(&theme)
 assert svg.children[0].children[0].children[0].children[0].kind==.external_svg
}
fn test_title_generating_and_transparent_fallback() {
 transparent:=Theme{opaque_window:false}
 row:=new_thread_item('a','Title').title_generating(true).render(&transparent)
 title:=&row.children[0].children[0].children[1]
 assert title.animation.kind==.pulse
 assert title.animation.opacity_start==f32(0.4)
 assert title.style.truncate
 assert row.children[0].children.len==1
 opaque:=Theme{}
 highlighted:=new_thread_item('a','Title').highlight_positions([0,1]).render(&opaque)
 assert highlighted.children[0].children[0].children[1].kind==.highlighted_label
 assert highlighted.children[0].children.len==2
 assert (highlighted.children[0].children[1].gradient or {panic('gradient')}).width_px==64
 slot:=new_thread_item('a','Title').title_generating(true).title_slot(label('Custom')).render(&opaque)
 assert slot.children[0].children[0].children[1].text=='Custom'
 translucent:=new_thread_item('a','Title').base_bg(Hsla{a:0.4}).render(&opaque)
 assert translucent.children[0].children.len==1
}
fn test_metadata_filter_separators_and_diff_defaults() {
 theme:=Theme{}
 row:=new_thread_item('a','Title').project_name('remote').project_paths(paths(['/projects/zed','/','/projects/slides/'])).worktrees([
 ThreadItemWorktreeInfo{worktree_name:'ignored',kind:.main},
 ThreadItemWorktreeInfo{kind:.linked},
 ThreadItemWorktreeInfo{kind:.linked,branch_name:'feature'},
 ThreadItemWorktreeInfo{kind:.linked,worktree_name:'linked',branch_name:'main',highlight_positions:[0]}]).added(5).timestamp('1h').archived(true).render(&theme)
 meta:=&row.children[1]
 assert meta.children.len==12
 assert meta.children[1].text=='Archive'
 assert meta.children[2].text=='remote'
 assert meta.children[3].text=='•'
 assert meta.children[4].text=='zed, slides'
 assert meta.children[6].children[0].text=='GitBranch'
 assert meta.children[7].children[1].kind==.highlighted_label
 assert meta.children[7].children[2].text=='/'
 assert meta.children[9].kind==.diff_stat
 assert meta.children[9].added==5
 assert meta.children[9].removed==0
 assert meta.children[11].text=='1h'
 only_main:=new_thread_item('a','Title').archived(true).worktrees([ThreadItemWorktreeInfo{kind:.main,worktree_name:'main'}]).render(&theme)
 assert only_main.children.len==1
}
struct TestRuntime {mut: calls []u64 stops int hovered bool}
fn (mut r TestRuntime) stop_propagation() {r.stops++}
fn (mut r TestRuntime) invoke(id u64,event &InputEvent) {r.calls<<id;r.hovered=event.hovered}
fn test_action_padding_stops_down_and_callbacks_transfer() {
 theme:=Theme{}
 row:=new_thread_item('a','Title').hovered(true).on_click(callback(7,fn(id u64){assert id==7})).on_hover(callback(8,fn(id u64){assert id==8})).action_slot(icon('Trash')).render(&theme)
 mut runtime:=TestRuntime{}
 action:=&row.children[0].children[2]
 assert action.children.len==2
 assert action.children[1].dispatch(&InputEvent{kind:.left_down},mut runtime)
 assert runtime.stops==1
 assert runtime.calls.len==0
 assert row.dispatch(&InputEvent{kind:.click},mut runtime)
 assert row.dispatch(&InputEvent{kind:.hover,hovered:true},mut runtime)
 assert runtime.calls==[u64(7),8]
 assert runtime.hovered
}
fn test_selection_focus_visibility_and_preview() {
 theme:=Theme{panel_focused_border:Hsla{h:0.4},ghost_element_selected:Hsla{l:0.3}}
 row:=new_thread_item('a','Title').selected(true).focused(true).rounded(true).icon_visible(false).render(&theme)
 assert row.style.rounded_small
 assert (row.style.border_color or {panic('border')}).h==f32(0.4)
 assert row.children[0].children[0].children[0].style.invisible
 assert (row.children[0].children[1].gradient or {panic('gradient')}).base.overlay!=none
 examples:=preview(&theme)
 assert examples.children.len==19
 assert examples.children[9].text=='Main Worktree (hidden) + Changes + Timestamp'
 assert scope()=='Agent'
}
fn test_shared_paths_and_borrowed_title_lifetimes() {
 bundle:=paths(['/one/zed'])
 weak:=bundle.downgrade()
 {
  owned:=new_thread_item('a','Shared').project_paths(bundle.clone())
  assert *owned.title_view()=='Shared'
  row:=owned.render(&Theme{})
  assert row.children.len==2
  assert bundle.strong_count()==1
 }
 assert bundle.strong_count()==1
 if live:=weak.upgrade(){assert live.strong_count()==2}else{assert false}
}
fn count_release(id u64) {
 unsafe { mut count:=&int(voidptr(id)); *count += 1 }
}
fn test_native_callback_released_once() {
 mut released:=0
 {
  row:=new_thread_item('id','Owned callbacks').on_click(callback(u64(voidptr(&released)),count_release)).render(&Theme{})
  assert row.listeners.len==2
  assert released==0
 }
 assert released==1
}

fn test_unix_backslash_is_a_filename_byte() {
 $if !windows {
  input:='/projects/zed\\folder'
  assert path_basename(&input) or {panic('basename')}=='zed\\folder'
  row:=new_thread_item('path','Title').project_paths(paths([input.clone()])).render(&Theme{})
  assert row.children[1].children[1].text=='zed\\folder'
 }
}
