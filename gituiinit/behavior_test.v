module gituiinit

struct TestHost {
mut:
	next_id   u64 = 100
	requests  []Request
	fail_show bool
}

fn (mut host TestHost) invoke(request Request) !Reply {
	op := request.operation
	text := request.text.clone()
	host.requests << request
	if op == .new_editor || op == .subscribe_editor {
		host.next_id++
		return Reply{ handles: [resource(host.next_id)] }
	}
	if op == .normalize_branch { return Reply{ text: text.trim_space().replace(' ', '-') } }
	if op == .show_commit {
		if host.fail_show { return error('unknown reference') }
		return Reply{ details: [CommitDetails{ sha: 'abcdef1234567890abcdef1234567890abcdef12', message: 'subject\nbody', author_name: 'Ada' }] }
	}
	return Reply{}
}

fn fixture_workspace(read_only bool, via_collab bool) Workspace {
	return Workspace{ identity: resource(1), read_only: read_only, via_collab: via_collab, panels: [resource(2)], repositories: [Repository{ identity: resource(3), branches: [Branch{ name: 'main' }], head_commit: 'abcdef1234567890abcdef1234567890abcdef12', entries: [
		GitStatusEntry{ repo_path: 'a.v', project_path: '/work/a.v', status: .modified },
		GitStatusEntry{ repo_path: 'b.v', project_path: '/work/b.v', status: .added },
	] }], active_repository: 0, active_path: '/work/a.v' }
}

fn test_registration_read_only_collab_and_remote_flags() {
	mut app := App{}
	init(mut app)
	assert app.registrations.len == 7
	readonly := fixture_workspace(true, false)
	assert observe_workspace(&readonly, mut app).len == 4
	collab := fixture_workspace(false, true)
	collab_actions := observe_workspace(&collab, mut app)
	assert Action.fetch !in collab_actions
	assert Action.stash_all in collab_actions
	workspace := fixture_workspace(false, false)
	assert Action.fetch in observe_workspace(&workspace, mut app)
	mut host := TestHost{}
	dispatch_panel_action(&workspace, .force_push, '', mut host) or { panic(err) }
	assert host.requests[0].flag
	assert !host.requests[0].flag2
	dispatch_panel_action(&workspace, .push_to, '', mut host) or { panic(err) }
	assert !host.requests[1].flag
	assert host.requests[1].flag2
}

fn test_diff_paths_and_branch_clipboard() {
	workspace := fixture_workspace(false, false)
	entry := file_diff_entry(&workspace) or { panic('missing diff entry') }
	assert entry.entry.repo_path == 'a.v'
	mut host := TestHost{}
	open_modified_files(&workspace, mut host) or { panic(err) }
	assert host.requests.len == 1
	assert host.requests[0].text == '/work/a.v'
	copy_branch_name(&workspace, mut host) or { panic(err) }
	assert host.requests[1].operation == .clipboard
	assert host.requests[1].text == 'main'
}

fn test_modals_defer_rename_tag_and_commit_navigation() {
	workspace := fixture_workspace(false, false)
	mut host := TestHost{}
	mut cx := Context{}
	mut rename := new_rename_branch_modal('main', resource(3), mut host) or { panic(err) }
	rename.text = 'new branch'
	rename.confirm(mut cx, mut host) or { panic(err) }
	assert cx.tasks.len == 1
	assert cx.tasks[0].text == 'main'
	assert cx.tasks[0].other == 'new-branch'
	cx.tasks[0].run(mut host) or { panic(err) }
	mut tag := new_create_tag_modal('abcdef1234567890abcdef1234567890abcdef12', true, resource(3), workspace.identity.downgrade(), mut host) or { panic(err) }
	tag.text = '  v1.0  '
	tag.confirm(mut cx)
	assert cx.tasks[1].text == 'v1.0'
	cx.tasks[1].run(mut host) or { panic(err) }
	assert host.requests.last().operation == .show_toast
	assert host.requests.last().text.contains('abcdef1 (HEAD)')
	mut picker := new_ref_picker_modal(resource(3), workspace.identity.clone(), mut host) or { panic(err) }
	picker.text = ' HEAD '
	picker.lookup_commit_details(mut cx)
	picker.poll_lookup(299, mut cx, mut host)
	assert picker.commit_details.len == 0
	picker.poll_lookup(300, mut cx, mut host)
	assert picker.commit_details.len == 1
	picker.confirm(mut cx)
	cx.tasks[2].run(mut host) or { panic(err) }
	assert host.requests.last().operation == .open_commit
}

fn test_commit_lookup_failure_and_modal_render() {
	mut host := TestHost{}
	mut cx := Context{}
	mut picker := new_ref_picker_modal(resource(3), resource(1), mut host) or { panic(err) }
	picker.text = 'invalid'
	host.fail_show = true
	picker.lookup_commit_details(mut cx)
	picker.poll_lookup(300, mut cx, mut host)
	assert picker.commit_details.len == 0
	picker.confirm(mut cx)
	cx.tasks[0].run(mut host) or { panic(err) }
	assert host.requests.last().text == 'View commit failed'
	view := picker.render(mut host) or { panic(err) }
	assert view.id == 'RefPickerModal'
}

fn test_remote_button_all_branch_states_and_status_glyphs() {
	assert render_remote_button('id', &Branch{ upstream: .tracked }, none, false, none, false) == none
	fetch := render_remote_button('id', &Branch{ upstream: .tracked }, none, true, RemoteOperationKind.fetch, false) or { panic('missing fetch') }
	assert fetch.children[0].disabled
	assert fetch.children[0].tooltip == 'Fetch in Progress…'
	push := render_remote_button('id', &Branch{ upstream: .tracked, ahead: 3 }, none, false, none, false) or { panic('missing push') }
	assert push.children[0].actions == [Action.push]
	pull := render_remote_button('id', &Branch{ upstream: .tracked, ahead: 3, behind: 2 }, none, false, none, false) or { panic('missing pull') }
	assert pull.children[0].actions == [Action.pull]
	assert render_republish_button(none, 'id', none, false).children[0].command == 'git push --set-upstream'
	assert new_git_status_icon(.conflicted).render().icon == 'Warning'
	assert new_git_status_icon(.deleted).render().icon == 'SquareMinus'
	assert git_status_icon_preview().children[0].children.len == 4
}
