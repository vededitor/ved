// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.agent.messageeditor as me

struct Harness {
mut:
	text                      string
	creases                   []me.Crease
	selections                []me.Selection
	newest_selection          int
	read_only                 bool
	mode                      me.EditorMode
	menu                      bool
	configured                bool
	next_id                   u64 = 100
	pending_kind              map[u64]int
	pending_path              map[u64]string
	inserted_images           int
	confirmed_paths           int
	worktree_released         int
	released                  int
	host_released             int
	event                     me.EventKind
	event_cursor              int
	stopped                   int
	notified                  int
	cleared_hints             int
	buffer_resolution         bool
	last_mime                 string
	selection_crease_attempts int
	ordinary_pastes           int
	project_local             bool = true
	singleton                 bool = true
	project_entry_ready       bool = true
	omit_uri                  bool
	fail_repository           bool
	repository_available      bool
	retain_deferred           bool
	provide_registry          bool
	last_subscription         u64
	crease_resources          bool
	last_crease_sender        u64
	last_crease               u64
	created_handles           map[u64]me.NativeKind
	released_handles          map[u64]int
}

__global message_harness = Harness{}
__global runtimes []me.Runtime
__global deferred_callbacks []me.NativeHandle

fn release_native(kind me.NativeKind, id u64) {
	message_harness.released++
	message_harness.released_handles[id]++
	if kind == .worktree { message_harness.worktree_released++ }
}

fn release_host(_ u64) { message_harness.host_released++ }

fn handle(kind me.NativeKind) me.NativeHandle {
	message_harness.next_id++
	message_harness.created_handles[message_harness.next_id] = kind
	return me.new_native_handle(message_harness.next_id, kind, release_native, runtimes[0].clone())
}

fn task(kind int, path string) me.NativeReply {
	token := handle(.task)
	message_harness.pending_kind[token.id] = kind
	message_harness.pending_path[token.id] = path
	return me.NativeReply{ handles: [token] }
}

fn scheduler(_ u64, work me.BackgroundTask) {
	mut pending := work
	for _ in 0 .. 1000 {
		if pending.poll() or { panic(err) } {
			drop_owned(pending)
			return
		}
	}
	panic('continuation did not terminate')
}

fn fake(_ u64, r &me.NativeRequest) !me.NativeReply {
	match r.op {
		.new_editor {
			assert !r.config.show_indent_guides && !r.config.show_wrap_guides
			assert r.config.show_completions_on_input && r.config.soft_wrap && !r.config.mouse_wheel_zoom && r.config.modal_editing
			assert r.config.min_entries_visible == 12 && r.config.max_entries_visible == 12
			message_harness.configured = true
			return me.NativeReply{ handles: [handle(.editor)] }
		}
		.new_mention_set { return me.NativeReply{ handles: [handle(.mention_set)] } }
		.project_language_registry {
			if message_harness.provide_registry {
				return me.NativeReply{ handles: [handle(.language_registry)] }
			}
			return me.NativeReply{}
		}
		.language_for_name { return task(8, '') }
		.prompt_for_images { return task(7, '') }
		.subscribe_editor {
			subscription := handle(.subscription)
			message_harness.last_subscription = subscription.id
			return me.NativeReply{ handles: [subscription] }
		}
		.snapshot {
			return me.NativeReply{ snapshots: [me.Snapshot{ text: message_harness.text.clone(), creases: message_harness.creases.clone(), selections: message_harness.selections.clone(), newest_selection: message_harness.newest_selection, read_only: message_harness.read_only, singleton: message_harness.singleton, mode: message_harness.mode, completions_visible: message_harness.menu }] }
		}
		.workspace_project {
			return me.NativeReply{ handles: [handle(.project)], path_style: .posix }
		}
		.project_is_local { return me.NativeReply{ boolean: message_harness.project_local } }
		.parse_slash_command {
			index := r.text.index('/') or { return me.NativeReply{} }
			word := r.text[index..].split(' ')[0]
			return me.NativeReply{ parsed_commands: [me.ParsedCommand{ range: me.Range{ start: index, end: index + word.len }, name: word[1..], has_command: word.len > 1, has_argument: r.text[index + word.len..].trim_space().len > 0 }] }
		}
		.parse_uri {
			if !r.text.starts_with('file://') { return error('invalid URI') }
			return me.NativeReply{ uris: [me.Uri{ kind: .file, uri: r.text.clone(), name: 'file', link: '[@file](${r.text})' }] }
		}
		.make_uri {
			if message_harness.omit_uri { return me.NativeReply{} }
			uri := if r.uri_kind == .pasted_image {
				'image://${r.text}'
			} else {
				'file://${r.text}'
			}
			return me.NativeReply{ uris: [me.Uri{ kind: r.uri_kind, uri: uri.clone(), name: r.text.clone(), link: '[@${r.text}](${uri})' }] }
		}
		.anchor_before, .anchor_after {
			return me.NativeReply{ anchors: [me.Anchor{ id: u64(r.number + 1), offset: r.number }] }
		}
		.anchor_to_buffer, .bias_left, .bias_right { return me.NativeReply{ anchors: [r.anchor] } }
		.resolve_anchor { return me.NativeReply{ number: r.anchor.offset } }
		.emit {
			message_harness.event = r.event.kind
			message_harness.event_cursor = r.event.cursor_offset
		}
		.defer_emit {
			if message_harness.retain_deferred { deferred_callbacks << r.handles[0].clone() }
		}
		.stop_propagation { message_harness.stopped++ }
		.notify { message_harness.notified++ }
		.clear_inlay_hints { message_harness.cleared_hints++ }
		.set_text { message_harness.text = r.text.clone() }
		.insert { message_harness.text += r.text }
		.clear {
			if !message_harness.read_only { message_harness.text = '' }
		}
		.set_read_only { message_harness.read_only = r.boolean }
		.set_mode { message_harness.mode = r.mode }
		.clear_mentions { message_harness.creases.clear() }
		.paste_item { message_harness.ordinary_pastes++ }
		.project_path_for_absolute_path {
			return me.NativeReply{ paths: [me.ProjectPath{ path: r.text.clone() }] }
		}
		.mention_contents { return task(1, '') }
		.load_external_image { return task(2, r.text.clone()) }
		.resolve_project_path { return task(3, r.text.clone()) }
		.insert_images {
			message_harness.inserted_images += r.images.len
			return task(4, '')
		}
		.project_entry {
			return me.NativeReply{ ready: message_harness.project_entry_ready, text: 'file', secondary: r.path.path.clone() }
		}
		.active_repository {
			if message_harness.fail_repository { return error('repository unavailable') }
			if message_harness.repository_available {
				return me.NativeReply{ handles: [handle(.project)] }
			}
		}
		.default_branch { return task(6, '') }
		.confirm_mention_completion {
			message_harness.confirmed_paths++
			return task(4, '')
		}
		.confirm_mention_git_diff {
			if message_harness.crease_resources {
				assert message_harness.released_handles[message_harness.last_crease_sender] == 1
			}
			return task(4, '')
		}
		.image_mime {
			return me.NativeReply{
				boolean: r.text in ['image/png', 'image/jpg']
				text:    if r.text == 'image/jpg' {
					'image/jpeg'
				} else {
					r.text.clone()
				}
			}
		}
		.insert_crease {
			if message_harness.crease_resources {
				sender := handle(.sender)
				crease := handle(.crease)
				message_harness.last_crease_sender = sender.id
				message_harness.last_crease = crease.id
				return me.NativeReply{ boolean: true, number: 1, handles: [sender, crease] }
			}
			if r.uri.kind == .selection {
				message_harness.selection_crease_attempts++
				return me.NativeReply{}
			}
			return me.NativeReply{ boolean: true, number: 1 }
		}
		.insert_mention { message_harness.last_mime = r.mention.mime_type.clone() }
		.poll_task {
			id := r.handles[0].id
			match message_harness.pending_kind[id] {
				1 {
					return me.NativeReply{ ready: true, mentions: message_harness.creases.clone() }
				}
				2 { return fake_image_result(message_harness.pending_path[id].clone()) }
				3 {
					return me.NativeReply{ ready: true, paths: [me.ProjectPath{ path: message_harness.pending_path[id].clone() }], handles: [handle(.worktree)] }
				}
				5 { return error('nested receiver failed') }
				6 { return me.NativeReply{ ready: true, boolean: true, text: 'main' } }
				7 { return me.NativeReply{ ready: true, boolean: true, strings: ['image.png'] } }
				8 { return me.NativeReply{ ready: true, handles: [handle(.language)] } }
				else { return me.NativeReply{ ready: true } }
			}
		}
		else {}
	}
	return me.NativeReply{}
}

fn fake_image_result(path string) me.NativeReply {
	if path.ends_with('.png') {
		return me.NativeReply{ ready: true, images: [me.Image{ bytes: [u8(1), 2], name: path.clone(), format: 'image/png' }] }
	}
	return me.NativeReply{ ready: true }
}

fn capabilities() me.SessionCapabilities {
	return me.SessionCapabilities.new(.markdown, me.PromptCapabilities{ image: true, embedded_context: true }, [
		me.Command{ kind: .command, name: 'run', description: 'Run a command', input_kind: .text, hint: 'argument' },
		me.Command{ kind: .unknown, name: 'hidden' },
	], [me.AvailableSkill{ name: 'skill', source: '' },
		me.AvailableSkill{ name: 'skill', source: 'scope:with:colon' }])
}

fn check_capabilities() {
	agent := 'agent'
	c := capabilities()
	source_commands := c.available_commands()
	source_skills := c.available_skills()
	assert c.available_commands().len() == 1
	assert c.supports_images() && c.supports_embedded_context() && c.has_slash_completions()
	assert c.supported_modes(true) == [me.ContextType.file, .symbol, .thread, .diagnostics, .fetch,
		.skill, .branch_diff]
	assert c.supported_modes(false).len == 6
	commands := c.completion_commands()
	assert commands[0].format == .markdown && commands[0].requires_argument
	assert me.format_available_commands(&source_commands.values, &source_skills.values) == '/:skill, /scope:with:colon:skill, /run'
	for name in ['run', 'skill', ':skill', 'scope:with:colon:skill'] {
		me.validate_parsed_command(&me.ParsedCommand{ has_command: true, name: name }, &source_commands.values, &source_skills.values, &agent) or { panic(err) }
	}
	mut rejected := false
	me.validate_parsed_command(&me.ParsedCommand{ has_command: true, name: 'other:skill' }, &source_commands.values, &source_skills.values, &agent) or {
		rejected = true
		assert err.msg().contains('not a recognized command')
	}
	assert rejected
	me.validate_parsed_command(&me.ParsedCommand{ range: me.Range{ start: 1 }, has_command: true, name: 'unknown' }, &source_commands.values, &source_skills.values, &agent) or { panic(err) }
	shared_cap := me.new_shared_capabilities(c)
	cap_alias := shared_cap.clone()
	assert shared_cap.strong_count() == 2
	shared_cap.replace(me.SessionCapabilities.from_acp_commands(me.PromptCapabilities{}, []me.Command{}))
	assert !cap_alias.snapshot().supports_images()
	locals := me.new_local_commands()
	alias := locals.clone()
	locals.replace([me.LocalCommand{ name: 'feedback' }])
	assert alias.snapshot()[0].name == 'feedback'
}

fn check_content(host &me.Host) {
	text := '\u00a0hello MIDDLE tail\u3000'
	uri := me.Uri{ kind: .file, uri: 'file:///x', name: 'x', link: '[@x](file:///x)' }
	creases := [me.Crease{ id: 1, range: me.Range{ start: 8, end: 14 }, uri: [uri.clone()], mention: [me.Mention{ kind: .text, content: 'contents' }] }]
	blocks := me.build_chunks_from_creases(&text, &creases, true)
	assert blocks.blocks.len == 3 && blocks.blocks[0].text == 'hello '
	assert blocks.blocks[1].kind == .resource && blocks.blocks[1].text == 'contents'
	assert blocks.blocks[2].text == ' tail'
	links := me.build_chunks_from_creases(&text, &creases, false)
	assert links.blocks[1].kind == .resource_link
	unresolved := [me.Crease{ id: 2, range: me.Range{ start: 3, end: 5 } }]
	plain := me.build_chunks_from_creases(&text, &unresolved, true)
	assert plain.blocks.len == 1 && plain.blocks[0].text == 'hello MIDDLE tail'
	source := 'é [@nested[name]](file:///a(b).rs) [@bad](nope) [@ok](file:///x)'
	parsed := me.parse_mention_links(&source, .posix, host)
	assert parsed.len == 2 && parsed[0].range.start == 3 && parsed[0].uri.uri == 'file:///a(b).rs'
	assert source[parsed[1].range.start..parsed[1].range.end] == '[@ok](file:///x)'
	balanced := '[a[b]]'
	bad := '[bad'
	assert (me.find_matching_bracket(&balanced, `[`, `]`) or { -1 }) == 5
	assert me.find_matching_bracket(&bad, `[`, `]`) == none
	valid := me.Mention{ kind: .image, image_data: 'AQI=', mime_type: 'image/png' }
	preview := me.image_preview_task_for_mention(&valid) or { panic('valid base64 rejected') }
	assert preview.get().bytes == [u8(1), 2]
	for data in ['AQI', 'AQJ=', 'A===', '!!!!'] {
		assert me.image_preview_task_for_mention(&me.Mention{ kind: .image, image_data: data }) == none
	}
	snapshot := me.Snapshot{ text: 'a M z\nnext', creases: [me.Crease{ range: me.Range{ start: 2, end: 3 }, uri: [uri.clone()] }], selections: [me.Selection{ range: me.Range{ start: 2, end: 3 } }] }
	serialized := me.serialize_snapshot_selection(&snapshot, false) or { panic('selection should include mention') }
	assert serialized.text == '[@x](file:///x)' && serialized.ranges == [me.Range{ start: 2, end: 3 }]
	line := me.Snapshot{ text: 'a M z\nnext', creases: snapshot.creases.clone(), selections: [me.Selection{ range: me.Range{ start: 2, end: 2 } }] }
	whole := me.serialize_snapshot_selection(&line, true) or { panic('line should include mention') }
	assert whole.text == 'a [@x](file:///x) z\n' && whole.ranges[0].end == 6
}

fn check_editor(host &me.Host, workspace &me.NativeHandle, project &me.NativeHandle) {
	mut editor := me.MessageEditor.new(handle(.message_editor), workspace.downgrade(), project.downgrade(), []me.NativeHandle{}, me.new_shared_capabilities(capabilities()), 'agent', 'Ask', .full, host.clone())
	assert message_harness.configured
	message_harness.text = '/run'
	hint := editor.command_hint(&me.Snapshot{ text: message_harness.text.clone() }) or { panic('missing command hint') }
	assert hint.label == ' argument' && hint.position == 4
	message_harness.text = '   '
	editor.send_immediately()
	before := message_harness.cleared_hints
	editor.send()
	assert message_harness.event == .send && message_harness.cleared_hints == before
	message_harness.text = 'hi'
	editor.send_immediately()
	assert message_harness.event == .send_immediately && message_harness.cleared_hints == before + 1
	message_harness.read_only = true
	message_harness.selections = [me.Selection{ head: me.Anchor{ offset: 0 } },
		me.Selection{ head: me.Anchor{ offset: 1 } }, me.Selection{ head: me.Anchor{ offset: 2 } }]
	message_harness.newest_selection = 1
	editor.handle_editor_event(&me.EditorEvent{ kind: .input_ignored, text: 'x' })
	assert message_harness.event == .input_attempted && message_harness.event_cursor == 1
	editor.handle_editor_event(&me.EditorEvent{ kind: .input_handled, text: 'y' })
	assert message_harness.event_cursor == 1
	message_harness.newest_selection = 0
	message_harness.read_only = false
	// Validation uses the original command, while content uses the later snapshot.
	message_harness.text = '/run'
	mut pending := editor.contents(false)
	message_harness.text = 'updated after mention resolution'
	result := pending.poll() or { panic(err) }
	assert result.len == 1 && result[0].blocks[0].text == 'updated after mention resolution'
	editor.set_message([me.ContentBlock{ kind: .text, text: 'one\r\ntwo\rthree' }])
	assert message_harness.text == 'one\ntwo\nthree'
	editor.set_message([me.ContentBlock{ kind: .image, data: 'AQI=', mime_type: 'image/jpg' }])
	assert message_harness.last_mime == 'image/jpeg'
	editor.set_source_message([
		me.ContentBlock{ kind: .other, can_convert_to_v1: false },
		me.ContentBlock{ kind: .text, text: 'kept', can_convert_to_v1: false },
	])
	assert message_harness.text == 'kept\n[Unsupported message content — this message cannot be edited or resent]'
	message_harness.text = ''
	message_harness.selections = [me.Selection{ start_anchor: me.Anchor{ id: 1 }, end_anchor: me.Anchor{ id: 1 }, head: me.Anchor{ id: 1 } }]
	// Some(empty metadata) stops find_map; absent/invalid metadata permits the
	// later successfully decoded multiline selection to become a crease.
	multiline := me.ClipboardEntry{ kind: .text, text: 'second', has_selection_metadata: true, selections: [me.ClipboardSelection{ file_path: '/project/file.rs', has_path: true, start_line: 1, end_line: 2, has_lines: true }] }
	before_pastes := message_harness.ordinary_pastes
	before_creases := message_harness.selection_crease_attempts
	editor.paste_item(&me.ClipboardItem{
		entries: [
			me.ClipboardEntry{ kind: .text, text: 'first', has_selection_metadata: true },
			multiline.clone(),
		]
	})
	assert message_harness.ordinary_pastes == before_pastes + 1 && message_harness.selection_crease_attempts == before_creases
	editor.paste_item(&me.ClipboardItem{
		entries: [
			me.ClipboardEntry{ kind: .text, text: 'first' },
			multiline.clone(),
		]
	})
	assert message_harness.ordinary_pastes == before_pastes + 1 && message_harness.selection_crease_attempts == before_creases + 1
	clipboard := me.ClipboardItem{
		entries: [
			me.ClipboardEntry{ kind: .image, image: me.Image{ bytes: [u8(9)], format: 'image/png' } },
			me.ClipboardEntry{ kind: .external_paths, paths: ['same.png', 'file.rs'] },
		]
	}
	assert editor.handle_pasted_context(&clipboard)
	assert message_harness.inserted_images == 1 && message_harness.confirmed_paths == 1 && message_harness.worktree_released == 1
	assert !editor.handle_pasted_context(&me.ClipboardItem{
		entries: [
			me.ClipboardEntry{ kind: .text, text: 'text' },
			me.ClipboardEntry{ kind: .image },
		]
	})
}

fn check_weak() {
	before := message_harness.released
	mut handles := [handle(.workspace)]
	weak := handles[0].downgrade()
	if alive := weak.upgrade() {
		assert alive.id == handles[0].id
	} else {
		panic('live upgrade failed')
	}
	handles.clear()
	assert weak.upgrade() == none
	assert message_harness.released == before + 1
}

__global exported_runtime_releases int
__global exported_resource_releases int

fn release_exported_runtime(_ u64) { exported_runtime_releases++ }

fn release_exported_resource(_ me.NativeKind, _ u64) { exported_resource_releases++ }

fn exported_resource() me.NativeHandle {
	host := me.new_host(99, fake, scheduler, release_exported_runtime)
	return me.new_native_handle(1000, .buffer, release_exported_resource, host.runtime())
}

fn check_exported_runtime() {
	mut values := [exported_resource()]
	assert exported_runtime_releases == 0 && exported_resource_releases == 0
	values.clear()
	assert exported_runtime_releases == 1 && exported_resource_releases == 1
}

fn main() {
	host := me.new_host(1, fake, scheduler, release_host)
	runtimes << host.runtime()
	workspace := handle(.workspace)
	project := handle(.project)
	check_capabilities()
	check_content(&host)
	check_editor(&host, &workspace, &project)
	check_weak()
	mut failed_future := task(5, '')
	mut branch_task := me.BackgroundTask{ kind: .branch_diff, host: host.clone(), task_handles: [failed_future.handles.pop_left()] }
	mut branch_failed := false
	branch_task.poll() or {
		branch_failed = true
		assert err.msg() == 'Could not determine default branch'
	}
	assert branch_failed
	check_exported_runtime()
	check_temporary_weak_upgrades(&host)
	println('messageeditor: capability, command, content, paste, continuation and ownership checks passed')
}
