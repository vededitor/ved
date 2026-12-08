module gpuiinputexample
fn test_grapheme_navigation_and_selection_reversal() {
 mut input:=new_text_input('a👩‍👩‍👧‍👦éz','',1);mut host:=InputHost{}
 input.move_to(1,mut host);input.right(mut host)
 assert input.cursor_offset()==1+'👩‍👩‍👧‍👦'.len
 input.select_left(mut host);assert input.selection_reversed && input.selected_range.start==1
 input.select_right(mut host);assert input.selected_range.start==input.selected_range.end
 input.right(mut host);assert input.cursor_offset()==input.content.len-1
}
fn test_delete_backspace_and_boundary_bells() {
 mut input:=new_text_input('a😀b','',1);mut host:=InputHost{}
 input.backspace(mut host);assert host.bells==1 && input.content=='a😀b'
 input.move_to(1,mut host);input.delete(mut host);assert input.content=='ab' && input.cursor_offset()==1
 input.backspace(mut host);assert input.content=='b' && input.cursor_offset()==0
 input.end(mut host);input.delete(mut host);assert host.bells==2
}
fn test_clipboard_cut_copy_and_newline_paste() {
 mut input:=new_text_input('hello world','',1);mut host:=InputHost{}
 input.move_to(0,mut host);input.select_to(5,mut host);input.copy(mut host)
 assert host.clipboard or {''} == 'hello'
 input.cut(mut host);assert input.content==' world'
 host.clipboard='x\ny';input.paste(mut host);assert input.content=='x y world'
}
fn test_utf16_conversion_clips_and_rounds_scalar_boundaries() {
 input:=new_text_input('a😀b','',1)
 assert input.offset_from_utf16(2)==5 && input.offset_to_utf16(3)==3
 text,actual:=input.text_for_range(Range{start:2,end:99})
 assert text=='b' && actual==Range{start:3,end:4}
 assert input.text_length_utf16()==4
}
fn test_marked_composition_range_replacement_and_selection() {
 mut input:=new_text_input('ab','',1);mut host:=InputHost{}
 input.move_to(1,mut host)
 marked:='😀x';input.replace_and_mark_text_in_range(none,&marked,Range{start:0,end:2},mut host)
 assert input.content=='a😀xb'
 assert input.marked_text_range() or {Range{}} == Range{start:1,end:4}
 assert input.selected_text_range().range==Range{start:1,end:3}
 commit:='ok';input.replace_text_in_range(none,&commit,mut host)
 assert input.content=='aokb' && input.marked_text_range()==none && input.cursor_offset()==3
}
fn test_composition_clamps_relative_selected_range_and_unmark() {
 mut input:=new_text_input('abc','',1);mut host:=InputHost{}
 text:='😀';input.replace_and_mark_text_in_range(Range{start:1,end:2},&text,Range{start:99,end:100},mut host)
 assert input.content=='a😀c' && input.selected_text_range().range==Range{start:3,end:3}
 input.unmark_text(mut host);assert input.marked_text_range()==none
}
fn test_mouse_hit_testing_and_drag_shift_selection() {
 mut input:=new_text_input('abc','',1);mut host:=InputHost{}
 empty:=[]TextRun{};input.last_layout=monospace_shape(&input.content,10,&empty);input.last_bounds=Bounds{x:10,y:20,width:18,height:15}
 input.on_mouse_down(Point{x:16,y:25},false,mut host);assert input.cursor_offset()==1 && host.virtual_keyboard_requests==1
 input.on_mouse_move(Point{x:100,y:25},mut host);assert input.selected_range==Range{start:1,end:3}
 input.on_mouse_up();input.on_mouse_move(Point{x:0,y:0},mut host);assert input.selected_range==Range{start:1,end:3}
 assert input.index_for_mouse_position(Point{x:15,y:19})==0
 assert input.index_for_mouse_position(Point{x:15,y:36})==3
}
fn test_layout_paint_transfer_stale_layout_and_ime_geometry() {
 mut input:=new_text_input('ab','placeholder',1);mut host:=InputHost{}
 input.move_to(1,mut host);element:=TextElement{};bounds:=Bounds{x:10,y:10,width:100,height:30}
 state:=element.prepaint(&input,bounds,20,0x112233ff,monospace_shape)
 assert state.cursor or {PaintQuad{}}.bounds.width==2
 output:=element.paint(mut input,state,bounds,30,true) or {panic(err)}
 assert output.quads.len==1 && output.text=='ab'
 range:=input.bounds_for_range(Range{start:0,end:1},bounds) or {panic('bounds')};assert range.x==10 && range.width==12
 assert input.character_index_for_point(Point{x:22,y:20}) or {-1} == 1
 text:='x';input.replace_text_in_range(none,&text,mut host)
 assert input.bounds_for_range(Range{start:0,end:1},bounds)==none
}
fn test_placeholder_marked_runs_and_reset() {
 mut input:=new_text_input('','Type here',1);mut host:=InputHost{};element:=TextElement{}
 placeholder:=element.prepaint(&input,Bounds{height:30},20,0x112233ff,monospace_shape)
 assert placeholder.line or {ShapedLine{}}.text=='Type here' && placeholder.runs[0].color==0x00000033
 text:='word';input.replace_and_mark_text_in_range(none,&text,none,mut host)
 marked:=element.prepaint(&input,Bounds{height:30},20,0x112233ff,monospace_shape)
 assert marked.runs.len==1 && marked.runs[0].underline
 input.reset(mut host);assert input.content=='' && input.last_layout==none && input.marked_range==none && input.selected_range==Range{}
}
fn test_application_actions_history_and_platform_entry_points() {
 assert run_example(false,'US')==none
 mut app:=start(true,'US') or {panic('app')};mut host:=InputHost{}
 assert app.web_initialized && app.bindings.len==14 && app.bounds.width==300
 app.example.observe_keystroke(KeyEvent{unparsed:'a',key_char:'a'})
 app.example.observe_keystroke(KeyEvent{unparsed:'enter',key_char:'\n'})
 rendered:=app.example.render();assert rendered.recent[0]=='enter -> "\\n"' && rendered.keyboard_label=='Keyboard US'
 app.dispatch(.show_character_palette,mut host);assert host.character_palette_requests==1
 app.dispatch(.quit,mut host);assert app.quit
 app.example.on_reset_click(mut host);assert app.example.recent_keystrokes.len==0
}
