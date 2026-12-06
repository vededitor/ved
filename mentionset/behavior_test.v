module mentionset

import acpmention
import sync.arc

struct MentionTestStep implements IClone {
	kind          RequestKind
	pending_count int
	start_error   string
	poll_error    string
	reply         NativePoll
}

struct MentionTestOperation {
	step MentionTestStep
mut:
	polls int
}

struct MentionTestRelease {
	kind EntityKind
	id   u64
}

struct MentionTestChildren implements IClone {
	parent  string
	entries []Entry
}

struct MentionTestFixture {
mut:
	steps             []MentionTestStep
	requests          []Request
	operations        []MentionTestOperation
	completed         []u64
	canceled          []u64
	wakes             []u64
	released          []MentionTestRelease
	buffer_text       string = 'first\nsecond\nthird\n'
	roots             []Worktree
	children          []MentionTestChildren
	builtin_text      string = 'built-in skill'
	remote_skills     bool   = true
	repository        bool   = true
	missing_path      bool
	json_calls        int
	clipboards        []Clipboard
	selected          bool
	anchor_available  bool = true
	loading_ids       u64
	loading_notifies  []u64
	crease_count      u64
	folds             int
	autoscroll_frames []int
	errors            []string
	inserted          []string
	edited            []string
	edited_ranges     []AnchorRange
	read_file_calls   int
}

__global mention_test_fixture MentionTestFixture

struct MentionTestHost {}

fn reset_mention_fixture(steps []MentionTestStep) {
	mention_test_fixture.steps = steps.clone()
	mention_test_fixture.requests = []Request{}
	mention_test_fixture.operations = []MentionTestOperation{}
	mention_test_fixture.completed = []u64{}
	mention_test_fixture.canceled = []u64{}
	mention_test_fixture.wakes = []u64{}
	mention_test_fixture.released = []MentionTestRelease{}
	mention_test_fixture.buffer_text = 'first\nsecond\nthird\n'
	mention_test_fixture.roots = [Worktree{ id: 1, root_name: 'project', abs_path: '/root', path_style: .posix }]
	mention_test_fixture.children = []MentionTestChildren{}
	mention_test_fixture.builtin_text = 'built-in skill'
	mention_test_fixture.remote_skills = true
	mention_test_fixture.repository = true
	mention_test_fixture.missing_path = false
	mention_test_fixture.json_calls = 0
	mention_test_fixture.clipboards = []Clipboard{}
	mention_test_fixture.selected = false
	mention_test_fixture.anchor_available = true
	mention_test_fixture.loading_ids = 0
	mention_test_fixture.loading_notifies = []u64{}
	mention_test_fixture.crease_count = 0
	mention_test_fixture.folds = 0
	mention_test_fixture.autoscroll_frames = []int{}
	mention_test_fixture.errors = []string{}
	mention_test_fixture.inserted = []string{}
	mention_test_fixture.edited = []string{}
	mention_test_fixture.edited_ranges = []AnchorRange{}
	mention_test_fixture.read_file_calls = 0
}

fn (_ MentionTestHost) start(request Request) !u64 {
	index := mention_test_fixture.requests.len
	assert index < mention_test_fixture.steps.len
	step := mention_test_fixture.steps[index].clone()
	assert request.kind == step.kind
	mention_test_fixture.requests << request
	if step.start_error.len > 0 { return error(step.start_error) }
	mention_test_fixture.operations << MentionTestOperation{ step: step }
	return u64(mention_test_fixture.operations.len)
}

fn (_ MentionTestHost) poll(operation u64) !NativePoll {
	index := int(operation) - 1
	assert index >= 0 && index < mention_test_fixture.operations.len
	mention_test_fixture.operations[index].polls++
	record := &mention_test_fixture.operations[index]
	if record.polls <= record.step.pending_count { return NativePoll{ pending: true } }
	if record.step.poll_error.len > 0 { return error(record.step.poll_error) }
	return record.step.reply.clone()
}

fn (_ MentionTestHost) release_operation(operation u64, cancel bool) {
	assert operation !in mention_test_fixture.completed
	assert operation !in mention_test_fixture.canceled
	if cancel {
		mention_test_fixture.canceled << operation
	} else {
		mention_test_fixture.completed << operation
	}
}

fn (_ MentionTestHost) register_wake(operation u64) { mention_test_fixture.wakes << operation }

fn (_ MentionTestHost) release_entity(kind EntityKind, entity u64) {
	mention_test_fixture.released << MentionTestRelease{ kind: kind, id: entity }
}

fn (_ MentionTestHost) project_path(_ u64, path &string) ?ProjectPath {
	if mention_test_fixture.missing_path { return none }
	return ProjectPath{ worktree_id: 1, path: path.clone() }
}

fn (_ MentionTestHost) worktrees(_ u64) []Worktree { return mention_test_fixture.roots.clone() }

fn (_ MentionTestHost) entry_for_path(_ u64, path &ProjectPath) ?Entry {
	return Entry{ kind: .directory, path: path.path.clone(), full_path: '/root/${path.path}' }
}

fn (_ MentionTestHost) worktree(_ u64, id u64) ?Worktree {
	for tree in mention_test_fixture.roots { if tree.id == id { return tree.clone() } }
	return none
}

fn (_ MentionTestHost) child_entries(_ u64, path &string) []Entry {
	for child in mention_test_fixture.children {
		if child.parent == *path { return child.entries.clone() }
	}
	return []Entry{}
}

fn (_ MentionTestHost) strip_prefix(path &string, root &string, _ acpmention.PathStyle) ?string {
	if *path == *root { return '' }
	prefix := '${*root}/'
	if path.starts_with(prefix) { return (*path)[prefix.len..] }
	return none
}

fn (_ MentionTestHost) valid_relative_path(path &string, _ acpmention.PathStyle) bool {
	return !path.starts_with('/') && '..' !in path.split('/')
}

fn (_ MentionTestHost) builtin_skill(path &string) ?string {
	if *path == '/builtin/plan.md' { return mention_test_fixture.builtin_text.clone() }
	return none
}

fn (_ MentionTestHost) global_skills_are_remote(_ u64) bool {
	return mention_test_fixture.remote_skills
}

fn (_ MentionTestHost) global_skill_label() string { return 'Global' }

fn (_ MentionTestHost) active_repository(_ u64) ?u64 {
	if mention_test_fixture.repository { return 90 }
	return none
}

fn (_ MentionTestHost) buffer_snapshot(_ u64) BufferSnapshot {
	return BufferSnapshot{ text: mention_test_fixture.buffer_text.clone() }
}

fn (_ MentionTestHost) buffer_absolute_path(_ u64, _ u64) ?string { return '/root/source.v' }

fn (_ MentionTestHost) codeblock_fence(path &string) string { return '```v ${*path}' }

fn (_ MentionTestHost) json_pretty(_ &[]u8) !string {
	mention_test_fixture.json_calls++
	return '{\n  "ok": true\n}'
}

fn (_ MentionTestHost) read_file(_ &string) ![]u8 {
	mention_test_fixture.read_file_calls++
	return [u8(0x89), 0x50, 0x4e, 0x47]
}

fn (_ MentionTestHost) guess_image_format(_ &[]u8) ?ImageFormat { return .png }

fn (_ MentionTestHost) image_extensions() []string { return ['png', 'jpg', 'jpeg', 'gif', 'webp'] }

fn (_ MentionTestHost) language_model_image_format() ImageFormat { return .png }

fn (_ MentionTestHost) file_name(path &string) ?string {
	if path.len == 0 { return none }
	parts := path.split('/')
	return parts.last().clone()
}

fn (_ MentionTestHost) clipboard() ?Clipboard {
	if mention_test_fixture.clipboards.len == 0 { return none }
	return mention_test_fixture.clipboards[0].clone()
}

fn (_ MentionTestHost) http_client(_ u64) u64 { return 91 }

fn (_ MentionTestHost) anchor_in_excerpt(_ u64, anchor Anchor) ?Anchor {
	if mention_test_fixture.anchor_available { return anchor }
	return none
}

fn (_ MentionTestHost) anchor_before(_ u64, offset int) Anchor {
	return Anchor{ id: 1, offset: offset }
}

fn (_ MentionTestHost) anchor_after(_ u64, offset int) Anchor {
	return Anchor{ id: 2, offset: offset }
}

fn (_ MentionTestHost) bias_right(_ u64, anchor Anchor) Anchor { return anchor }

fn (_ MentionTestHost) insert_text(_ u64, text &string) !Anchor {
	mention_test_fixture.inserted << text.clone()
	return Anchor{ id: 3 }
}

fn (_ MentionTestHost) edit(_ u64, range AnchorRange, text &string) {
	mention_test_fixture.edited << text.clone()
	mention_test_fixture.edited_ranges << range
}

fn (_ MentionTestHost) insert_crease(_ u64, _ &Crease) u64 {
	mention_test_fixture.crease_count++
	return mention_test_fixture.crease_count
}

fn (_ MentionTestHost) fold_crease(_ u64, _ &Crease) { mention_test_fixture.folds++ }

fn (_ MentionTestHost) new_loading_id() u64 {
	mention_test_fixture.loading_ids++
	return mention_test_fixture.loading_ids
}

fn (_ MentionTestHost) notify_loading(id u64) { mention_test_fixture.loading_notifies << id }

fn (_ MentionTestHost) is_range_selected(_ u64, _ AnchorRange) bool {
	return mention_test_fixture.selected
}

fn (_ MentionTestHost) notify_error(_ u64, message &string) {
	mention_test_fixture.errors << message.clone()
}

fn (_ MentionTestHost) request_autoscroll_after_frames(_ &arc.Arc[Entity], frames int) {
	mention_test_fixture.autoscroll_frames << frames
}

fn finish_mention(task &MentionTask) MentionPoll {
	for _ in 0 .. 16 {
		result := task.poll()
		if !result.pending { return result }
	}
	panic('scripted mention remained pending')
}

fn test_shared_pending_task_retains_captures_and_cancels_only_last_owner() {
	reset_mention_fixture([MentionTestStep{ kind: .diagnostics, pending_count: 10 }])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	mut project := own_entity(&runtime, 1, .project)
	weak := project.downgrade()
	mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	mut task := mentions.confirm_mention_for_diagnostics(true, false)
	mut sibling := task.clone()
	assert task.strong_count() == 2
	project.drop()
	mut captured := weak.upgrade() or { panic('pending task lost project capture') }
	assert captured.get().id == 1
	captured.drop()
	assert task.poll().pending
	assert mention_test_fixture.wakes == [u64(1)]
	task.drop()
	assert mention_test_fixture.canceled.len == 0
	sibling.drop()
	assert mention_test_fixture.canceled == [u64(1)]
	assert weak.upgrade() == none
	assert mention_test_fixture.released.filter(it.kind == .project && it.id == 1).len == 1
}

fn test_completed_shared_task_reuses_result_without_repolling_or_canceling() {
	reset_mention_fixture([MentionTestStep{ kind: .diagnostics, pending_count: 1, reply: NativePoll{ text: 'diagnostic text' } }])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	mut task := mentions.confirm_mention_for_diagnostics(true, true)
	mut sibling := task.clone()
	assert task.poll().pending
	result := sibling.poll()
	assert !result.pending && result.failure.len == 0
	assert result.value[0].content == 'diagnostic text'
	assert task.peek().value[0].content == 'diagnostic text'
	assert task.poll().value[0].content == 'diagnostic text'
	assert mention_test_fixture.operations[0].polls == 2
	assert mention_test_fixture.completed == [u64(1)]
	task.drop()
	sibling.drop()
	assert mention_test_fixture.canceled.len == 0
}

fn test_set_disambiguates_duplicate_paths_and_preserves_contents_snapshot() {
	reset_mention_fixture([]MentionTestStep{})
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	mut mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	first := acpmention.MentionUri{ kind: .file, path: '/a/src/main.v' }
	second := acpmention.MentionUri{ kind: .file, path: '/b/src/main.v' }
	mentions.insert_mention(10, first.clone(), ready_mention(text_mention('first', []arc.Arc[Entity]{})), []arc.Arc[LoadingContext]{})
	mentions.insert_mention(11, second, ready_mention(text_mention('second', []arc.Arc[Entity]{})), []arc.Arc[LoadingContext]{})
	mentions.insert_mention(12, first, ready_mention(text_mention('copy', []arc.Arc[Entity]{})), []arc.Arc[LoadingContext]{})
	assert mentions.mentions().len == 2
	assert mentions.creases() == [u64(10), 11, 12]
	labels := compute_disambiguated_labels(&mentions.items)
	assert labels[0].label == 'a/src/main.v'
	assert labels[1].label == 'b/src/main.v'
	assert labels[2].label == labels[0].label
	resolved := mentions.resolved_mention_for_crease(10) or { panic('missing crease') }
	assert resolved.value[0].content == 'first'
	mut contents := mentions.contents(false)
	mentions.remove_invalid(&EditorSnapshot{ creases: [CreaseSnapshot{ id: 11, start_valid: false }] })
	assert mentions.creases() == [u64(10), 12]
	mentions.remove_mention(10)
	assert mentions.mention_uri_for_crease(10) == none
	result := contents.poll()
	assert !result.pending && result.entries.len == 3
	assert result.entries[1].mention.content == 'second'
	drained := mentions.clear()
	assert drained.len == 1 && mentions.is_empty()
}

fn test_file_outline_fallback_symbol_lines_and_image_support() {
	reset_mention_fixture([
		MentionTestStep{ kind: .open_buffer, poll_error: 'file missing' },
		MentionTestStep{ kind: .open_buffer, reply: NativePoll{ entity_id: 101 } },
		MentionTestStep{ kind: .outline, reply: NativePoll{ text: 'file outline' } },
		MentionTestStep{ kind: .open_buffer, reply: NativePoll{ entity_id: 102 } },
		MentionTestStep{ kind: .open_image, reply: NativePoll{ entity_id: 201 } },
		MentionTestStep{ kind: .convert_image, reply: NativePoll{ text: 'base64 png' } },
	])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	missing := mentions.confirm_mention_for_file('missing.v', false)
	assert finish_mention(&missing).value[0].kind == .link
	file := mentions.confirm_mention_for_file('source.v', false)
	file_result := finish_mention(&file)
	assert file_result.value[0].content == 'file outline'
	assert file_result.value[0].tracked_buffers[0].get().id == 101
	symbol := mentions.confirm_mention_for_symbol('source.v', acpmention.LineRange{ start: 1, end: 1 })
	assert finish_mention(&symbol).value[0].content == 'second\n'
	unsupported := mentions.confirm_mention_for_file('picture.png', false)
	assert unsupported.poll().failure == 'This model does not support images yet'
	image_task := mentions.confirm_mention_for_file('picture.PNG', true)
	image_result := finish_mention(&image_task)
	assert image_result.value[0].kind == .image
	assert image_result.value[0].image[0].data.get().text == 'base64 png'
	assert image_result.value[0].image[0].format == .png
	assert mention_test_fixture.requests.len == 6
}

fn test_skill_routes_thread_summary_diagnostics_and_git_diff() {
	reset_mention_fixture([
		MentionTestStep{ kind: .open_buffer, reply: NativePoll{ entity_id: 101 } },
		MentionTestStep{ kind: .open_local_buffer, reply: NativePoll{ entity_id: 102 } },
		MentionTestStep{ kind: .load_skill_file, reply: NativePoll{ text: 'disk skill' } },
		MentionTestStep{ kind: .thread_connect, reply: NativePoll{ entity_id: 103 } },
		MentionTestStep{ kind: .thread_summary, reply: NativePoll{ text: 'thread summary' } },
		MentionTestStep{ kind: .diagnostics, reply: NativePoll{ present: false } },
		MentionTestStep{ kind: .git_diff, reply: NativePoll{ text: '' } },
	])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	thread_store := own_entity(&runtime, 2, .thread_store)
	mentions := new(&runtime, project.downgrade(), [thread_store.clone()])
	builtin := mentions.confirm_mention_for_skill('builtin', '/builtin/plan.md')
	assert finish_mention(&builtin).value[0].content == 'built-in skill'
	worktree_skill := mentions.confirm_mention_for_skill('project', '/root/skill.md')
	assert finish_mention(&worktree_skill).value[0].content == 'first\nsecond\nthird\n'
	assert mention_test_fixture.requests[0].path.path == 'skill.md'
	global_skill := mentions.confirm_mention_for_skill('Global', '/outside/remote.md')
	assert finish_mention(&global_skill).value[0].content == 'first\nsecond\nthird\n'
	disk_skill := mentions.confirm_mention_for_skill('elsewhere', '/outside/skill.md')
	assert finish_mention(&disk_skill).value[0].content == 'disk skill'
	thread_task := mentions.confirm_mention_for_thread('thread-id')
	assert finish_mention(&thread_task).value[0].content == 'thread summary'
	diagnostics := mentions.confirm_mention_for_diagnostics(false, true)
	assert finish_mention(&diagnostics).value[0].content == 'No diagnostics found.'
	assert !mention_test_fixture.requests[5].include_errors
	assert mention_test_fixture.requests[5].include_warnings
	diff := mentions.confirm_mention_for_git_diff('main')
	assert finish_mention(&diff).value[0].content == 'No changes found in branch diff.'
	mention_test_fixture.repository = false
	no_repository := mentions.confirm_mention_for_git_diff('main')
	assert no_repository.poll().failure == 'no active repository'
	unsupported := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	no_thread := unsupported.confirm_mention_for_thread('thread-id')
	assert no_thread.poll().failure == 'Thread mentions are only supported for the native agent'
}

fn test_fetch_preserves_exact_mime_routing_status_semantics_and_handlers() {
	reset_mention_fixture([
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 61, status: 500, content_type: 'text/plain' } },
		MentionTestStep{ kind: .read_response_body, reply: NativePoll{ bytes: 'plain server response'.bytes() } },
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 62, status: 200, content_type: 'application/json' } },
		MentionTestStep{ kind: .read_response_body, reply: NativePoll{ bytes: '{"ok":true}'.bytes() } },
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 63, status: 200, content_type: 'text/html' } },
		MentionTestStep{ kind: .read_response_body, reply: NativePoll{ bytes: '<h1>wiki</h1>'.bytes() } },
		MentionTestStep{ kind: .html_to_markdown, reply: NativePoll{ text: '# wiki' } },
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 64, status: 200, content_type: 'text/plain; charset=utf-8' } },
		MentionTestStep{ kind: .read_response_body, reply: NativePoll{ bytes: 'ordinary'.bytes() } },
		MentionTestStep{ kind: .html_to_markdown, reply: NativePoll{ text: 'ordinary' } },
	])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	client := own_entity(&runtime, 50, .http_client)
	plain := fetch_url_content(client.clone(), 'example.com/plain')
	assert finish_mention(&plain).value[0].content == 'plain server response'
	assert mention_test_fixture.requests[0].text == 'https://example.com/plain'
	assert mention_test_fixture.requests[0].follow_redirects
	json := fetch_url_content(client.clone(), 'http://example.com/json')
	assert finish_mention(&json).value[0].content == '```json\n{\n  "ok": true\n}\n```'
	assert mention_test_fixture.json_calls == 1
	wiki := fetch_url_content(client.clone(), 'https://en.wikipedia.org/wiki/Test')
	assert finish_mention(&wiki).value[0].content == '# wiki'
	assert HtmlHandler.wikipedia_infobox in mention_test_fixture.requests[6].handlers
	assert HtmlHandler.code !in mention_test_fixture.requests[6].handlers
	parameterized := fetch_url_content(client.clone(), 'https://example.com/parameterized')
	assert finish_mention(&parameterized).value[0].content == 'ordinary'
	assert HtmlHandler.code in mention_test_fixture.requests[9].handlers
	assert HtmlHandler.wikipedia_chrome !in mention_test_fixture.requests[9].handlers
}

fn test_fetch_rejects_client_status_missing_header_and_bad_utf8() {
	reset_mention_fixture([
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 61, status: 404, content_type: 'text/plain' } },
		MentionTestStep{
			kind:  .read_response_body
			reply: NativePoll{
				bytes: [
					u8(`f`),
					0xff,
				]
			}
		},
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 62, status: 200 } },
		MentionTestStep{ kind: .read_response_body, reply: NativePoll{ bytes: 'body'.bytes() } },
		MentionTestStep{ kind: .http_get, reply: NativePoll{ entity_id: 63, status: 200, content_type: 'text/plain' } },
		MentionTestStep{ kind: .read_response_body, reply: NativePoll{ bytes: [u8(0xff)] } },
	])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	client := own_entity(&runtime, 50, .http_client)
	missing := fetch_url_content(client.clone(), 'https://example.com/missing')
	assert finish_mention(&missing).failure == 'status error 404, response: "f�"'
	no_header := fetch_url_content(client.clone(), 'https://example.com/no-header')
	assert finish_mention(&no_header).failure == 'missing Content-Type header'
	bad_utf8 := fetch_url_content(client.clone(), 'https://example.com/bad')
	assert finish_mention(&bad_utf8).failure == 'invalid UTF-8 response'
	assert mention_test_fixture.completed.len == 6
	assert mention_test_fixture.canceled.len == 0
}

fn test_recursive_directory_collects_descendants_and_skips_failed_children() {
	reset_mention_fixture([
		MentionTestStep{ kind: .open_directory_buffer, reply: NativePoll{ entity_id: 101 } },
		MentionTestStep{ kind: .open_directory_buffer, poll_error: 'unreadable child' },
		MentionTestStep{ kind: .outline, reply: NativePoll{ text: 'child outline' } },
	])
	mention_test_fixture.children = [
		MentionTestChildren{
			parent:  'dir'
			entries: [
				Entry{ kind: .file, path: 'dir/a.v', full_path: '/root/dir/a.v' },
				Entry{ kind: .directory, path: 'dir/sub', full_path: '/root/dir/sub' },
				Entry{ kind: .other, path: 'dir/ignored' },
			]
		},
		MentionTestChildren{ parent: 'dir/sub', entries: [Entry{ kind: .file, path: 'dir/sub/b.v', full_path: '/root/dir/sub/b.v' }] },
	]
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	path := 'dir'
	files := collect_files_in_path(&runtime, 1, &path)
	assert files.len == 2
	assert files[1].path == 'dir/sub/b.v'
	task := full_mention_for_directory(&project, &path)
	result := finish_mention(&task)
	assert result.failure.len == 0
	assert result.value[0].content == '\n```v /root/dir/a.v\nchild outline\n```'
	assert result.value[0].tracked_buffers.len == 1
	assert result.value[0].tracked_buffers[0].get().id == 101
	assert mention_test_fixture.completed.len == 3
}

fn completed_loading_context(runtime &arc.Arc[Runtime], editor &arc.Arc[Entity]) arc.Arc[LoadingContext] {
	loading := render_mention_fold_button(runtime, 'loading name', 'icons/file.svg', none,
		[]acpmention.MentionUri{}, []arc.Weak[Entity]{}, AnchorRange{}, []ImagePreviewTask{}, editor.downgrade())
	before := editor.strong_count()
	assert loading.context[0].get().render().loading
	assert loading.renderer[0].render(7, AnchorRange{}).toggled
	assert editor.strong_count() == before
	return loading.context[0].clone()
}

fn test_loading_sender_notifies_and_weak_renderers_do_not_retain_editor() {
	reset_mention_fixture([]MentionTestStep{})
	mention_test_fixture.selected = true
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	mut editor := own_entity(&runtime, 3, .editor)
	weak_editor := editor.downgrade()
	renderer := render_fold_icon_button('icons/file.svg', 'label', none,
		[]acpmention.MentionUri{}, []arc.Weak[Entity]{}, editor.downgrade())
	assert renderer.render(7, AnchorRange{}).toggled
	assert editor.strong_count() == 1
	context := completed_loading_context(&runtime, &editor)
	assert !context.get().render().loading
	assert mention_test_fixture.loading_notifies == [u64(1)]
	new_label := 'disambiguated name'
	context.get().set_label(&new_label)
	assert context.get().render().label == new_label
	assert mention_test_fixture.loading_notifies == [u64(1), 1]
	assert editor.strong_count() == 1
	editor.drop()
	assert weak_editor.upgrade() == none
	assert !renderer.render(7, AnchorRange{}).toggled
	assert !context.get().render().toggled
	assert mention_test_fixture.released.filter(it.kind == .editor && it.id == 3).len == 1
}

fn test_image_preview_hover_waits_then_notifies_once() {
	reset_mention_fixture([MentionTestStep{
		kind:          .open_image
		pending_count: 1
		reply:         NativePoll{ entity_id: 30, format: .jpeg, bytes: [u8(1), 2, 3] }
	}])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	preview := open_image_preview(&runtime, &project, ProjectPath{ worktree_id: 1, path: 'image.jpg' })
	element := Element{ kind: .mention, preview: [preview.clone()] }
	mut hover := element.open_preview(&runtime) or { panic('missing image preview') }
	assert hover.render().kind == .empty
	assert !hover.poll()
	assert mention_test_fixture.wakes == [u64(1)]
	assert hover.poll()
	image := hover.render()
	assert image.kind == .image
	assert image.image[0].format == .jpeg
	assert image.image[0].entity[0].get().id == 30
	assert image.max_width == 96 && image.rounded_small && image.height_auto
	assert hover.poll()
	assert mention_test_fixture.operations[0].polls == 2
	assert mention_test_fixture.loading_notifies == [u64(1)]
}

fn test_completion_error_removes_crease_and_releases_weak_workspace_upgrade() {
	reset_mention_fixture([
		MentionTestStep{ kind: .open_buffer, reply: NativePoll{ entity_id: 101 } },
		MentionTestStep{ kind: .outline, poll_error: 'outline failed' },
	])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	mut editor := own_entity(&runtime, 3, .editor)
	mut workspace := own_entity(&runtime, 4, .workspace)
	weak_editor := editor.downgrade()
	weak_workspace := workspace.downgrade()
	mut mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	project_owners := project.strong_count()
	mention_test_fixture.anchor_available = false
	mut abandoned := mentions.confirm_mention_completion('missing anchor', Anchor{}, 4,
		acpmention.MentionUri{ kind: .file, path: 'source.v' }, false, editor.clone(), &workspace)
	assert abandoned.poll(mut mentions)
	assert project.strong_count() == project_owners
	assert editor.strong_count() == 1
	mention_test_fixture.anchor_available = true
	mut task := mentions.confirm_mention_completion('source.v', Anchor{}, 8,
		acpmention.MentionUri{ kind: .file, path: 'source.v' }, false, editor.clone(), &workspace)
	assert !mentions.is_empty()
	assert !task.poll(mut mentions)
	assert task.poll(mut mentions)
	assert mentions.is_empty()
	assert mention_test_fixture.errors == ['outline failed']
	assert mention_test_fixture.edited == ['']
	assert mention_test_fixture.edited_ranges[0].end.offset == 9
	assert mention_test_fixture.folds == 1
	assert editor.strong_count() == 1
	assert workspace.strong_count() == 1
	editor.drop()
	workspace.drop()
	assert weak_editor.upgrade() == none
	assert weak_workspace.upgrade() == none
	assert mention_test_fixture.released.filter(it.kind == .editor && it.id == 3).len == 1
	assert mention_test_fixture.released.filter(it.kind == .workspace && it.id == 4).len == 1
}

fn assert_selected_mention(mentions &MentionSet) {
	resolved := mentions.resolved_mention_for_crease(1) or { panic('selection crease missing') }
	assert resolved.uri.kind == .selection
	assert resolved.uri.line_range == acpmention.LineRange{ start: 1, end: 1 }
	assert resolved.value[0].content == 'second'
	assert resolved.value[0].tracked_buffers[0].get().id == 5
}

fn test_selection_tracks_buffer_and_autoscrolls_after_two_frames() {
	reset_mention_fixture([]MentionTestStep{})
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	editor := own_entity(&runtime, 3, .editor)
	workspace := own_entity(&runtime, 4, .workspace)
	mut buffer := own_entity(&runtime, 5, .buffer)
	weak_buffer := buffer.downgrade()
	mut mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	mentions.confirm_mention_for_selection(AnchorRange{ start: Anchor{ offset: 100 } },
		[BufferSelection{
			buffer:          buffer.clone()
			selection_range: AnchorRange{ start: Anchor{ offset: 6 }, end: Anchor{ offset: 12 } }
			range_to_fold:   OffsetRange{ start: 0, end: 6 }
		}], editor.clone(), workspace.downgrade())
	assert_selected_mention(&mentions)
	assert mention_test_fixture.autoscroll_frames == [2]
	assert mention_test_fixture.folds == 1
	assert buffer.strong_count() == 2
	mentions.remove_mention(1)
	buffer.drop()
	assert weak_buffer.upgrade() == none
	assert mention_test_fixture.released.filter(it.kind == .buffer && it.id == 5).len == 1
}

fn test_clipboard_bitmap_priority_failure_range_and_text_fallback() {
	reset_mention_fixture([MentionTestStep{ kind: .convert_image, poll_error: 'conversion failed' }])
	runtime := arc.new(Runtime{ api: MentionTestHost{} })
	project := own_entity(&runtime, 1, .project)
	editor := own_entity(&runtime, 3, .editor)
	workspace := own_entity(&runtime, 4, .workspace)
	mut mentions := new(&runtime, project.downgrade(), []arc.Arc[Entity]{})
	mention_test_fixture.clipboards = [Clipboard{
		entries: [ClipboardEntry{ kind: .text },
			ClipboardEntry{ kind: .image, image: Image{ format: .png, bytes: [u8(1)] } }]
	}]
	assert paste_images_as_context(editor.clone(), workspace.downgrade()) == none
	assert editor.strong_count() == 1
	mention_test_fixture.clipboards = [Clipboard{
		entries: [
			ClipboardEntry{ kind: .image, image: Image{ format: .png, bytes: [u8(1)] } },
			ClipboardEntry{ kind: .external_paths, paths: ['/root/external.png'] },
		]
	}]
	mut images := paste_images_as_context(editor.clone(), workspace.downgrade()) or { panic('bitmap paste ignored') }
	assert images.poll(mut mentions)
	assert mention_test_fixture.read_file_calls == 0
	assert mention_test_fixture.errors == ['conversion failed']
	assert mentions.is_empty()
	assert mention_test_fixture.inserted.len == 1
	assert mention_test_fixture.inserted[0].ends_with(' ')
	assert mention_test_fixture.edited_ranges[0].end.offset == mention_test_fixture.inserted[0].len - 1
	assert editor.strong_count() == 1
	assert workspace.strong_count() == 1
	mention_test_fixture.clipboards = [Clipboard{ entries: [ClipboardEntry{ kind: .other }], text: 'fallback text' }]
	mut fallback := paste_images_as_context(editor.clone(), workspace.downgrade()) or { panic('clipboard fallback missing') }
	assert fallback.poll(mut mentions)
	assert mention_test_fixture.inserted.last() == 'fallback text'
	assert editor.strong_count() == 1
}
