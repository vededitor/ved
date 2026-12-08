module syntaxtreeview
import sync.arc
fn layer(language string,start int,end int) arc.Arc[SyntaxLayer] {
 return arc.new(SyntaxLayer{language:language,nodes:[Node{kind:'root',named:true,range:Range{start:start,end:end},start_position:Point{column:start},end_position:Point{column:end}},Node{kind:'identifier',named:true,field_name:'left',range:Range{start:start,end:start+3},parent:0,end_position:Point{column:3}},Node{kind:'=',range:Range{start:start+3,end:start+4},parent:0,start_position:Point{column:3},end_position:Point{column:4}},Node{kind:'identifier',named:true,range:Range{start:start+4,end:end},parent:0,start_position:Point{column:4},end_position:Point{column:end}}]})
}
fn editor(id u64,title string) Editor {return new_editor(id,EditorData{title:title,buffers:[BufferSnapshot{id:1,layers:[layer('Rust',0,8)]}],excerpts:[Excerpt{buffer_id:1,buffer_end:8}],selection:Range{start:3,end:4}})}
fn test_node_selection_boundary_and_virtualized_rows() {
 workspace:=new_workspace();init(&workspace);source:=editor(1,'file.rs');view:=new(&workspace,100,source.clone())
 assert view.selected_descendant()==?int(2)
 output:=view.render(Range{start:1,end:3});assert output.total_count==4 && output.rows.len==2 && output.rows[1].selected
 assert output.rows[0].field_name or {''} == 'left'
 assert output.rows[1].kind=='"="' && output.rows[1].depth==1
 source.select(Range{start:1,end:7},false);assert view.editor_updated(false);assert view.selected_descendant()==?int(0)
}
fn test_last_active_editor_is_distinct_until_requested() {
 workspace:=new_workspace();a:=editor(1,'a.rs');b:=editor(2,'b.rs');view:=new(&workspace,100,a.clone())
 view.handle_item_updated(b.clone());assert view.active_editor_id()==?u64(1)
 mut toolbar:=new_toolbar();assert toolbar.set_active_pane_item(view.clone())==.primary_left
 assert toolbar.render_update_button() or {''} == "Update view to 'b.rs'"
 view.update_active_editor();assert view.active_editor_id()==?u64(2) && toolbar.render_update_button()==none
}
fn test_editor_removal_activates_retained_last_editor() {
 workspace:=new_workspace();a:=editor(1,'a');b:=editor(2,'b');view:=new(&workspace,100,a.clone());view.handle_item_updated(b.clone())
 view.handle_item_removed(1);assert view.active_editor_id()==?u64(2)
 view.handle_item_removed(2);assert view.active_editor_id()==none
}
fn test_no_language_editor_is_replaced_automatically() {
 workspace:=new_workspace();plain:=new_editor(1,EditorData{title:'plain',buffers:[BufferSnapshot{id:1}],excerpts:[Excerpt{buffer_id:1,buffer_end:5}]});view:=new(&workspace,100,plain)
 assert view.render(Range{}).empty_title=='Current editor has no associated language'
 view.handle_item_updated(editor(2,'rs'));assert view.active_editor_id()==?u64(2)
}
fn test_highlights_selection_and_multibuffer_offsets() {
 workspace:=new_workspace();source:=new_editor(1,EditorData{title:'file',buffers:[BufferSnapshot{id:1,layers:[layer('Rust',0,8)]}],excerpts:[Excerpt{buffer_id:1,buffer_end:8,multibuffer_start:20}],selection:Range{start:23,end:24}});view:=new(&workspace,100,source.clone())
 assert view.hover_node(1) && !view.hover_node(1)
 highlights:=source.highlights();assert highlights.len==1 && highlights[0].key==100 && highlights[0].ranges[0]==Range{start:20,end:23}
 assert view.click_node(3)
 selected,reversed:=source.selected();assert selected==Range{start:24,end:28} && reversed
 view.on_removed();assert source.highlights().len==0
}
fn test_reparse_preserves_nearest_layer_of_same_language() {
 workspace:=new_workspace();source:=editor(1,'file');view:=new(&workspace,100,source.clone())
 source.replace_snapshot([BufferSnapshot{id:1,layers:[layer('Other',0,8),layer('Rust',100,108),layer('Rust',1,9)]}],[Excerpt{buffer_id:1,buffer_end:200}],Range{start:4,end:5})
 assert view.editor_updated(true)
 active:=view.active_layer() or {panic('layer')};assert active.get().language=='Rust' && active.get().nodes[0].range.start==1
}
fn test_layer_menu_selection_and_split_are_independent() {
 workspace:=new_workspace();source:=new_editor(1,EditorData{title:'file',buffers:[BufferSnapshot{id:1,layers:[layer('Rust',0,8),layer('SQL',0,8)]}],excerpts:[Excerpt{buffer_id:1,buffer_end:8}]});view:=new(&workspace,100,source.clone())
 mut toolbar:=new_toolbar();toolbar.set_active_pane_item(view.clone())
 menu:=toolbar.render_menu() or {panic('menu')};assert menu.labels.len==2 && menu.labels[1].starts_with('SQL ')
 assert toolbar.select_layer(1) && view.selected_descendant()==none
 active:=view.active_layer() or {panic('layer')};assert active.get().language=='SQL'
 split:=view.clone_on_split(101) or {panic('split')};assert split.focus_handle()==101 && split.active_editor_id()==?u64(1)
 split_layer:=split.active_layer() or {panic('layer')};assert split_layer.get().language=='Rust'
 assert !toolbar.select_layer(99)
}
fn weak_alive(weak &arc.Weak[ViewCell]) bool {if value:=weak.upgrade() {mut owner:=value;owner.drop();return true};return false}
fn retained_weak(workspace &arc.Arc[Workspace]) arc.Weak[ViewCell] {view:=new(workspace,100,none);return view.downgrade()}
fn test_weak_workspace_view_release_and_toolbar_retention() {
 workspace:=new_workspace();init(&workspace);weak:=retained_weak(&workspace)
 assert weak.upgrade()==none && !workspace_action_visible(&workspace)
 mut toolbar:=default_toolbar()
 view:=new(&workspace,100,none);retained:=view.downgrade()
 toolbar.set_active_pane_item(view)
 assert weak_alive(&retained) && workspace_action_visible(&workspace)
 assert toolbar.set_active_pane_item(none)==.hidden
 assert !weak_alive(&retained) && !workspace_action_visible(&workspace)
}
fn test_anonymous_escape_ranges_and_item_contract() {
 newline:='\r\n\t';assert format_anonymous_node_kind(&newline)=='"\\r\\n\\t"'
 quote:='"\\';assert format_anonymous_node_kind(&quote)=='"\\"\\\\"'
 node:=Node{start_position:Point{row:2,column:3},end_position:Point{row:4,column:5}}
 assert format_node_range(&node)=='[3:4 - 5:6]'
 workspace:=new_workspace();view:=new(&workspace,100,none)
 assert view.can_split() && view.tab_content_text()=='Syntax Tree' && view.telemetry_event_text()==none && to_item_events().len==0
 assert view.render(Range{}).empty_title=='Not attached to an editor'
}
