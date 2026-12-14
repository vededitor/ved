module vimdelete

import modules.vim.vimchange as vc
import sync.arc

struct Counters {
 changes arc.Atomic[int] @[required]
 deletes arc.Atomic[int] @[required]
 copies arc.Atomic[int] @[required]
 refreshes arc.Atomic[int] @[required]
 stops arc.Atomic[int] @[required]
 transactions arc.Atomic[int] @[required]
 clip arc.Atomic[int] @[required]
 switches arc.Atomic[int] @[required]
 mode arc.Atomic[int] @[required]
 motion_calls arc.Atomic[int] @[required]
 word_calls arc.Atomic[int] @[required]
 subword_calls arc.Atomic[int] @[required]
 object_calls arc.Atomic[int] @[required]
 conversions arc.Atomic[int] @[required]
 edits arc.Atomic[int] @[required]
 selected arc.Atomic[int] @[required]
 records arc.Atomic[int] @[required]
 marks arc.Atomic[int] @[required]
 forced arc.Atomic[int] @[required]
 releases arc.Atomic[int] @[required]
}
fn counters() arc.Arc[Counters] {
 return arc.new(Counters{changes:arc.new_atomic(0),deletes:arc.new_atomic(0),copies:arc.new_atomic(0),refreshes:arc.new_atomic(0),stops:arc.new_atomic(0),transactions:arc.new_atomic(0),clip:arc.new_atomic(1),switches:arc.new_atomic(0),mode:arc.new_atomic(0),motion_calls:arc.new_atomic(0),word_calls:arc.new_atomic(0),subword_calls:arc.new_atomic(0),object_calls:arc.new_atomic(0),conversions:arc.new_atomic(0),edits:arc.new_atomic(0),selected:arc.new_atomic(0),records:arc.new_atomic(0),marks:arc.new_atomic(0),forced:arc.new_atomic(0),releases:arc.new_atomic(0)})
}
struct ExpectedEdit implements IClone { range vc.PointRange text string }
struct Scenario implements IClone {
 text string
 selections []vc.Selection
 adjusted []vc.PointSelection
 after_edit []vc.Selection
 expected_changes [][]vc.Selection
 expected_edits []ExpectedEdit
 expected_ranges []vc.PointRange
 expected_selected []vc.PointRange
 effects vc.SelectionEffects
 copy_kind vc.MotionKind
 count ?u64
 motion_kind ?vc.MotionKind
 motion_start ?vc.DisplayPoint
 motion_end ?vc.DisplayPoint
 object_found bool
 object_mode vc.Mode
 absent_editor bool
 forced_motion bool
}
struct TextSnapshot { text string }
fn (snapshot &TextSnapshot) to_point(point vc.DisplayPoint) vc.Point { return vc.Point{row:point.row,column:point.column} }
fn (snapshot &TextSnapshot) point_to_display(point vc.Point) vc.DisplayPoint { return vc.DisplayPoint{row:point.row,column:point.column} }
fn (snapshot &TextSnapshot) to_offset(point vc.DisplayPoint, _ vc.Bias) u64 {
 lines:=snapshot.text.split('\n')
 mut offset:=u64(0)
 for row,line in lines { if u32(row)==point.row { return offset+point.column }; offset+=u64(line.len+1) }
 return u64(snapshot.text.len)
}
fn (snapshot &TextSnapshot) offset_to_display(offset u64) vc.DisplayPoint {
 mut row:=u32(0); mut column:=u32(0)
 for index,ch in snapshot.text.bytes() { if u64(index)>=offset { break }; if ch==`\n` { row++;column=0 } else {column++} }
 return vc.DisplayPoint{row:row,column:column}
}
fn (snapshot &TextSnapshot) clip_point(point vc.Point,bias vc.Bias) vc.Point {
 lines:=snapshot.text.split('\n')
 row:=if point.row>=u32(lines.len){u32(lines.len-1)}else{point.row}
 line:=lines[row]
 mut column:=if point.column>u32(line.len){u32(line.len)}else{point.column}
 for column>0 && column<u32(line.len) && (line[column]&0xc0)==0x80 {
  if bias==.left {column--}else{column++}
 }
 return vc.Point{row:row,column:column}
}
fn (snapshot &TextSnapshot) clip_display(point vc.DisplayPoint,bias vc.Bias) vc.DisplayPoint { return snapshot.point_to_display(snapshot.clip_point(snapshot.to_point(point),bias)) }
fn (snapshot &TextSnapshot) max_point() vc.Point { lines:=snapshot.text.split('\n');return vc.Point{row:u32(lines.len-1),column:u32(lines.last().len)} }
fn (snapshot &TextSnapshot) line_len(row u32) u32 { lines:=snapshot.text.split('\n');return u32(lines[row].len) }
fn (snapshot &TextSnapshot) chars_at(offset u64) []vc.CharAt {
 mut output:=[]vc.CharAt{};mut at:=u64(0)
 for ch in snapshot.text.runes() { if at>=offset {output<<vc.CharAt{ch:ch,offset:at}};at+=vc.rune_byte_len(ch) }
 return output
}
struct Classifier {}
fn (_ &Classifier) is_whitespace(ch rune) bool { return ch in [` `,`\t`,`\n`,`\r`,rune(0x2003)] }
fn (_ &TextSnapshot) char_classifier_at(_ vc.Point) vc.CharacterClassifier { return Classifier{} }
fn (_ &TextSnapshot) anchor(point vc.DisplayPoint,_ vc.Bias) vc.Anchor { return vc.Anchor{native_payload:'${point.row}:${point.column}'.bytes()} }
fn (_ &TextSnapshot) anchor_to_display(anchor &vc.Anchor) vc.DisplayPoint { parts:=anchor.native_payload.bytestr().split(':');return vc.DisplayPoint{row:parts[0].u32(),column:parts[1].u32()} }
fn (snapshot &TextSnapshot) text_for_range(range vc.PointRange) string {
 a:=snapshot.to_offset(snapshot.point_to_display(range.start),.left)
 b:=snapshot.to_offset(snapshot.point_to_display(range.end),.right)
 return snapshot.text[int(a)..int(b)].clone()
}
struct TestMotion { state arc.Arc[Counters] @[required] scenario Scenario }
fn (motion &TestMotion) expand_selection(_ &vc.Motion,_ &vc.Snapshot,mut selection vc.Selection,times ?u64,_ &vc.TextLayoutDetails,forced bool) ?vc.MotionKind {
 motion.state.get().motion_calls.add(1)
 assert forced==motion.scenario.forced_motion
 assert times==motion.scenario.count
 if point:=motion.scenario.motion_start {selection.start=point}
 if point:=motion.scenario.motion_end {selection.end=point}
 return motion.scenario.motion_kind
}
fn (_ &TestMotion) next_char(snapshot &vc.Snapshot,point vc.DisplayPoint,wrap bool) vc.DisplayPoint {assert !wrap;return snapshot.point_to_display(snapshot.clip_point(vc.Point{row:point.row,column:point.column+1},.right))}
fn (motion &TestMotion) next_word_end(_ &vc.Snapshot,point vc.DisplayPoint,_ bool,times u64,wrap bool,always_advance bool) vc.DisplayPoint {
 assert !wrap
 motion.state.get().word_calls.add(if always_advance{10}else{1})
 return vc.DisplayPoint{row:point.row,column:point.column+u32(times*2)}
}
fn (motion &TestMotion) next_subword_end(_ &vc.Snapshot,point vc.DisplayPoint,_ bool,times u64,wrap bool) vc.DisplayPoint {
 assert !wrap;motion.state.get().subword_calls.add(1)
 return vc.DisplayPoint{row:point.row,column:point.column+u32(times)}
}
struct TestObject {state arc.Arc[Counters] @[required] scenario Scenario}
fn (object &TestObject) expand_selection(_ &vc.Object,_ &vc.Snapshot,mut selection vc.Selection,_ bool,times ?u64) bool {
 object.state.get().object_calls.add(1)
 assert times==object.scenario.count
 if point:=object.scenario.motion_start {selection.start=point}
 if point:=object.scenario.motion_end {selection.end=point}
 return object.scenario.object_found
}
fn (object &TestObject) target_visual_mode(_ &vc.Object,_ vc.Mode,_ bool) vc.Mode {return object.scenario.object_mode}
struct TestEditor implements Drop {state arc.Arc[Counters] @[required] scenario Scenario}
fn (mut editor TestEditor) drop(){editor.state.get().releases.add(1)}
fn (_ &TestEditor) text_layout_details() vc.TextLayoutDetails{return vc.TextLayoutDetails{native_payload:[u8(7)]}}
fn (mut editor TestEditor) begin_transaction(){assert editor.state.get().transactions.add(1)==0}
fn (mut editor TestEditor) end_transaction(){assert editor.state.get().transactions.sub(1)==1}
fn (mut editor TestEditor) set_clip_at_line_ends(enabled bool){editor.state.get().clip.store(if enabled{1}else{0})}
fn (mut editor TestEditor) snapshot() vc.Snapshot{return TextSnapshot{text:editor.scenario.text.clone()}}
fn (mut editor TestEditor) selections() []vc.Selection {
 if editor.state.get().deletes.load()>0 || editor.state.get().conversions.load()>0 {return editor.scenario.after_edit.clone()}
 return editor.scenario.selections.clone()
}
fn (mut editor TestEditor) adjusted_selections() []vc.PointSelection{return editor.scenario.adjusted.clone()}
fn (mut editor TestEditor) change_selections(selections []vc.Selection,effects vc.SelectionEffects){
 index:=editor.state.get().changes.add(1)
 assert effects==editor.scenario.effects
 assert index<editor.scenario.expected_changes.len
 assert selections==editor.scenario.expected_changes[index]
}
fn (mut editor TestEditor) select_ranges(ranges []vc.PointRange,effects vc.SelectionEffects){assert effects==.default_effects;assert ranges==editor.scenario.expected_selected;editor.state.get().selected.add(1)}
fn (mut editor TestEditor) copy_selections_content(kind vc.MotionKind){assert kind==editor.scenario.copy_kind;editor.state.get().copies.add(1)}
fn (mut editor TestEditor) copy_ranges(kind vc.MotionKind,linewise_register bool,ranges []vc.PointRange){assert kind==editor.scenario.copy_kind && !linewise_register;assert ranges==editor.scenario.expected_ranges;editor.state.get().copies.add(1)}
fn (mut editor TestEditor) delete_selections_with_linked_edits(){editor.state.get().deletes.add(1)}
fn (mut editor TestEditor) refresh_edit_prediction(debounce bool,force bool,trigger vc.EditPredictionRequestTrigger){assert debounce && !force && trigger==.buffer_edit;editor.state.get().refreshes.add(1)}
fn (mut editor TestEditor) convert(_ vc.ConvertTarget){editor.state.get().conversions.add(1)}
fn (mut editor TestEditor) edit(range vc.PointRange,text string){index:=editor.state.get().edits.add(1);assert index<editor.scenario.expected_edits.len;assert range==editor.scenario.expected_edits[index].range;assert text==editor.scenario.expected_edits[index].text}
struct TestApp {state arc.Arc[Counters] @[required] scenario Scenario}
fn (mut app TestApp) update_editor() ?vc.Editor{if app.scenario.absent_editor{return none};return TestEditor{state:app.state.clone(),scenario:app.scenario.clone()}}
fn (mut app TestApp) stop_recording(){app.state.get().stops.add(1)}
fn (mut app TestApp) record_current_action(){app.state.get().records.add(1)}
fn (mut app TestApp) store_visual_marks(){app.state.get().marks.add(1)}
fn (mut app TestApp) take_count() ?u64{return app.scenario.count}
fn (mut app TestApp) take_forced_motion(){app.state.get().forced.add(1)}
fn (mut app TestApp) switch_mode(mode vc.Mode,_ bool){app.state.get().switches.add(1);app.state.get().mode.store(int(mode))}
fn context(state &arc.Arc[Counters],scenario &Scenario) vc.Context{return vc.Context{app:TestApp{state:state.clone(),scenario:scenario.clone()},motions:TestMotion{state:state.clone(),scenario:scenario.clone()},objects:TestObject{state:state.clone(),scenario:scenario.clone()}}}
fn selection(id u64,start_row u32,start_column u32,end_row u32,end_column u32) vc.Selection{return vc.Selection{id:id,start:vc.DisplayPoint{row:start_row,column:start_column},end:vc.DisplayPoint{row:end_row,column:end_column}}}
fn range(row u32,start u32,end u32) vc.PointRange{return vc.PointRange{start:vc.Point{row:row,column:start},end:vc.Point{row:row,column:end}}}

fn test_linewise_motion_copies_original_range_and_deletes_following_newline() {
	state := counters()
	scenario := Scenario{text: 'abcd\nzzzz', selections: [selection(1, 0, 2, 0, 2)], after_edit: [selection(1, 0, 0, 0, 0)],
		motion_start: vc.DisplayPoint{}, motion_end: vc.DisplayPoint{column: 4}, motion_kind: .linewise, copy_kind: .linewise,
		expected_ranges: [range(0, 0, 4)], expected_changes: [[selection(1, 0, 0, 1, 0)], [selection(1, 0, 2, 0, 2)]]}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{}
	delete_motion(mut vim, vc.Motion{}, none, false, mut cx)
	assert state.get().copies.load() == 1 && state.get().refreshes.load() == 1
	assert state.get().clip.load() == 1 && state.get().stops.load() == 1
	assert state.get().releases.load() == 1
}

fn test_linewise_final_line_includes_previous_newline_and_restores_column() {
	state := counters()
	scenario := Scenario{text: 'abcd\nzzzz', selections: [selection(1, 1, 2, 1, 2)], after_edit: [selection(1, 0, 0, 0, 0)],
		motion_start: vc.DisplayPoint{row: 1}, motion_end: vc.DisplayPoint{row: 1, column: 4}, motion_kind: .linewise, copy_kind: .linewise,
		expected_ranges: [range(1, 0, 4)], expected_changes: [[selection(1, 0, 4, 1, 4)], [selection(1, 0, 2, 0, 2)]]}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{}
	delete_motion(mut vim, vc.Motion{}, none, false, mut cx)
	assert state.get().deletes.load() == 1
}

fn test_failed_motion_leaves_source_clipping_and_skips_copy_delete_refresh() {
	state := counters()
	scenario := Scenario{text: 'abc', selections: [selection(1, 0, 1, 0, 1)], expected_changes: [[selection(1, 0, 1, 0, 1)]]}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{}
	delete_motion(mut vim, vc.Motion{}, none, false, mut cx)
	assert state.get().clip.load() == 0 && state.get().copies.load() == 0
	assert state.get().deletes.load() == 0 && state.get().refreshes.load() == 0
	assert state.get().transactions.load() == 0 && state.get().switches.load() == 0
}

fn test_around_newline_sentence_and_paragraph_eof_move_back_then_reset_column() {
	for paragraph in [false, true] {
		state := counters()
		scenario := Scenario{text: if paragraph { 'a\nbbb' } else { 'a\n\n' }, selections: [selection(1, 1, 0, 1, 0)], after_edit: [selection(1, 0, 1, 0, 1)],
			motion_start: vc.DisplayPoint{row: 1}, motion_end: if paragraph { vc.DisplayPoint{row: 1, column: 3} } else { vc.DisplayPoint{row: 2} },
			expected_changes: [[if paragraph { selection(1, 0, 1, 1, 3) } else { selection(1, 0, 1, 2, 0) }], [selection(1, 0, 0, 0, 0)]]}
		mut cx := context(&state, &scenario)
		mut vim := vc.Vim{}
		delete_object(mut vim, vc.Object{kind: if paragraph { .paragraph } else { .sentence }}, true, none, mut cx)
		assert state.get().copies.load() == 1 && state.get().deletes.load() == 1 && state.get().refreshes.load() == 1
	}
}

fn test_paragraph_trailing_newline_and_cancelled_empty_around_object() {
	for cancelled in [false, true] {
		state := counters()
		scenario := Scenario{text: 'a\nbbb\ncc', selections: [selection(1, 1, 0, 1, 0)], after_edit: [selection(1, 0, 0, 0, 0)],
			motion_start: vc.DisplayPoint{row: 1}, motion_end: vc.DisplayPoint{row: 1, column: if cancelled { u32(0) } else { u32(3) }},
			expected_changes: [[if cancelled { selection(1, 1, 0, 1, 0) } else { selection(1, 1, 0, 2, 0) }], [selection(1, 0, 0, 0, 0)]]}
		mut cx := context(&state, &scenario)
		mut vim := vc.Vim{}
		delete_object(mut vim, vc.Object{kind: .paragraph}, true, none, mut cx)
		assert state.get().deletes.load() == 1
	}
}

fn test_visual_line_object_restores_column_and_selection_goal() {
	state := counters()
	goal := vc.SelectionGoal{kind: .horizontal, horizontal: 3.125, native_payload: [u8(9)]}
	initial := vc.Selection{id: 1, start: vc.DisplayPoint{column: 3}, end: vc.DisplayPoint{column: 3}, goal: goal.clone()}
	expanded := vc.Selection{id: 1, start: vc.DisplayPoint{column: 1}, end: vc.DisplayPoint{column: 2}, goal: goal.clone()}
	post := vc.Selection{id: 1, goal: goal.clone()}
	scenario := Scenario{text: 'abcde', selections: [initial.clone()], after_edit: [post], object_mode: .visual_line,
		motion_start: vc.DisplayPoint{column: 1}, motion_end: vc.DisplayPoint{column: 2}, expected_changes: [[expanded], [initial]]}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{}
	delete_object(mut vim, vc.Object{}, false, none, mut cx)
	assert state.get().changes.load() == 2 && state.get().switches.load() == 0
}

fn test_newline_helpers_and_absent_editor() {
	snapshot := vc.Snapshot(TextSnapshot{text: 'a\nb'})
	mut selected := selection(1, 0, 0, 0, 1)
	move_selection_end_to_next_line(&snapshot, mut selected)
	assert selected.end == vc.DisplayPoint{row: 1}
	assert !ends_at_eof(&snapshot, &selected)
	selected.end.column = 1
	assert ends_at_eof(&snapshot, &selected)
	state := counters()
	scenario := Scenario{absent_editor: true}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{}
	delete_motion(mut vim, vc.Motion{}, none, false, mut cx)
	delete_object(mut vim, vc.Object{}, false, none, mut cx)
	assert state.get().stops.load() == 2 && state.get().deletes.load() == 0
}
