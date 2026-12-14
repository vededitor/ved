// SPDX-License-Identifier: GPL-3.0-or-later
// Behavioral fixture: native dependencies are injected only in this example.
module main

import modules.project.projectcore as pc

struct Written implements IClone {
	path string
	data []u8
}

__global (
	released = map[u64]int{}
	closed   = map[u64]int{}
	writes   = []Written{}
	calls    = []string{}
	lease_id = u64(1000)
)

fn released_native(_ u64, id u64) { released[id]++ }

fn closed_host(id u64) { closed[id]++ }

fn native_call(_ u64, request pc.NativeRequest) !pc.NativeReply {
	calls << request.op.str()
	match request.op {
		.new_project_entity, .construct_local, .construct_remote, .construct_collab,
		.construct_noop, .subscribe_entity, .bounded_response_channel {
			if request.op == .subscribe_entity && request.service == .remote {
				return pc.NativeReply{}
			}
			lease_id++
			return pc.NativeReply{ id: lease_id }
		}
		.write_file { writes << Written{ path: request.text.clone(), data: request.data.clone() } }
		.path_style { return pc.NativeReply{ flag: false } }
		.worktrees {
			return pc.NativeReply{ worktrees: [pc.Worktree{ id: 7, abs_path: '/repo', root_name: 'repo', visible: true, root_entry_id: pc.some_number(1), entries: [
				pc.Entry{ id: 1, path: '', is_dir: true },
				pc.Entry{ id: 2, path: 'src', is_dir: true },
				pc.Entry{ id: 3, path: 'src/a.v' },
				pc.Entry{ id: 4, path: 'ignored', is_dir: true, ignored: true },
			], ignored_paths: ['ignored'] }] }
		}
		.sanitize_path { return pc.NativeReply{ text: request.text.clone() } }
		.get_by_path, .open_buffer {
			return pc.NativeReply{ buffer: [pc.Buffer{ id: 9, file: [pc.File{ worktree_id: 7, path: request.path.path.clone(), entry_id: pc.some_number(3) }] }] }
		}
		.get {
			if request.id == 9 {
				return pc.NativeReply{ buffer: [pc.Buffer{ id: 9, file: [pc.File{ worktree_id: 7, path: 'src/a.v', entry_id: pc.some_number(3) }] }] }
			}
		}
		.buffers { return pc.NativeReply{ buffers: []pc.Buffer{} } }
		.expand_tilde { return pc.NativeReply{ text: request.text.replace('~', '/home/test') } }
		.home_dir { return pc.NativeReply{ present: true, text: '/home/test' } }
		.receive_prompt_response { return pc.NativeReply{ present: true, text: 'Yes' } }
		.parse_uri { return pc.NativeReply{ present: true, text: request.text.clone() } }
		.receive_show_document_response { return pc.NativeReply{ flag: true } }
		else {}
	}
	return pc.NativeReply{}
}

fn borrowed_item(item &pc.ProjectItem) bool { return item.is_dirty() }

fn owned_native(value pc.Native) { _ = &value }

fn owned_guard(value pc.RemotelyCreatedModelGuard) { _ = &value }

fn weak_from_scope(host &pc.Host) pc.WeakNative {
	value := host.native(10)
	other := value.clone()
	assert value.strong_count() == 2
	weak := value.downgrade()
	if temporary := weak.upgrade() {
		assert temporary.id == 10
		assert value.strong_count() == 3
	} else {
		panic('live weak failed')
	}
	_ = &other
	return weak
}

fn guard_outlives_models(host &pc.Host) pc.RemotelyCreatedModelGuard {
	models := pc.new_models()
	return models.retain([host.native(30)], []pc.Native{})
}

fn check_ownership(host &pc.Host) {
	weak := weak_from_scope(host)
	assert weak.upgrade() == none
	assert released[10] == 1
	value := host.native(20)
	models := pc.new_models()
	first := models.retain([value.clone()], []pc.Native{})
	second := models.retain([]pc.Native{}, []pc.Native{})
	assert models.retained_count() == 2
	assert value.strong_count() == 2
	owned_guard(first)
	assert models.retained_count() == 1
	assert value.strong_count() == 2
	owned_guard(second)
	assert models.retained_count() == 0
	assert value.strong_count() == 1
	orphan := guard_outlives_models(host)
	assert released[30] == 1
	owned_guard(orphan)
	assert released[30] == 1
	owned_native(host.native(40))
	assert released[40] == 1
}

fn check_values() {
	for path in ['a//b', 'a/./b', 'a/../b', '.', '..', '/absolute'] {
		assert pc.ProjectPath.from_proto(pc.ProtoProjectPath{ path: path }) == none
	}
	valid := pc.ProjectPath.from_proto(pc.ProtoProjectPath{ worktree_id: 7, path: '././a/b///' }) or { panic('valid relative path rejected') }
	assert valid.path == 'a/b'
	assert valid.starts_with(&pc.ProjectPath{ worktree_id: 7, path: 'a' })
	assert !valid.starts_with(&pc.ProjectPath{ worktree_id: 8, path: 'a' })
	assert !pc.ProjectPath{ worktree_id: 7, path: 'abc' }.starts_with(&pc.ProjectPath{ worktree_id: 7, path: 'a' })
	buffer := pc.Buffer{ dirty: true, file: [pc.File{ worktree_id: 7, path: 'a', entry_id: pc.some_number(2) }] }
	item := pc.ProjectItem(buffer.clone())
	assert borrowed_item(&item)
	assert item.entry_id().value == 2
	path := item.project_path() or { panic('ProjectItem path missing') }
	assert path.path == 'a'
	assert pc.CompletionIntent.complete.is_complete()
	assert !pc.CompletionIntent.complete_with_insert.is_complete()
	assert pc.CompletionIntent.compose.is_compose()
	mut display := pc.CompletionDisplayOptions{ dynamic_width: true }
	display.merge(&pc.CompletionDisplayOptions{ dynamic_width: false })
	assert !display.dynamic_width
	key := pc.ProjectGroupKey.new([]pc.RemoteConnection{}, ['/repos/zed.git', '/code/v'])
	assert key.display_name(&map[string]int{}) == 'zed, v'
	suffix_path := '/repos/zed/src'
	assert pc.path_suffix(&suffix_path, 1) == 'zed/src'
	set := pc.PathMatchCandidateSet{ snapshot: pc.Worktree{ id: 7, root_name: 'repo', entries: [
		pc.Entry{ path: '', is_dir: true },
		pc.Entry{ path: 'a' },
		pc.Entry{ path: 'hidden', ignored: true },
	] }, candidates_kind: .files }
	assert set.len() == 1
	mut iterator := set.candidates(0)
	candidate := iterator.next() or { panic('missing candidate') }
	assert candidate.path == 'a'
	assert iterator.next() == none
}

fn check_project(host &pc.Host) ! {
	mut project := pc.Project.local(host.clone(), pc.ProjectOptions{})!
	factory := pc.buffer_project_item_factory()
	opened := factory.try_open(&project, &pc.ProjectPath{ worktree_id: 7, path: 'src/a.v' })!
	assert opened.len == 1 && opened[0].id == 9
	assert project.is_local() && !project.is_remote() && !project.is_shared()
	root_path := '/repo'
	directory_path := '/repo/src'
	file_path := '/repo/src/a.v'
	ignored_path := '/repo/ignored/nested'
	existing_path := 'repo/src/a.v'
	new_path := 'repo/new.v'
	root := project.visibility_for_path(&root_path, true)
	assert root.present && root.value
	assert !project.visibility_for_path(&directory_path, true).present
	assert project.visibility_for_path(&file_path, true).value
	assert !project.visibility_for_path(&ignored_path, false).present
	assert !project.visibility_for_subpath(&root_path).present
	chosen := project.find_project_path(&existing_path) or { panic('missing project path') }
	assert chosen.path == 'src/a.v'
	fresh := project.find_project_path(&new_path) or { panic('missing new project path') }
	assert fresh.path == 'new.v'
	project.shared(77)!
	assert project.is_shared() && project.remote_id().value == 77
	project.unshare()!
	assert !project.is_shared()
	mut pending := project.handle_language_server_prompt_request(pc.some_number(0), 'Continue?', [
		'No',
		'Yes',
	], 'test')!
	answer := pending.finish()!
	assert answer.present && answer.value == 1
	project.release()
}

fn check_downloads(host &pc.Host) ! {
	mut project := pc.Project.remote(host.clone(), pc.ProjectOptions{ handles: [pc.ServiceHandle{ service: .remote, native: host.native(50) }], remote_options: [pc.RemoteConnection{ kind: .ssh, identity: 'test' }] })!
	assert project.is_via_remote_server() && project.supports_terminal()
	project.download_file(7, 'empty', '/out/empty')!
	project.handle_create_file_for_peer(&pc.FileMessage{ kind: .state, file_present: true, worktree_id: 7, path: 'empty', file_id: 100, content_size: 0 })!
	assert writes.len == 1 && writes[0].path == '/out/empty' && writes[0].data.len == 0
	project.download_file(7, 'full', '/out/full')!
	project.handle_create_file_for_peer(&pc.FileMessage{ kind: .state, file_present: true, worktree_id: 7, path: 'full', file_id: 101, content_size: 5 })!
	project.handle_create_file_for_peer(&pc.FileMessage{ kind: .chunk, file_id: 101, bytes: [
		u8(1),
		2,
	] })!
	assert writes.len == 1
	project.handle_create_file_for_peer(&pc.FileMessage{ kind: .chunk, file_id: 999, bytes: [u8(9)] })!
	assert writes.len == 1
	project.handle_create_file_for_peer(&pc.FileMessage{ kind: .chunk, file_id: 101, bytes: [
		u8(3),
		4,
		5,
	] })!
	assert writes.len == 2 && writes[1].data == [u8(1), 2, 3, 4, 5]
	project.handle_create_file_for_peer(&pc.FileMessage{ kind: .chunk, file_id: 101, bytes: [u8(6)] })!
	assert writes.len == 2
	// Scope exit must invoke Project.release and destroy every store lease.
}

fn lifecycle_scope() {
	host := pc.new_host(1, pc.NativeApi{ call: native_call, release: released_native, close: closed_host })
	check_ownership(&host)
	check_values()
	check_project(&host) or { panic(err) }
	check_downloads(&host) or { panic(err) }
	second_host := pc.new_host(2, pc.NativeApi{ close: closed_host })
	first_id := host.next_file_id()
	second_id := second_host.next_file_id()
	assert second_id == first_id + 1
	missing := pc.new_host(3, pc.NativeApi{ close: closed_host })
	missing.request(pc.NativeRequest{ service: .buffer, op: .open_buffer }) or {
		assert err.msg().contains('missing buffer.open_buffer')
		return
	}
	panic('missing dependency returned fabricated success')
}

fn main() {
	lifecycle_scope()
	assert closed[1] == 1 && closed[2] == 1 && closed[3] == 1, 'host close counts: ${closed}; released: ${released}; last lease: ${lease_id}'
	for id in [u64(10), 20, 30, 40, 50] {
		assert released[id] == 1
	}
	for id in u64(1001) .. lease_id + 1 {
		assert released[id] == 1, 'native lease ${id} was not released exactly once: ${released[id]}'
	}
	mut shutdown_count := 0
	for call in calls { if call == 'shutdown_processes' { shutdown_count++ } }
	assert shutdown_count == 1
	println('projectcore: ownership, all lease/Host finalizers, Project Drop, ProjectItem, paths, state transitions, prompts, shared file IDs and transfer cleanup passed')
}
