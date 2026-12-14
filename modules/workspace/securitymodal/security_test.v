module securitymodal

import sync.arc
import modules.foundation.utilpaths

fn checked_scope(typed string, project string, home ?string, style utilpaths.PathStyle) !string {
	return validate_trust_scope(&typed, &project, home, style)!
}

fn test_trust_scope_unix_and_unicode_validation() {
	assert checked_scope('/Users/me/dev', '/Users/me/dev/wt/t1', none, .unix) or { panic(err) } == '/Users/me/dev'
	assert checked_scope('/Users/me/dev/wt/t1', '/Users/me/dev/wt/t1', none, .unix) or { panic(err) } == '/Users/me/dev/wt/t1'
	for value in ['', '  ', 'relative/path', '/Users/other', '/Users/me/dev/wt/t1/sub'] {
		if _ := checked_scope(value.clone(), '/Users/me/dev/wt/t1', none, .unix) {
			assert false
		}
	}
	assert checked_scope('　~/dev/wt ', '/Users/me/dev/wt/t1', '/Users/me', .unix) or { panic(err) } == '/Users/me/dev/wt'
	expanded_home := checked_scope('~', '/Users/me/dev', '/Users/me', .unix) or { panic(err) }
	home_path := utilpaths.path(expanded_home, .unix)
	expected_home := utilpaths.path('/Users/me', .unix)
	assert utilpaths.path_equal(&home_path, &expected_home)
	if _ := checked_scope('~', '/Users/me', none, .unix) {
		assert false
	}
}

fn test_windows_scope_component_and_root_rules() {
	for value in [r'C:\Users\me\dev\wt', r'c:\Users\me\dev\wt', r'C:\Users\me\dev\wt\t1'] {
		assert checked_scope(value.clone(), r'C:\Users\me\dev\wt\t1', none, .windows) or { panic(err) } == value
	}
	for value in [r'C:\Users\other', r'dev\wt', r'C:\Users\me\dev\wt\t1\sub', r'\\server'] {
		if _ := checked_scope(value.clone(), r'C:\Users\me\dev\wt\t1', none, .windows) {
			assert false
		}
	}
	for value in [r'~/C:\', r'~\C:\Users\me\dev', r'~C:\Users\me\dev'] {
		if _ := checked_scope(value.clone(), r'C:\Users\me\dev\project', r'C:\Users\me', .windows) {
			assert false
		}
	}
	assert checked_scope('~/dev', r'C:\Users\me\dev\project', r'C:\Users\me', .windows) or { panic(err) } == r'C:\Users\me\dev'
	if _ := checked_scope(r'C:\Users\me\dev\wt', r'C:\Users\me\dev\wt2', none, .windows) {
		assert false
	}
}

fn test_remote_host_labels_and_avatar_independent_users() {
	assert remote_host_label(&RemoteHost{ host: 'server', user: 'user', port: u16(2222) }) == 'user@server:2222'
	assert remote_host_label(&RemoteHost{ host: '::1', port: u16(2222) }) == '[::1]:2222'
	assert remote_host_label(&RemoteHost{ host: '::1' }) == '::1'
	assert remote_host_label(&RemoteHost{ kind: .wsl, host: 'Ubuntu', user: 'me' }) == 'me@Ubuntu'
	assert remote_host_label(&RemoteHost{ kind: .docker, host: 'container', user: 'root' }) == 'root@container'
	assert remote_host_label(&RemoteHost{ kind: .mock, mock_id: 4 }) == 'mock-4'
}

fn new_test_modal(store &arc.Arc[WorktreeStore], lease &arc.Arc[TaskLease], mut runtime Runtime) SecurityModal {
	return new_modal(store.downgrade(), none, lease.clone(), arc.new(ModalToken{ id: 10 }), arc.new(FocusToken{ id: 20 }), mut runtime)
}

fn test_single_project_render_and_trust_dispatch() {
	store := arc.new(WorktreeStore{ id: 1, style: .unix })
	lease := arc.new(TaskLease{})
	path := arc.new(SharedPath{ text: '/home/me/dev/project' })
	mut runtime := Runtime{ worktrees: [Worktree{ id: 5, store_id: 1, abs_path: path.clone(), restricted: true }] }
	mut modal := new_test_modal(&store, &lease, mut runtime)
	assert modal.trust_path_text == '/home/me/dev'
	assert modal.trust_path_read_only
	assert !modal.on_before_dismiss(mut runtime)
	view := modal.render(mut runtime)
	assert view.header == 'Unrecognized Project' && view.trust_row == .editable
	assert view.buttons.len == 2 && view.buttons[1].filled
	assert view.dispatch(.toggle_parents, true, mut modal, mut runtime)
	assert !modal.trust_path_read_only
	modal.trust_path_text = '/home/me'
	assert view.dispatch(.confirm, false, mut modal, mut runtime)
	assert runtime.trust_requests.len == 1
	assert runtime.trust_requests[0].worktrees == [u64(5)]
	assert runtime.trust_requests[0].absolute_paths == ['/home/me']
	assert modal.on_before_dismiss(mut runtime)
	assert runtime.telemetry.last() == 'Trust and Continue|Worktree Trust Modal'
	assert store.strong_count() == 1
	assert path.strong_count() == 3
}

fn test_invalid_scope_and_restriction_dismissal() {
	store := arc.new(WorktreeStore{ id: 1, style: .unix })
	lease := arc.new(TaskLease{})
	mut runtime := Runtime{ worktrees: [Worktree{ id: 2, store_id: 1, abs_path: arc.new(SharedPath{ text: '/work/project' }), restricted: true }] }
	mut modal := new_test_modal(&store, &lease, mut runtime)
	view := modal.render(mut runtime)
	assert view.dispatch(.toggle_parents, true, mut modal, mut runtime)
	modal.trust_path_text = '/different'
	modal.trust_and_dismiss(mut runtime)
	assert has_input_error(&modal) && runtime.dismissed.len == 0
	assert view.dispatch(.toggle_parents, false, mut modal, mut runtime)
	assert !has_input_error(&modal)
	modal.stay_restricted_and_dismiss(mut runtime)
	assert modal.on_before_dismiss(mut runtime)
	assert runtime.restriction_requests.len == 1
	assert runtime.restriction_requests[0].paths[0].get().text == '/work/project'
	modal.dismiss_inherited_restriction(mut runtime)
	before := runtime.telemetry.len
	assert modal.on_before_dismiss(mut runtime)
	assert runtime.telemetry.len == before
}

fn test_refresh_multiple_projects_files_and_home_completion() {
	store := arc.new(WorktreeStore{ id: 1, style: .unix })
	lease := arc.new(TaskLease{})
	mut runtime := Runtime{
		worktrees: [
			Worktree{ id: 1, store_id: 1, abs_path: arc.new(SharedPath{ text: '/home/a/first' }), restricted: true },
			Worktree{ id: 2, store_id: 1, abs_path: arc.new(SharedPath{ text: '/home/a/second' }), restricted: true },
			Worktree{ id: 3, store_id: 1, abs_path: arc.new(SharedPath{ text: '/home/file' }), is_file: true, restricted: true },
		]
	}
	mut modal := new_test_modal(&store, &lease, mut runtime)
	assert modal.single_trustable_path() == none
	view := modal.render(mut runtime)
	assert view.header == 'Unrecognized Projects (3)' && view.trust_row == .static_
	modal.trust_parents = true
	before := runtime.notifications
	modal.refresh_restricted_paths(mut runtime)
	assert modal.trust_parents && runtime.notifications == before
	task := modal.home_completion()
	assert lease.strong_count() == 3
	assert task.complete('/home', mut modal, mut runtime)
	assert lease.strong_count() == 2
	short := '/home/a'
	assert modal.shorten_path(&short, .unix) == '~/a'
	modal.trust_and_dismiss(mut runtime)
	assert runtime.trust_requests[0].absolute_paths == ['/home/a']
	assert runtime.trust_requests[0].worktrees.len == 3
	runtime.trusted_worktrees_available = false
	modal.refresh_restricted_paths(mut runtime)
	assert modal.restricted_paths.len == 0
	empty := modal.render(mut runtime)
	assert empty.empty
	assert store.strong_count() == 1
}

fn expired_view(store &arc.Arc[WorktreeStore], lease &arc.Arc[TaskLease], mut runtime Runtime) RenderedModal {
	mut modal := new_test_modal(store, lease, mut runtime)
	return modal.render(mut runtime)
}

fn test_callback_weak_expiry_and_unavailable_store() {
	store := arc.new(WorktreeStore{ id: 1, style: .unix })
	lease := arc.new(TaskLease{})
	mut runtime := Runtime{}
	view := expired_view(&store, &lease, mut runtime)
	assert view.owner.upgrade() == none
	assert lease.strong_count() == 1
	mut other := new_test_modal(&store, &lease, mut runtime)
	assert !view.dispatch(.confirm, false, mut other, mut runtime)
	assert store.strong_count() == 1
}

fn has_input_error(modal &SecurityModal) bool { return modal.trust_path_error != none }
