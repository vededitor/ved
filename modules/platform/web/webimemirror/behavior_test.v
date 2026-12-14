module webimemirror
fn dispatch(mut mirror ImeMirror,doc &Document) { job:=mirror.schedule_sync() or {panic('missing task')}; mirror.run_scheduled(job,doc) }
fn test_configuration_and_keyboard_state() {
 mut mirror:=new(true)
 assert mirror.is_focused() && !mirror.virtual_keyboard_enabled()
 font:='font-size'; assert mirror.style(&font) or {''} == '16px'
 mirror.apply_configuration(Configuration{suggestions:true,autocorrect:true,autocapitalize:.sentences,input_action:.send})
 key:='enterkeyhint'; assert mirror.attribute(&key) or {''} == 'send'
 mirror.apply_configuration(Configuration{})
 assert mirror.attribute(&key)==none
 mirror.set_virtual_keyboard_enabled(true); assert mirror.virtual_keyboard_enabled()
 mirror.blur(); assert !mirror.is_focused(); mirror.focus(); assert mirror.is_focused()
}
fn test_coalescing_and_unchanged_window_do_not_write() {
 mut mirror:=new(false); doc:=Document{text:'hello world',selection:Range{start:11,end:11}}
 job:=mirror.schedule_sync() or {panic('job')}
 assert mirror.schedule_sync()==none
 mirror.run_scheduled(job,&doc)
 v,s:=mirror.writes(); assert v==1 && s==1
 dispatch(mut mirror,&doc)
 v2,s2:=mirror.writes(); assert v2==v && s2==s
 assert mirror.value()=='hello world'
}
fn test_caret_move_changes_selection_only() {
 mut mirror:=new(false); doc:=Document{text:'hello world',selection:Range{start:11,end:11}}
 dispatch(mut mirror,&doc)
 moved:=Document{text:'hello world',selection:Range{start:3,end:3}}
 dispatch(mut mirror,&moved)
 v,s:=mirror.writes(); assert v==1 && s==2
 assert mirror.stored_selection()==Range{start:3,end:3}
}
fn test_pending_browser_selection_is_not_overwritten_until_rejected() {
 mut mirror:=new(false); doc:=Document{text:'hello world',selection:Range{start:11,end:11}}
 dispatch(mut mirror,&doc)
 mirror.observe_browser_edit('hello world',Range{start:6,end:11})
 dispatch(mut mirror,&doc)
 assert mirror.selection_start()==?int(6)
 mirror.reject_selection_import(); dispatch(mut mirror,&doc)
 assert mirror.selection_start()==?int(11)
}
fn test_composition_defers_and_adoption_does_not_echo() {
 mut mirror:=new(false); composing:=Document{text:'compose',selection:Range{start:7,end:7},composing:true}
 dispatch(mut mirror,&composing)
 assert mirror.value()==''
 mirror.observe_browser_edit('compose',Range{start:7,end:7}); mirror.adopt_element_state()
 doc:=Document{text:'compose',selection:Range{start:7,end:7}}
 dispatch(mut mirror,&doc)
 v,s:=mirror.writes(); assert v==0 && s==0
 assert mirror.stored_text()=='compose'
}
fn test_editable_range_never_leaks_and_stale_hint_rebuilds() {
 mut mirror:=new(false)
 doc:=Document{text:'secret editable secret',selection:Range{start:10,end:10},editable_range:Range{start:7,end:15}}
 dispatch(mut mirror,&doc)
 assert mirror.value()=='editable' && mirror.window_start_hint()==7
 changed:=Document{text:'secret EDITABLE secret',selection:Range{start:10,end:10},editable_range:Range{start:7,end:15}}
 dispatch(mut mirror,&changed)
 assert mirror.value()=='EDITABLE'
}
fn test_utf16_window_offsets_and_clamping() {
 text:='a😀b'
 assert utf16_len(&text)==4
 extracted,range:=text_for_range(&text,Range{start:2,end:3})
 assert extracted=='😀' && range==Range{start:1,end:3}
 mut mirror:=new(false); doc:=Document{text:'a😀b',selection:Range{start:3,end:3}}
 dispatch(mut mirror,&doc)
 assert mirror.selection_start()==?int(3)
 beyond:=Document{text:'a😀b',selection:Range{start:99,end:99}}
 dispatch(mut mirror,&beyond)
 assert mirror.stored_selection()==Range{start:4,end:4}
}
fn test_removal_invalidates_pending_task_and_no_handler_clears() {
 mut mirror:=new(false); doc:=Document{text:'abc',selection:Range{start:1,end:1}}
 dispatch(mut mirror,&doc)
 empty:=Document{}
 dispatch(mut mirror,&empty)
 assert mirror.value()=='' && mirror.stored_selection()==Range{}
 job:=mirror.schedule_sync() or {panic('job')}; mirror.remove(); mirror.run_scheduled(job,&doc)
 assert mirror.value()=='' && mirror.schedule_sync()==none && !mirror.is_focused()
}
