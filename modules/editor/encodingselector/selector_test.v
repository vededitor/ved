// vtest vflags: -ownership
module encodingselector

import sync.arc

struct Host {
	buffer arc.Arc[BufferHandle]
mut:
	dirty bool
	shared bool
	remote bool
	toasts []string
	opened int
	reloaded string
	dismissals []u64
	notifications int
}
fn (host &Host) active_buffer() ?arc.Arc[BufferHandle] { return host.buffer.clone() }
fn (host &Host) buffer_is_dirty(_ &BufferHandle) bool { return host.dirty }
fn (host &Host) project_is_shared() bool { return host.shared }
fn (host &Host) project_is_via_remote_server() bool { return host.remote }
fn (mut host Host) show_toast(message string) { host.toasts << message }
fn (mut host Host) toggle_modal(_ arc.Arc[BufferHandle]) { host.opened++ }
fn (_ &Host) current_encoding(_ &BufferHandle) string { return 'UTF-8'.to_owned() }
fn (mut host Host) reload_with_encoding(_ &BufferHandle, encoding &string) { host.reloaded = encoding.clone() }
fn (mut host Host) emit_dismiss(id u64) { host.dismissals << id }
fn (mut host Host) notify() { host.notifications++ }
struct Fuzzy {}
fn (_ &Fuzzy) match_strings(candidates &[]Candidate, query &string, smart bool, penalize bool, limit int) []StringMatch {
	assert !smart && penalize && limit == 100
	mut matches := []StringMatch{}
	for candidate in *candidates {
		if candidate.text == *query { matches << StringMatch{candidate_id: candidate.id, text: candidate.text.clone(), positions: [0, 1, 2]} }
	}
	return matches
}

fn test_toggle_restriction_precedence() {
	mut host := Host{buffer: arc.new(BufferHandle{id: 1}), dirty: true, shared: true, remote: true}
	assert toggle(mut host)
	assert host.toasts[0] == 'Save file to change encoding'
	host.dirty = false; assert toggle(mut host)
	assert host.toasts[1] == 'Cannot change encoding during collaboration'
	host.shared = false; assert toggle(mut host)
	assert host.toasts[2] == 'Cannot change encoding of remote server file'
	host.remote = false; assert toggle(mut host)
	assert host.opened == 1
}

fn test_matches_sorted_encodings_current_label_and_confirmation() {
	mut host := Host{buffer: arc.new(BufferHandle{id: 1})}
	mut selector := new(host.buffer.clone(), 3, 4, 5)
	assert selector.focus_handle() == 5 && selector.render().key_context == 'EncodingSelector'
	fuzzy := FuzzyHost(Fuzzy{})
	task := selector.delegate.update_matches(''.to_owned())
	matches := task.run(&fuzzy)
	selector.delegate.set_selected_index(100)
	selector.delegate.apply_matches(matches, mut host)
	assert selector.delegate.match_count() == 38
	assert selector.delegate.selected_index() == 37
	query := selector.delegate.update_matches('UTF-8'.to_owned())
	selector.delegate.apply_matches(query.run(&fuzzy), mut host)
	assert selector.delegate.selected_index() == 0
	item := selector.delegate.render_match(0, true, &host)?
	assert item.label == 'UTF-8 (current)' && item.highlight_positions == [0, 1, 2]
	selector.delegate.confirm(mut host)
	assert host.reloaded == 'UTF-8' && host.dismissals == [u64(3)]
}

fn test_expired_selector_does_not_receive_dismissal() {
	mut host := Host{buffer: arc.new(BufferHandle{id: 1})}
	mut life := arc.new(SelectorLife{id: 9})
	delegate := new_delegate(life.downgrade(), host.buffer.clone())
	life.drop()
	delegate.dismissed(mut host)
	assert host.dismissals.len == 0
}
