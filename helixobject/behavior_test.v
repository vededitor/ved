module helixobject

struct Call implements Copy {
	object HelixObject
	range Range
	around bool
	direction Direction
}
struct Host {
mut:
	calls []Call
	lefts int
	rights int
	missing bool
}
fn (mut host Host) right(snapshot &DisplaySnapshot, point Point) Point {
	assert snapshot.native_id == 7
	host.rights++
	return Point{row: point.row, column: point.column + 1}
}
fn (mut host Host) left(snapshot &DisplaySnapshot, point Point) Point {
	assert snapshot.native_id == 7
	host.lefts++
	return Point{row: point.row, column: point.column - 1}
}
fn (mut host Host) resolve(object HelixObject, snapshot &DisplaySnapshot, relative_to Range, around bool, direction Direction) RangeResult {
	assert *snapshot.text() == 'display'
	host.calls << Call{object: object, range: relative_to, around: around, direction: direction}
	return RangeResult{found: !host.missing, value: relative_to}
}

fn test_all_mappings_and_unsupported_objects() {
	for index in 0 .. 13 {
		object := VimObject{kind: unsafe { ObjectKind(index) }, ignore_punctuation: true}
		converted := object.to_helix_object() or { panic('missing supported object') }
		assert int(converted.kind) == index
		assert converted.ignore_punctuation == (object.kind in [.word, .subword])
	}
	assert VimObject{kind: .unimplemented}.to_helix_object() == none
	assert VimToHelixError{}.msg() == 'Not all vim text objects have an implemented helix equivalent'
}
fn test_cursor_and_any_pair_selection_rules() {
	display := snapshot('display'.to_owned(), 7)
	mut host := Host{}
	selection := Selection{start: Point{column: 2}, end: Point{column: 8}}
	pair := VimObject{kind: .any_pair}
	current := pair.helix_range(&display, selection, true, mut host) or { panic(err) }
	assert current.value == selection.range()
	assert host.lefts == 0 && host.rights == 0
	next := pair.helix_next_range(&display, selection, false, mut host) or { panic(err) }
	assert next.value == Range{start: Point{column: 7}, end: Point{column: 8}}
	assert host.calls[1].direction == .next && !host.calls[1].around
	reversed := Selection{start: Point{column: 2}, end: Point{column: 8}, reversed: true}
	previous := pair.helix_previous_range(&display, reversed, true, mut host) or { panic(err) }
	assert previous.value == Range{start: Point{column: 2}, end: Point{column: 3}}
	assert host.calls[2].direction == .previous
	collapsed := Selection{start: Point{column: 4}, end: Point{column: 4}}
	assert cursor_range(&collapsed, &display, mut host) == Range{start: Point{column: 4}, end: Point{column: 5}}
	assert host.lefts == 1 && host.rights == 2
}
fn test_missing_range_and_error_still_follow_cursor_order() {
	display := snapshot('display'.to_owned(), 7)
	mut host := Host{missing: true}
	selection := Selection{start: Point{column: 1}, end: Point{column: 3}}
	value := VimObject{kind: .word, ignore_punctuation: true}.helix_range(&display, selection, true, mut host) or { panic(err) }
	assert !value.found && host.calls[0].object.ignore_punctuation
	VimObject{kind: .unimplemented}.helix_range(&display, selection, false, mut host) or {
		assert err.msg() == VimToHelixError{}.msg()
		assert host.lefts == 2 && host.calls.len == 1
		return
	}
	assert false
}
