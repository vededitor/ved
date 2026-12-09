// vtest vflags: -ownership
module vimsubstitute

import sync.arc

struct Linked { count arc.Atomic[int] }
fn (mut linked Linked) apply() { linked.count.add(1) }
struct Host {
	linked_count arc.Atomic[int]
mut:
	current_mode Mode
	items []Selection
	count ?int
	calls []string
	deletions []Edit
	copied_kind MotionKind
}
fn (host &Host) mode() Mode { return host.current_mode }
fn (host &Host) selections() []Selection { return host.items.clone() }
fn (host &Host) buffer_selections() []Selection { return host.items.clone() }
fn (_ &Host) expand_right(s Selection, count ?int) Selection {
	return Selection{...s, end: Point{s.end.row, s.end.column + (count or { 1 })}}
}
fn (_ &Host) move_left(p Point) Point { return Point{p.row - 1, 8} }
fn (_ &Host) expand_current_line(s Selection) Selection {
	return Selection{...s, start: Point{s.start.row, 0}, end: Point{s.end.row, 8}}
}
fn (_ &Host) first_non_whitespace(s Selection) ?Point { return Point{s.start.row, 2} }
fn (host &Host) linked_edits(replacement &string) LinkedEdits {
	assert replacement.len == 0
	return Linked{count: host.linked_count.clone()}
}
fn (mut host Host) start_recording() { host.calls << 'record' }
fn (mut host Host) take_count() ?int { result := host.count; host.count = none; return result }
fn (mut host Host) take_forced_motion() { host.calls << 'forced' }
fn (mut host Host) store_visual_marks() { host.calls << 'marks' }
fn (mut host Host) set_clip_at_line_ends(value bool) { assert !value; host.calls << 'clip' }
fn (mut host Host) begin_transaction() { host.calls << 'begin' }
fn (mut host Host) set_selections(values []Selection) { host.items = values; host.calls << 'select' }
fn (mut host Host) copy_selections_content(kind MotionKind) { host.copied_kind = kind; host.calls << 'copy' }
fn (mut host Host) edit(edits []Edit, replacement &string) {
	assert replacement.len == 0
	host.deletions = edits
	host.calls << 'edit'
}
fn (mut host Host) end_transaction() { assert host.linked_count.load() == 1; host.calls << 'end' }
fn (mut host Host) switch_mode(mode Mode, preserve bool) {
	host.current_mode = mode
	host.calls << if preserve { 'insert-preserved' } else { 'visual-line' }
}

fn test_character_count_transaction_and_insert_mode() {
	mut host := Host{linked_count: arc.new_atomic(0), items: [Selection{start: Point{1, 1}, end: Point{1, 1}}], count: 3}
	on_substitute(mut host)
	assert host.deletions == [Edit{Point{1, 1}, Point{1, 4}}]
	assert host.current_mode == .insert
	assert host.copied_kind == .exclusive
	assert host.calls == ['record', 'forced', 'marks', 'clip', 'begin', 'select', 'copy', 'edit', 'end', 'insert-preserved']
}

fn test_visual_line_excludes_terminal_newline_and_preserves_indent() {
	mut host := Host{linked_count: arc.new_atomic(0), current_mode: .visual, items: [Selection{start: Point{1, 4}, end: Point{2, 0}}]}
	on_substitute_line(mut host)
	assert host.deletions == [Edit{Point{1, 2}, Point{1, 8}}]
	assert host.copied_kind == .linewise
	assert host.calls[1] == 'visual-line'
}
