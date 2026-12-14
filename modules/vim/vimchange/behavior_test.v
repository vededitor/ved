module vimchange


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
struct ExpectedEdit implements IClone { range PointRange text string }
struct Scenario implements IClone {
 text string
 selections []Selection
 adjusted []PointSelection
 after_edit []Selection
 expected_changes [][]Selection
 expected_edits []ExpectedEdit
 expected_ranges []PointRange
 expected_selected []PointRange
 effects SelectionEffects
 copy_kind MotionKind
 count ?u64
 motion_kind ?MotionKind
 motion_start ?DisplayPoint
 motion_end ?DisplayPoint
 object_found bool
 object_mode Mode
 absent_editor bool
 forced_motion bool
}
struct TextSnapshot { text string }
fn (snapshot &TextSnapshot) to_point(point DisplayPoint) Point { return Point{row:point.row,column:point.column} }
fn (snapshot &TextSnapshot) point_to_display(point Point) DisplayPoint { return DisplayPoint{row:point.row,column:point.column} }
fn (snapshot &TextSnapshot) to_offset(point DisplayPoint, _ Bias) u64 {
 lines:=snapshot.text.split('\n')
 mut offset:=u64(0)
 for row,line in lines { if u32(row)==point.row { return offset+point.column }; offset+=u64(line.len+1) }
 return u64(snapshot.text.len)
}
fn (snapshot &TextSnapshot) offset_to_display(offset u64) DisplayPoint {
 mut row:=u32(0); mut column:=u32(0)
 for index,ch in snapshot.text.bytes() { if u64(index)>=offset { break }; if ch==`\n` { row++;column=0 } else {column++} }
 return DisplayPoint{row:row,column:column}
}
fn (snapshot &TextSnapshot) clip_point(point Point,bias Bias) Point {
 lines:=snapshot.text.split('\n')
 row:=if point.row>=u32(lines.len){u32(lines.len-1)}else{point.row}
 line:=lines[row]
 mut column:=if point.column>u32(line.len){u32(line.len)}else{point.column}
 for column>0 && column<u32(line.len) && (line[column]&0xc0)==0x80 {
  if bias==.left {column--}else{column++}
 }
 return Point{row:row,column:column}
}
fn (snapshot &TextSnapshot) clip_display(point DisplayPoint,bias Bias) DisplayPoint { return snapshot.point_to_display(snapshot.clip_point(snapshot.to_point(point),bias)) }
fn (snapshot &TextSnapshot) max_point() Point { lines:=snapshot.text.split('\n');return Point{row:u32(lines.len-1),column:u32(lines.last().len)} }
fn (snapshot &TextSnapshot) line_len(row u32) u32 { lines:=snapshot.text.split('\n');return u32(lines[row].len) }
fn (snapshot &TextSnapshot) chars_at(offset u64) []CharAt {
 mut output:=[]CharAt{};mut at:=u64(0)
 for ch in snapshot.text.runes() { if at>=offset {output<<CharAt{ch:ch,offset:at}};at+=rune_byte_len(ch) }
 return output
}
struct Classifier {}
fn (_ &Classifier) is_whitespace(ch rune) bool { return ch in [` `,`\t`,`\n`,`\r`,rune(0x2003)] }
fn (_ &TextSnapshot) char_classifier_at(_ Point) CharacterClassifier { return Classifier{} }
fn (_ &TextSnapshot) anchor(point DisplayPoint,_ Bias) Anchor { return Anchor{native_payload:'${point.row}:${point.column}'.bytes()} }
fn (_ &TextSnapshot) anchor_to_display(anchor &Anchor) DisplayPoint { parts:=anchor.native_payload.bytestr().split(':');return DisplayPoint{row:parts[0].u32(),column:parts[1].u32()} }
fn (snapshot &TextSnapshot) text_for_range(range PointRange) string {
 a:=snapshot.to_offset(snapshot.point_to_display(range.start),.left)
 b:=snapshot.to_offset(snapshot.point_to_display(range.end),.right)
 return snapshot.text[int(a)..int(b)].clone()
}
struct TestMotion { state arc.Arc[Counters] @[required] scenario Scenario }
fn (motion &TestMotion) expand_selection(_ &Motion,_ &Snapshot,mut selection Selection,times ?u64,_ &TextLayoutDetails,forced bool) ?MotionKind {
 motion.state.get().motion_calls.add(1)
 assert forced==motion.scenario.forced_motion
 assert times==motion.scenario.count
 if point:=motion.scenario.motion_start {selection.start=point}
 if point:=motion.scenario.motion_end {selection.end=point}
 return motion.scenario.motion_kind
}
fn (_ &TestMotion) next_char(snapshot &Snapshot,point DisplayPoint,wrap bool) DisplayPoint {assert !wrap;return snapshot.point_to_display(snapshot.clip_point(Point{row:point.row,column:point.column+1},.right))}
fn (motion &TestMotion) next_word_end(_ &Snapshot,point DisplayPoint,_ bool,times u64,wrap bool,always_advance bool) DisplayPoint {
 assert !wrap
 motion.state.get().word_calls.add(if always_advance{10}else{1})
 return DisplayPoint{row:point.row,column:point.column+u32(times*2)}
}
fn (motion &TestMotion) next_subword_end(_ &Snapshot,point DisplayPoint,_ bool,times u64,wrap bool) DisplayPoint {
 assert !wrap;motion.state.get().subword_calls.add(1)
 return DisplayPoint{row:point.row,column:point.column+u32(times)}
}
struct TestObject {state arc.Arc[Counters] @[required] scenario Scenario}
fn (object &TestObject) expand_selection(_ &Object,_ &Snapshot,mut selection Selection,_ bool,times ?u64) bool {
 object.state.get().object_calls.add(1)
 assert times==object.scenario.count
 if point:=object.scenario.motion_start {selection.start=point}
 if point:=object.scenario.motion_end {selection.end=point}
 return object.scenario.object_found
}
fn (object &TestObject) target_visual_mode(_ &Object,_ Mode,_ bool) Mode {return object.scenario.object_mode}
struct TestEditor implements Drop {state arc.Arc[Counters] @[required] scenario Scenario}
fn (mut editor TestEditor) drop(){editor.state.get().releases.add(1)}
fn (_ &TestEditor) text_layout_details() TextLayoutDetails{return TextLayoutDetails{native_payload:[u8(7)]}}
fn (mut editor TestEditor) begin_transaction(){assert editor.state.get().transactions.add(1)==0}
fn (mut editor TestEditor) end_transaction(){assert editor.state.get().transactions.sub(1)==1}
fn (mut editor TestEditor) set_clip_at_line_ends(enabled bool){editor.state.get().clip.store(if enabled{1}else{0})}
fn (mut editor TestEditor) snapshot() Snapshot{return TextSnapshot{text:editor.scenario.text.clone()}}
fn (mut editor TestEditor) selections() []Selection {
 if editor.state.get().deletes.load()>0 || editor.state.get().conversions.load()>0 {return editor.scenario.after_edit.clone()}
 return editor.scenario.selections.clone()
}
fn (mut editor TestEditor) adjusted_selections() []PointSelection{return editor.scenario.adjusted.clone()}
fn (mut editor TestEditor) change_selections(selections []Selection,effects SelectionEffects){
 index:=editor.state.get().changes.add(1)
 assert effects==editor.scenario.effects
 assert index<editor.scenario.expected_changes.len
 assert selections==editor.scenario.expected_changes[index]
}
fn (mut editor TestEditor) select_ranges(ranges []PointRange,effects SelectionEffects){assert effects==.default_effects;assert ranges==editor.scenario.expected_selected;editor.state.get().selected.add(1)}
fn (mut editor TestEditor) copy_selections_content(kind MotionKind){assert kind==editor.scenario.copy_kind;editor.state.get().copies.add(1)}
fn (mut editor TestEditor) copy_ranges(kind MotionKind,linewise_register bool,ranges []PointRange){assert kind==editor.scenario.copy_kind && !linewise_register;assert ranges==editor.scenario.expected_ranges;editor.state.get().copies.add(1)}
fn (mut editor TestEditor) delete_selections_with_linked_edits(){editor.state.get().deletes.add(1)}
fn (mut editor TestEditor) refresh_edit_prediction(debounce bool,force bool,trigger EditPredictionRequestTrigger){assert debounce && !force && trigger==.buffer_edit;editor.state.get().refreshes.add(1)}
fn (mut editor TestEditor) convert(_ ConvertTarget){editor.state.get().conversions.add(1)}
fn (mut editor TestEditor) edit(range PointRange,text string){index:=editor.state.get().edits.add(1);assert index<editor.scenario.expected_edits.len;assert range==editor.scenario.expected_edits[index].range;assert text==editor.scenario.expected_edits[index].text}
struct TestApp {state arc.Arc[Counters] @[required] scenario Scenario}
fn (mut app TestApp) update_editor() ?Editor{if app.scenario.absent_editor{return none};return TestEditor{state:app.state.clone(),scenario:app.scenario.clone()}}
fn (mut app TestApp) stop_recording(){app.state.get().stops.add(1)}
fn (mut app TestApp) record_current_action(){app.state.get().records.add(1)}
fn (mut app TestApp) store_visual_marks(){app.state.get().marks.add(1)}
fn (mut app TestApp) take_count() ?u64{return app.scenario.count}
fn (mut app TestApp) take_forced_motion(){app.state.get().forced.add(1)}
fn (mut app TestApp) switch_mode(mode Mode,_ bool){app.state.get().switches.add(1);app.state.get().mode.store(int(mode))}
fn context(state &arc.Arc[Counters],scenario &Scenario) Context{return Context{app:TestApp{state:state.clone(),scenario:scenario.clone()},motions:TestMotion{state:state.clone(),scenario:scenario.clone()},objects:TestObject{state:state.clone(),scenario:scenario.clone()}}}
fn selection(id u64,start_row u32,start_column u32,end_row u32,end_column u32) Selection{return Selection{id:id,start:DisplayPoint{row:start_row,column:start_column},end:DisplayPoint{row:end_row,column:end_column}}}
fn range(row u32,start u32,end u32) PointRange{return PointRange{start:Point{row:row,column:start},end:Point{row:row,column:end}}}

fn test_failed_motion_mode_decision_and_ignored_failure_kinds() {
	for motion_type in [MotionType.left, .right, .end_of_line, .wrapping_left, .start_of_line, .other] {
		state := counters()
		scenario := Scenario{text: 'abc', selections: [selection(1, 0, 1, 0, 1)], expected_changes: [[selection(1, 0, 1, 0, 1)]]}
		mut cx := context(&state, &scenario)
		mut vim := Vim{}
		vim.change_motion(Motion{kind: motion_type}, none, false, mut cx)
		ignored := motion_type != .other
		assert vim.mode == if ignored { Mode.insert } else { Mode.normal }
		assert state.get().deletes.load() == if ignored { 1 } else { 0 }
		assert state.get().refreshes.load() == if ignored { 1 } else { 0 }
		assert state.get().clip.load() == 0 && state.get().transactions.load() == 0
		assert state.get().releases.load() == 1
	}
}

fn test_line_motion_trims_unicode_indentation_and_keeps_forced_motion() {
	state := counters()
	scenario := Scenario{text: '\t \u2003foo\n', selections: [selection(1, 0, 0, 0, 0)],
		expected_changes: [[selection(1, 0, 5, 0, 8)]], motion_start: DisplayPoint{},
		motion_end: DisplayPoint{column: 8}, motion_kind: .linewise, copy_kind: .linewise, forced_motion: true, count: 2}
	mut cx := context(&state, &scenario)
	mut vim := Vim{}
	vim.change_motion(Motion{kind: .current_line}, 2, true, mut cx)
	assert vim.mode == .insert && state.get().copies.load() == 1
	assert state.get().motion_calls.load() == 1
}

fn test_change_object_success_failure_and_visual_line_register() {
	for found in [true, false] {
		state := counters()
		scenario := Scenario{text: 'abc', selections: [selection(1, 0, 0, 0, 0), selection(2, 0, 2, 0, 2)],
			expected_changes: [[selection(1, 0, 0, 0, 1), selection(2, 0, 2, 0, 1)]], motion_end: DisplayPoint{column: 1},
			object_found: found, object_mode: .visual_line, copy_kind: .linewise}
		mut cx := context(&state, &scenario)
		mut vim := Vim{mode: .visual}
		vim.change_object(Object{}, true, none, mut cx)
		assert state.get().object_calls.load() == 2
		assert vim.mode == if found { Mode.insert } else { Mode.normal }
		assert state.get().copies.load() == if found { 1 } else { 0 }
	}
}

fn test_changed_word_and_subword_count_and_advance_flags() {
	state := counters()
	scenario := Scenario{}
	motions := MotionService(TestMotion{state: state.clone(), scenario: scenario})
	snapshot := Snapshot(TextSnapshot{text: 'abcdefghi'})
	details := TextLayoutDetails{}
	mut word := selection(1, 0, 0, 0, 0)
	assert expand_changed_word_selection(&snapshot, mut word, 3, false, &details, false, false, &motions) or { panic('word') } == .inclusive
	assert word.end.column == 7 && state.get().word_calls.load() == 11
	mut subword := selection(1, 0, 0, 0, 0)
	assert expand_changed_word_selection(&snapshot, mut subword, 2, true, &details, true, true, &motions) or { panic('subword') } == .inclusive
	assert subword.end.column == 3 && state.get().subword_calls.load() == 2
}

fn test_changed_word_skips_literal_space_and_falls_back_on_blank_or_eof() {
	state := counters()
	scenario := Scenario{motion_kind: .exclusive, motion_end: DisplayPoint{column: 2}}
	motions := MotionService(TestMotion{state: state.clone(), scenario: scenario})
	details := TextLayoutDetails{}
	snapshot := Snapshot(TextSnapshot{text: 'a b'})
	mut word := selection(1, 0, 0, 0, 0)
	assert expand_changed_word_selection(&snapshot, mut word, none, false, &details, false, false, &motions) or { panic('word') } == .inclusive
	assert word.end.column == 1 && state.get().word_calls.load() == 0
	mut blank := selection(2, 0, 1, 0, 1)
	assert expand_changed_word_selection(&snapshot, mut blank, none, false, &details, true, true, &motions) or { panic('blank') } == .exclusive
	mut eof := selection(3, 0, 3, 0, 3)
	assert expand_changed_word_selection(&snapshot, mut eof, none, false, &details, false, false, &motions) or { panic('eof') } == .exclusive
	assert state.get().motion_calls.load() == 2
}

fn test_absent_editor_still_selects_source_mode_without_side_effects() {
	state := counters()
	scenario := Scenario{absent_editor: true}
	mut cx := context(&state, &scenario)
	mut vim := Vim{}
	vim.change_motion(Motion{kind: .left}, none, false, mut cx)
	assert vim.mode == .insert
	vim.change_object(Object{}, false, none, mut cx)
	assert vim.mode == .normal && state.get().switches.load() == 2
	assert state.get().motion_calls.load() == 0 && state.get().copies.load() == 0
}
