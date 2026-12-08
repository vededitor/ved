module gitblameui

import sync.arc

struct OpenedCommit {
	sha    string
	reveal ?string
}

struct TestHost {
mut:
	config        Settings
	active        ?BlameEntry
	notifications int
	markers       []arc.Weak[Identity]
	dispatches    []u64
	opened        []OpenedCommit
	clipboard     []string
	urls          []string
	stopped       int
	highlighted   ?string
	mouse_menu    bool
	notice        bool
	revision      ?RevisionTarget
	previous      ?RevisionTarget
	menus         []Node
	hidden        []u64
	requests      []OpenRequest
	all_editors   []EditorSnapshot
	activated     []u64
	worktree      ?u64 = u64(6)
	fetches       int
	built         int
	race          bool
	created       int
	readonly      bool
	serializes    bool = true
	added         []arc.Arc[Identity]
	blobs         []arc.Arc[GitBlob]
}

fn (h &TestHost) settings() Settings { return h.config }

fn (h &TestHost) blame_entry_timestamp(_ &BlameEntry, style DateStyle) string {
	return if style == .absolute { '2026-12-08' } else { '2 hours ago' }
}

fn (h &TestHost) longest_git_dates() []string { return ['short', '漢漢漢'] }

fn (h &TestHost) unicode_width(text &string) int {
	return if *text == '漢漢漢' { 6 } else { text.len }
}

fn (h &TestHost) max_relative_timestamp() string { return '12 months ago' }

fn (h &TestHost) avatar_rendered_size(rems f32) f32 { return rems * 16 + 2 }

fn (h &TestHost) truncate_and_trailoff(text &string, max_chars int) string {
	assert max_chars == 20
	return if text.len > max_chars { text[..max_chars] + '…' } else { text.clone() }
}

fn (h &TestHost) short_oid(sha &string) string {
	return if sha.len > 7 { sha[..7] } else { sha.clone() }
}

fn (h &TestHost) short_sha_length() int { return 7 }

fn (h &TestHost) highlighted_sha(_ u64) ?string {
	if value := h.highlighted { return value.clone() }
	return none
}

fn (h &TestHost) has_mouse_context_menu(_ u64) bool { return h.mouse_menu }

fn (h &TestHost) avatar(sha &string, email ?string, remote ?string, size ?f32) Node {
	return Node{ kind: 'Avatar', text: email or { '' }, tooltip: remote or { '' }, max_height: size or { 0 }, id: sha.clone() }
}

fn (h &TestHost) valid_unix_timestamp(timestamp i64) ?i64 {
	return if timestamp == i64(9223372036854775807) { ?i64(none) } else { ?i64(timestamp) }
}

fn (h &TestHost) now_utc() i64 { return 123 }

fn (h &TestHost) medium_absolute_timestamp(timestamp i64) string { return 'absolute:${timestamp}' }

fn (h &TestHost) shallow_boundary_notice(_ &arc.Arc[Identity], _ &arc.Weak[Identity]) ?Node {
	if h.notice { return Node{ kind: 'BoundaryNotice' } }
	return none
}

fn (h &TestHost) commit_tag_chips(tags &[]string) []Node {
	mut chips := []Node{}
	for tag in tags { chips << Node{ kind: 'Chip', text: tag.clone() } }
	return chips
}

fn (h &TestHost) validate_repo_path(path &string) ?string {
	if path.starts_with('/') { return none }
	return path.clone()
}

fn (h &TestHost) revision_target(_ &BlameEntry, _ ?string) ?RevisionTarget {
	return clone_target(h.revision)
}

fn (h &TestHost) previous_revision_target(_ &BlameEntry) ?RevisionTarget {
	return clone_target(h.previous)
}

fn clone_target(value ?RevisionTarget) ?RevisionTarget {
	if target := value {
		return RevisionTarget{ revision: target.revision.clone(), path: target.path.clone() }
	}
	return none
}

fn (h &TestHost) editors(_ u64) []EditorSnapshot {
	mut out := []EditorSnapshot{}
	for editor in h.all_editors { out << clone_editor(&editor) }
	return out
}

fn clone_editor(value &EditorSnapshot) EditorSnapshot {
	return EditorSnapshot{ editor: value.editor.clone(), highlighted_sha: value.highlighted_sha, singleton: value.singleton, repository_id: value.repository_id, git_blob: value.git_blob, blob_path: value.blob_path.clone() }
}

fn (h &TestHost) language_registry(_ u64) arc.Arc[Identity] { return arc.new(Identity{ id: 4 }) }

fn (h &TestHost) worktree_id_for_repo_path(_ u64, _ u64, _ &string) ?u64 { return h.worktree }

fn (h &TestHost) repo_path_file_name(path &string) ?string { return path.all_after_last('/') }

fn (h &TestHost) display_repo_path(path &string) string { return path.clone() }

fn (h &TestHost) workspace_project(_ u64) arc.Arc[Identity] { return arc.new(Identity{ id: 5 }) }

fn (mut h TestHost) active_blame_entry(_ u64) ?BlameEntry { return active_snapshot(&h) }

fn active_snapshot(h &TestHost) ?BlameEntry {
	if value := h.active { return value.clone() }
	return none
}

fn (mut h TestHost) act_as_editor(item u64) ?arc.Arc[Identity] {
	if item == 0 { return none }
	return arc.new(Identity{ id: item })
}

fn (mut h TestHost) observe_editor(editor &arc.Arc[Identity]) Subscription {
	marker := arc.new(Identity{ id: editor.get().id })
	h.markers << marker.downgrade()
	return Subscription{ id: editor.get().id, marker: marker }
}

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) dispatch_open_git_blame_commit(editor u64) { h.dispatches << editor }

fn (mut h TestHost) open_commit(sha string, _ arc.Weak[Identity], _ arc.Weak[Identity], reveal ?string) {
	h.opened << OpenedCommit{ sha: sha, reveal: reveal }
}

fn (mut h TestHost) write_clipboard(text string) { h.clipboard << text }

fn (mut h TestHost) open_url(url string) { h.urls << url }

fn (mut h TestHost) stop_propagation() { h.stopped++ }

fn (mut h TestHost) hide_blame_popover(editor u64, reset bool) {
	assert !reset
	h.hidden << editor
}

fn (mut h TestHost) deploy_mouse_context_menu(editor u64, position Point, menu Node) {
	assert editor == 8 && position.x == 3
	h.menus << menu
}

fn (mut h TestHost) schedule_blame_open(request OpenRequest) { h.requests << request }

fn (mut h TestHost) activate_item(_ u64, editor &arc.Arc[Identity], focus bool, history bool) {
	assert focus && history
	h.activated << editor.get().id
}

fn (mut h TestHost) blame_buffer_at_revision(_ u64, path string, revision string) !RevisionData {
	assert path == 'src/a.rs' && revision == 'abcdef0123'
	h.fetches++
	return RevisionData{ content: 'historical'.clone(), blame: 'blame-data'.clone() }
}

fn (mut h TestHost) build_buffer(content string, file arc.Arc[GitBlob], _ arc.Arc[Identity]) !arc.Arc[Identity] {
	assert content == 'historical'
	h.built++
	h.blobs << file
	if h.race { h.all_editors << matching_editor(99) }
	return arc.new(Identity{ id: 11 })
}

fn (mut h TestHost) singleton_multibuffer(buffer arc.Arc[Identity]) arc.Arc[Identity] {
	assert buffer.get().id == 11
	return arc.new(Identity{ id: 12 })
}

fn (mut h TestHost) editor_for_multibuffer(_ arc.Arc[Identity], _ arc.Arc[Identity]) arc.Arc[Identity] {
	h.created++
	return arc.new(Identity{ id: 13 })
}

fn (mut h TestHost) set_read_only(editor u64, value bool) {
	assert editor == 13
	h.readonly = value
}

fn (mut h TestHost) set_should_serialize(editor u64, value bool) {
	assert editor == 13
	h.serializes = value
}

fn (mut h TestHost) new_static_blame(_ arc.Arc[Identity], _ arc.Arc[Identity], repository arc.Arc[Identity], buffer arc.Arc[Identity], blame string, revision string) arc.Arc[Identity] {
	assert repository.get().id == 7 && buffer.get().id == 11
	assert blame == 'blame-data' && revision == 'abcdef0123'
	return arc.new(Identity{ id: 14 })
}

fn (mut h TestHost) set_blame(editor u64, blame arc.Arc[Identity]) {
	assert editor == 13 && blame.get().id == 14
}

fn (mut h TestHost) add_item_to_active_pane(workspace u64, editor arc.Arc[Identity], activate bool) {
	assert workspace == 9 && activate
	h.added << editor
}

fn sample_entry() BlameEntry {
	return BlameEntry{ sha: 'abcdef0123'.clone(), author: 'Author', author_mail: '<<a@example.test>>', summary: 'Subject', filename: 'src/a.rs'.clone(), committer_time: i64(456), boundary: true }
}

fn sample_details() Details {
	return Details{ message: 'Subject\u2003\nBody'.clone(), remote: 'github', permalink: 'https://example.test/commit', pull_request: PullRequest{ number: 42, url: 'https://example.test/pr' } }
}

fn request(workspace &arc.Arc[Identity], repository &arc.Arc[Identity]) OpenRequest {
	return OpenRequest{ repository: repository.clone(), workspace: workspace.downgrade(), path: 'src/a.rs'.clone(), revision: 'abcdef0123'.clone() }
}

fn matching_editor(id u64) EditorSnapshot {
	return EditorSnapshot{ editor: arc.new(Identity{ id: id }), highlighted_sha: 'abcdef0123', singleton: true, repository_id: u64(7), git_blob: true, blob_path: 'src/a.rs' }
}

fn status_text_snapshot(status &GitBlameStatus) StatusText {
	value := status.text or { panic('missing status') }
	return value.clone()
}

fn test_status_updates_only_on_text_change_and_releases_observation() {
	mut host := TestHost{ config: Settings{ inline_enabled: true, inline_location: .status_bar, show_commit_summary: true }, active: sample_entry() }
	mut status := GitBlameStatus{}
	set_active_pane_item(mut status, u64(8), mut host)
	assert host.notifications == 1
	text := status_text_snapshot(&status)
	assert text.text == 'Author, 2 hours ago - Subject' && text.tooltip == 'Author, 2026-12-08 - Subject'
	editor := status.active_editor[0].clone()
	update(mut status, &editor, mut host)
	assert host.notifications == 1
	activate_status(&status, mut host)
	assert host.dispatches == [u64(8)]
	assert render_status(&status, &host).children[0].tooltip == text.tooltip
	set_active_pane_item(mut status, none, mut host)
	assert status.text == none && host.markers[0].upgrade() == none
	assert host.notifications == 2
}

fn test_status_settings_and_width_calculations() {
	mut host := TestHost{ config: Settings{ inline_enabled: false, blame_date_style: .absolute } }
	assert format_blame_text(&BlameEntry{}, .relative, &host) == ', 2 hours ago'
	assert render_status(&GitBlameStatus{}, &host).children.len == 0
	assert max_timestamp_width(&host) == 6 && max_author_length() == 20
	assert blame_entry_non_text_width(&Theme{ rem_size: 16 }, &host) == 24
	host.config = Settings{ blame_date_style: .relative, show_avatar: true }
	assert max_timestamp_width(&host) == 13
	assert blame_entry_non_text_width(&Theme{ rem_size: 16 }, &host) == 50
	assert hide_setting() == none
}

fn test_blame_row_uses_avatar_email_highlight_and_context_targets() {
	mut host := TestHost{ config: Settings{ show_avatar: true }, highlighted: 'abcdef0123', revision: RevisionTarget{ revision: 'abcdef0123', path: 'src/a.rs' }, previous: RevisionTarget{ revision: 'before', path: 'src/old.rs' } }
	repository := arc.new(Identity{ id: 7 })
	workspace := arc.new(Identity{ id: 9 })
	tree := render_blame_entry(&TextStyle{ font: 'Mono', line_height: 20 }, sample_entry(), sample_details(), ['v1'], repository.clone(), workspace.downgrade(), arc.new(Identity{ id: 8 }), 2, 33, &host)
	row := &tree.children[0]
	assert row.selected && row.id == 'blame:2' && row.hover.len == 1
	assert row.children[0].children[1].text == 'a@example.test'
	assert row.children[0].children[1].max_height == 1
	activate_command(&row.command[0], Point{}, mut host)
	assert host.opened[0].sha == 'abcdef0123' && (host.opened[0].reveal or { '' }) == 'src/a.rs'
	activate_command(&row.right_mouse[0], Point{ x: 3 }, mut host)
	assert host.stopped == 1 && host.hidden == [u64(8)]
	menu := &host.menus[0]
	assert menu.children.len == 5 && menu.children[2].kind == 'Separator'
	assert menu.children[3].text == 'Blame Revision' && menu.children[4].text == 'Blame Previous Revision'
}

fn test_popover_message_timestamp_summary_and_callbacks() {
	mut host := TestHost{ notice: true }
	repository := arc.new(Identity{ id: 7 })
	workspace := arc.new(Identity{ id: 9 })
	tree := render_blame_entry_popover(sample_entry(), arc.new(Identity{ id: 21 }), sample_details(), ['v1'], arc.new(Identity{ id: 22 }), repository, workspace.downgrade(), &Theme{ line_height: 20, ui_font_size: 12, text_accent: 33 }, &host)
	assert tree.summary[0].subject == 'Subject' && tree.summary[0].commit_timestamp == 456 && !tree.summary[0].has_parent
	body := &tree.children[0]
	assert body.children[1].kind == 'BoundaryNotice'
	assert body.children[2].max_height == 270 && body.children[2].children[0].link_underline_opacity == 0.4
	actions := &body.children[3].children[1]
	assert actions.children[0].kind == 'Chip' && actions.children[1].text == '#42' && actions.children[3].text == 'abcdef0'
	activate_command(&actions.children[1].command[0], Point{}, mut host)
	activate_command(&actions.children[3].command[0], Point{}, mut host)
	activate_command(&actions.children[5].command[0], Point{}, mut host)
	assert host.urls == ['https://example.test/pr'] && host.stopped == 2
	assert host.clipboard == ['abcdef0123']
	assert host.opened.len == 1
}

fn test_missing_message_and_invalid_timestamp_fallback() {
	host := TestHost{}
	workspace := arc.new(Identity{ id: 9 })
	tree := render_blame_entry_popover(BlameEntry{ sha: 'tiny', committer_time: i64(9223372036854775807) }, arc.new(Identity{ id: 1 }), none, []string{}, arc.new(Identity{ id: 2 }), arc.new(Identity{ id: 7 }), workspace.downgrade(), &Theme{}, &host)
	assert tree.summary[0].author_name == '<no name>' && tree.summary[0].commit_timestamp == 123
	body := &tree.children[0]
	assert body.children[1].children[0].text == '<no commit message>'
	assert body.children[2].children[0].text == 'absolute:123'
	assert body.children[2].children[1].children.len == 3
	assert body.children[2].children[1].children[0].text == 'tiny'
}

fn test_historical_open_deduplicates_before_io_and_during_build() {
	workspace := arc.new(Identity{ id: 9 })
	repository := arc.new(Identity{ id: 7 })
	mut existing := TestHost{}
	existing.all_editors << matching_editor(98)
	run_open(request(&workspace, &repository), mut existing) or { panic(err) }
	assert existing.activated == [u64(98)] && existing.fetches == 0 && existing.created == 0
	mut race := TestHost{ race: true }
	run_open(request(&workspace, &repository), mut race) or { panic(err) }
	assert race.fetches == 1 && race.built == 1 && race.created == 0 && race.activated == [u64(99)]
}

fn test_historical_editor_creation_and_no_worktree_error() {
	workspace := arc.new(Identity{ id: 9 })
	repository := arc.new(Identity{ id: 7 })
	mut host := TestHost{}
	run_open(request(&workspace, &repository), mut host) or { panic(err) }
	assert host.created == 1 && host.readonly && !host.serializes && host.added.len == 1
	assert host.blobs[0].get().display_name == 'a.rs @ abcdef0'
	assert host.blobs[0].get().worktree_id == 6 && !host.blobs[0].get().is_binary && !host.blobs[0].get().is_deleted
	mut absent := TestHost{ worktree: none }
	run_open(request(&workspace, &repository), mut absent) or {
		assert err.msg() == 'project has no worktrees'
		assert absent.fetches == 0
		return
	}
	assert false
}

fn retained_repository() arc.Weak[Identity] {
	repository := arc.new(Identity{ id: 7 })
	workspace := arc.new(Identity{ id: 9 })
	weak := repository.downgrade()
	host := TestHost{}
	node := render_blame_entry(&TextStyle{}, sample_entry(), none, []string{}, repository.clone(), workspace.downgrade(), arc.new(Identity{ id: 8 }), 0, 0, &host)
	assert repository.strong_count() == 2 && node.children[0].command.len == 1
	return weak
}

fn test_rendered_callbacks_release_shared_repository() {
	weak := retained_repository()
	assert weak.upgrade() == none
}
