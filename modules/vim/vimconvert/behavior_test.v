module vimconvert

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

struct Cases {}
fn (_ &Cases) is_lowercase(ch rune) bool { return (ch >= `a` && ch <= `z`) || ch == `ß` }
fn (_ &Cases) to_uppercase(ch rune) []rune {
	if ch == `ß` { return [`S`, `S`] }
	if ch >= `a` && ch <= `z` { return [ch - 32] }
	return [ch]
}
fn (_ &Cases) to_lowercase(ch rune) []rune {
	if ch == `İ` { return [`i`, rune(0x307)] }
	if ch >= `A` && ch <= `Z` { return [ch + 32] }
	return [ch]
}

fn test_transforms_unicode_expansion_and_rot_involutions() {
	unicode := case_mapper(Cases{})
	assert transform_character(`ß`, .upper_case, &unicode).string() == 'SS'
	assert transform_character(`İ`, .lower_case, &unicode).string() == 'i\u0307'
	assert transform_character(`ß`, .opposite_case, &unicode).string() == 'SS'
	assert transform_character(`A`, .opposite_case, &unicode) == [`a`]
	for number in 0 .. 128 {
		ch := rune(number)
		for target in [ConvertTarget.rot13, .rot47] {
			first := transform_character(ch, target, &unicode)
			assert first.len == 1
			assert transform_character(first[0], target, &unicode) == [ch]
		}
	}
	assert transform_character(`a`, .rot13, &unicode) == [`n`]
	assert transform_character(`!`, .rot47, &unicode) == [`P`]
	assert transform_character(`🙂`, .rot47, &unicode) == [`🙂`]
}

fn test_motion_conversion_restores_original_head_anchor_and_object_restores_expanded_start() {
	for object_conversion in [false, true] {
		state := counters()
		scenario := Scenario{text: 'abcdef', selections: [selection(1, 0, 3, 0, 5)], after_edit: [selection(1, 0, 0, 0, 0)],
			motion_start: vc.DisplayPoint{column: 1}, motion_end: vc.DisplayPoint{column: 4},
			expected_changes: [[selection(1, 0, 1, 0, 4)], [if object_conversion { selection(1, 0, 1, 0, 1) } else { selection(1, 0, 5, 0, 5) }]], effects: .no_scroll}
		mut cx := context(&state, &scenario)
		mut vim := vc.Vim{}
		if object_conversion { convert_object(mut vim, vc.Object{}, true, .rot47, none, mut cx) }
		else { convert_motion(mut vim, vc.Motion{}, none, false, .upper_case, mut cx) }
		assert state.get().stops.load() == 1 && state.get().conversions.load() == 1
		assert state.get().clip.load() == 1 && state.get().transactions.load() == 0 && state.get().releases.load() == 1
		assert state.get().switches.load() == 0
	}
}

fn test_normal_insert_replace_counts_utf8_clipping_and_eol_cursor() {
	unicode := case_mapper(Cases{})
	for mode in [vc.Mode.normal, .insert, .replace] {
		state := counters()
		scenario := Scenario{text: 'aßC', adjusted: [vc.PointSelection{start: vc.Point{}, end: vc.Point{}}], count: 4,
			expected_edits: [ExpectedEdit{range: range(0, 0, 4), text: 'ASSC'}], expected_selected: [range(0, 3, 3)]}
		mut cx := context(&state, &scenario)
		mut vim := vc.Vim{mode: mode}
		convert_to_upper_case(mut vim, &unicode, mut cx)
		assert vim.mode == .normal && state.get().switches.load() == 1
		assert state.get().records.load() == 1 && state.get().marks.load() == 1 && state.get().forced.load() == 1
		assert state.get().edits.load() == 1 && state.get().selected.load() == 1
	}
}

fn test_visual_and_visual_line_preserve_range_starts_and_lowercase_expands() {
	unicode := case_mapper(Cases{})
	for mode in [vc.Mode.visual, .visual_line] {
		state := counters()
		scenario := Scenario{text: 'İA', adjusted: [vc.PointSelection{start: vc.Point{}, end: vc.Point{column: 3}}],
			expected_edits: [ExpectedEdit{range: range(0, 0, 3), text: 'i\u0307a'}], expected_selected: [range(0, 0, 0)]}
		mut cx := context(&state, &scenario)
		mut vim := vc.Vim{mode: mode}
		convert_to_lower_case(mut vim, &unicode, mut cx)
		assert vim.mode == .normal && state.get().edits.load() == 1
	}
}

fn test_visual_block_edits_back_to_front_and_keeps_only_first_cursor() {
	unicode := case_mapper(Cases{})
	state := counters()
	scenario := Scenario{text: 'aßC', adjusted: [vc.PointSelection{start: vc.Point{}, end: vc.Point{column: 1}}, vc.PointSelection{start: vc.Point{column: 3}, end: vc.Point{column: 4}}],
		expected_edits: [ExpectedEdit{range: range(0, 3, 4), text: 'c'}, ExpectedEdit{range: range(0, 0, 1), text: 'A'}], expected_selected: [range(0, 0, 0)]}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{mode: .visual_block}
	change_case(mut vim, &unicode, mut cx)
	assert state.get().edits.load() == 2 && state.get().selected.load() == 1
}

fn test_helix_empty_selection_covers_one_scalar_and_normal_preserves_mode() {
	unicode := case_mapper(Cases{})
	state := counters()
	scenario := Scenario{text: 'aßC', adjusted: [vc.PointSelection{start: vc.Point{column: 1}, end: vc.Point{column: 1}}],
		expected_edits: [ExpectedEdit{range: range(0, 1, 3), text: 'SS'}], expected_selected: [range(0, 1, 1)]}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{mode: .helix_normal}
	convert_to_upper_case(mut vim, &unicode, mut cx)
	assert vim.mode == .helix_normal && state.get().switches.load() == 0
}

fn test_helix_nonempty_keeps_range_and_rot_wrappers_dispatch() {
	unicode := case_mapper(Cases{})
	for use_rot47 in [false, true] {
		state := counters()
		scenario := Scenario{text: 'a!', adjusted: [vc.PointSelection{start: vc.Point{}, end: vc.Point{column: 2}}],
			expected_edits: [ExpectedEdit{range: range(0, 0, 2), text: if use_rot47 { '2P' } else { 'n!' }}], expected_selected: [range(0, 0, 2)]}
		mut cx := context(&state, &scenario)
		mut vim := vc.Vim{mode: .helix_select}
		if use_rot47 { convert_to_rot47(mut vim, &unicode, mut cx) } else { convert_to_rot13(mut vim, &unicode, mut cx) }
		assert vim.mode == .normal && state.get().switches.load() == 1
	}
}

fn test_absent_editor_still_consumes_counts_marks_and_forced_motion() {
	unicode := case_mapper(Cases{})
	state := counters()
	scenario := Scenario{absent_editor: true}
	mut cx := context(&state, &scenario)
	mut vim := vc.Vim{mode: .visual}
	change_case(mut vim, &unicode, mut cx)
	assert vim.mode == .normal && state.get().records.load() == 1 && state.get().marks.load() == 1 && state.get().forced.load() == 1
	convert_motion(mut vim, vc.Motion{}, none, false, .lower_case, mut cx)
	convert_object(mut vim, vc.Object{}, false, .opposite_case, none, mut cx)
	assert state.get().stops.load() == 2 && state.get().edits.load() == 0
}
