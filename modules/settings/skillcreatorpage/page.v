// SPDX-License-Identifier: GPL-3.0-or-later
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

/// Where a skill created with this settings file selected is written.
pub fn location_for_settings_file(settings_window &api.Handle, remote_project []api.Handle, mut host PageHost) SkillLocation {
	snapshot := host.settings_snapshot(settings_window)
	defer { drop_owned(snapshot) }
	if snapshot.project_file {
		projects := host.all_projects(snapshot.original_window.clone())
		mut selected_projects := []api.Handle{}
		mut selected_worktrees := []api.Handle{}
		for i in 0 .. projects.len {
			if worktree := host.worktree_for_id(&projects[i], snapshot.worktree_id) {
				selected_projects << projects[i].clone()
				selected_worktrees << worktree
				break
			}
		}
		drop_owned(projects)
		if selected_projects.len > 0 {
			drop_owned(remote_project)
			return SkillLocation{ kind: .project, projects: selected_projects, worktrees: selected_worktrees }
		}
	}
	if remote_project.len > 0 {
		return SkillLocation{ kind: .remote_global, projects: remote_project }
	}
	return SkillLocation{ kind: .local }
}

pub fn skill_url_from_clipboard(mut host PageHost, mut imports ImportHost) ?string {
	text := host.clipboard_text() or { return none }
	trimmed := text.trim(skill_whitespace)
	if is_supported_skill_url(&trimmed, mut imports) { return trimmed }
	return none
}

/// Renders the skill creator sub-page pushed by
/// [`SettingsWindow::open_skill_creator_sub_page`].
pub fn render_skill_creator_page(settings_window &api.Handle, mut host PageHost) Element {
	page := host.creator_page(settings_window) or { return Element{ kind: .empty } }
	return Element{ kind: .entity, entities: [page] }
}

pub fn new_skill_creator_page(settings_window api.WeakHandle, mut host PageHost) SkillCreatorPage {
	fs := host.app_fs()
	languages := host.app_languages()
	http := host.http_client()
	focus := host.new_focus_handle()
	url_editor := host.new_input(InputOptions{ placeholder: 'https://github.com/owner/repo/blob/main/path/to/SKILL.md', tab_index: url_field_tab_index, tab_stop: true })
	name_editor := host.new_input(InputOptions{ placeholder: 'my-new-skill', label: 'Name', tab_index: name_field_tab_index, tab_stop: true })
	// Focus the name field on open.
	name_focus := host.editor_focus(&name_editor)
	host.focus(&name_focus)
	description_editor := host.new_input(InputOptions{ placeholder: 'e.g., Fill the PR description following this template.', label: 'Description', tab_index: description_field_tab_index, tab_stop: true })
	buffer := host.new_local_buffer(''.to_owned(), languages.clone())
	body_editor := host.new_body_editor(buffer, BodyEditorOptions{ placeholder: 'Add skill content…', soft_wrap_editor_width: true, show_gutter: false, show_wrap_guides: false, show_indent_guides: false, modal_editing: true, current_line_highlight_none: true })
	markdown := host.begin_language_for_name(languages, 'Markdown'.to_owned())
	host.detach_markdown(MarkdownTask{ editor: body_editor.downgrade(), jobs: [markdown] })
	url_input := host.input_editor(&url_editor)
	name_input := host.input_editor(&name_editor)
	description_input := host.input_editor(&description_editor)
	subscriptions := [
		host.subscribe_editor(url_input, host.current_page_weak(), .url),
		host.subscribe_editor(name_input, host.current_page_weak(), .name),
		host.subscribe_editor(description_input, host.current_page_weak(), .description),
		host.subscribe_body(&body_editor, host.current_page_weak()),
	]
	wake := host.install_page_wake(host.current_page_weak())
	return SkillCreatorPage{ focus_owner: focus, fs: fs, http_client: http, url_editor: url_editor, name_editor: name_editor, description_editor: description_editor, body_editor: body_editor, settings_window: settings_window, scroll_handle: host.new_scroll_handle(), subscriptions: subscriptions, wake_registration: wake }
}

pub fn (mut task MarkdownTask) poll(mut host PageHost) bool {
	assert !task.done
	mut result := task.jobs[0].poll()
	if result.state == .pending { return false }
	task.done = true
	task.jobs = []
	if result.state == .failed {
		drop_owned(result.take_error())
		return true
	}
	language := result.take()
	body := task.editor.upgrade() or {
		drop_owned(language)
		return true
	}
	buffer := host.editor_buffer(&body)
	if singleton := host.singleton_buffer(&buffer) {
		host.set_buffer_language(singleton, language.clone()) or { drop_owned(err) }
	}
	drop_owned(buffer)
	drop_owned(body)
	drop_owned(language)
	return true
}

pub fn (page &SkillCreatorPage) name_editor_focus_handle(mut host PageHost) api.Handle {
	return host.editor_focus(&page.name_editor)
}

pub fn (mut page SkillCreatorPage) handle_url_input_event(event EditorEvent, mut host PageHost) {
	if event != .buffer_edited { return }
	// Convention from `thread_view::handle_title_editor_event` and
	// `agent_panel::handle_terminal_title_editor_event`: programmatic
	// `set_text` is performed while the editor is unfocused, so the
	// focus check filters synthesized `BufferEdited` events out of
	// the user-edit path without needing a one-shot suppression flag.
	focus := host.editor_focus(&page.url_editor)
	focused := host.is_focused(&focus)
	drop_owned(focus)
	if !focused { return }
	page.save_error = none
	page.schedule_url_import(mut host)
}

pub fn (mut page SkillCreatorPage) handle_name_input_event(event EditorEvent, mut host PageHost) {
	if event == .buffer_edited {
		page.recompute_name_error(mut host)
		page.save_error = none
		host.notify()
	}
}

pub fn (mut page SkillCreatorPage) handle_description_input_event(event EditorEvent, mut host PageHost) {
	if event == .buffer_edited {
		page.recompute_description_error(mut host)
		page.save_error = none
		host.notify()
	}
}

pub fn (mut page SkillCreatorPage) handle_body_editor_event(event EditorEvent, mut host PageHost) {
	if event == .buffer_edited {
		page.recompute_body_error(mut host)
		page.save_error = none
		host.notify()
	}
}

pub fn (page &SkillCreatorPage) current_name(mut host PageHost) string {
	return host.editor_text(&page.name_editor)
}

pub fn (page &SkillCreatorPage) current_description(mut host PageHost) string {
	return host.editor_text(&page.description_editor)
}

pub fn (page &SkillCreatorPage) current_body(mut host PageHost) string {
	return host.editor_text(&page.body_editor)
}

pub fn (page &SkillCreatorPage) current_url(mut host PageHost) string {
	return host.editor_text(&page.url_editor)
}

pub fn (mut page SkillCreatorPage) recompute_name_error(mut host PageHost) {
	name := page.current_name(mut host)
	mut validation_error := ?string(none)
	host.validate_name(&name) or {
		failure := api.failure_from(err)
		validation_error = failure.display.clone()
		drop_owned(failure)
	}
	host.set_input_error(&page.name_editor, validation_error)
}

pub fn (mut page SkillCreatorPage) recompute_description_error(mut host PageHost) {
	description := page.current_description(mut host)
	mut validation_error := ?string(none)
	host.validate_description(&description) or {
		failure := api.failure_from(err)
		validation_error = failure.display.clone()
		drop_owned(failure)
	}
	host.set_input_error(&page.description_editor, validation_error)
}

pub fn (mut page SkillCreatorPage) recompute_body_error(mut host PageHost) {
	body := page.current_body(mut host)
	page.body_error = if body.trim(skill_whitespace).len == 0 {
		?string('Body is required.'.to_owned())
	} else {
		?string(none)
	}
}

pub fn (page &SkillCreatorPage) is_valid(mut host PageHost) bool {
	name := page.current_name(mut host)
	host.validate_name(&name) or {
		drop_owned(err)
		return false
	}
	description := page.current_description(mut host)
	host.validate_description(&description) or {
		drop_owned(err)
		return false
	}
	return page.current_body(mut host).trim(skill_whitespace).len > 0
}

pub fn (mut page SkillCreatorPage) apply_open_mode(mode OpenMode, mut host PageHost, mut imports ImportHost) {
	match mode.kind {
		.form {}
		.url { page.open_url_import(mode.initial_url, mut host) }
		.install { page.open_install_review(mode.content, mut host, mut imports) }
	}
}

/// Pre-fill the form with a skill supplied inline (from a share link) so
/// the recipient can review it before saving. Unlike URL import, this
/// doesn't touch the URL editor or perform any network request.
pub fn (mut page SkillCreatorPage) open_install_review(content string, mut host PageHost, mut imports ImportHost) {
	page.debounce_jobs = []
	page.import_tasks = []
	page.url_import_status = UrlImportStatus{}
	url := ''
	imported := parse_imported_skill(&content, &url, mut imports) or {
		failure := api.failure_from(err)
		page.save_error = "Couldn't read shared skill: ${failure.display}"
		drop_owned(failure)
		host.notify()
		return
	}
	page.apply_imported_skill(imported, mut host)
}

pub fn (mut page SkillCreatorPage) open_url_import(initial_url ?string, mut host PageHost) {
	page.save_error = none
	page.debounce_jobs = []
	page.import_tasks = []
	page.url_import_status = UrlImportStatus{}
	text := initial_url or { ''.to_owned() }
	should_fetch := text.len > 0
	needs_set_text := should_fetch || page.current_url(mut host).len > 0
	if !needs_set_text {
		// No text to write and nothing to clear: just move focus.
		focus := host.editor_focus(&page.url_editor)
		host.focus(&focus)
		drop_owned(focus)
		host.notify()
		return
	}
	// Defer so the programmatic `set_text` runs before we move focus
	// to the URL editor. `handle_url_input_event` uses
	// `url_editor.is_focused(window)` to distinguish user edits from
	// programmatic ones, so writing while unfocused is what keeps the
	// synthesized `BufferEdited` from being treated as a user edit.
	host.defer_action(DeferredAction{ kind: .url, page: host.current_page_weak(), editors: [page.url_editor.clone()], text: text, should_fetch: should_fetch })
	host.notify()
}

pub fn (mut page SkillCreatorPage) schedule_url_import(mut host PageHost) {
	page.debounce_jobs = []
	page.import_tasks = []
	url := page.current_url(mut host).trim(skill_whitespace)
	page.url_import_status = UrlImportStatus{}
	if url.len == 0 {
		host.notify()
		return
	}
	page.debounce_jobs << host.begin_timer(url_import_debounce_ms)
	host.schedule_page_poll()
	host.notify()
}

pub fn (mut page SkillCreatorPage) start_url_import(mut host PageHost, mut imports ImportHost) {
	// Cancel any pending debounce so the explicit start supersedes it,
	// instead of racing with a timer that's about to fire.
	page.debounce_jobs = []
	page.import_tasks = []
	url := page.current_url(mut host).trim(skill_whitespace)
	if url.len == 0 {
		page.url_import_status = UrlImportStatus{}
		host.notify()
		return
	}
	github_raw_url(&url, mut imports) or {
		failure := api.failure_from(err)
		page.url_import_status = UrlImportStatus{ kind: .error, error: failure.display.clone() }
		drop_owned(failure)
		host.notify()
		return
	}
	page.url_import_status = UrlImportStatus{ kind: .fetching }
	page.import_tasks << fetch_imported_skill_from_url(page.http_client.clone(), url, mut imports)
	host.schedule_page_poll()
	host.notify()
}

pub fn (mut page SkillCreatorPage) apply_imported_skill(imported ImportedSkill, mut host PageHost) {
	page.url_import_status = UrlImportStatus{}
	page.save_error = none
	host.defer_action(DeferredAction{
		kind:     .imported
		page:     host.current_page_weak()
		editors:  [
			page.name_editor.clone(),
			page.description_editor.clone(),
			page.body_editor.clone(),
		]
		imported: [imported]
	})
}

pub fn (action &DeferredAction) run(mut host PageHost) {
	if action.kind == .url {
		host.set_input_text(&action.editors[0], &action.text)
		focus := host.editor_focus(&action.editors[0])
		host.focus(&focus)
		drop_owned(focus)
		if action.should_fetch {
			host.update_page(&action.page, PageMutation{ kind: .start_url }) or { host.log_error(api.failure_from(err)) }
		}
		return
	}
	imported := &action.imported[0]
	host.set_input_text(&action.editors[0], &imported.name)
	host.set_input_text(&action.editors[1], &imported.description)
	host.set_body_text(&action.editors[2], imported.body.clone())
	host.update_page(&action.page, PageMutation{ kind: .imported_fields, disable_model_invocation: imported.disable_model_invocation }) or { host.log_error(api.failure_from(err)) }
	focus := host.editor_focus(&action.editors[0])
	host.focus(&focus)
	drop_owned(focus)
}

pub fn (mut page SkillCreatorPage) apply_mutation(mutation PageMutation, mut host PageHost, mut imports ImportHost) {
	if mutation.kind == .start_url {
		page.start_url_import(mut host, mut imports)
		return
	}
	page.disable_model_invocation = mutation.disable_model_invocation
	page.url_import_status = UrlImportStatus{}
	page.debounce_jobs = []
	page.import_tasks = []
	page.save_error = none
	page.recompute_name_error(mut host)
	page.recompute_description_error(mut host)
	page.recompute_body_error(mut host)
	host.notify()
}

pub fn (mut page SkillCreatorPage) cancel(mut host PageHost) {
	// Block dismissal while a save is in flight
	if page.saving { return }
	host.emit(.dismissed)
}

pub fn (mut page SkillCreatorPage) toggle_disable_model_invocation(mut host PageHost) {
	page.disable_model_invocation = !page.disable_model_invocation
	host.notify()
}

pub fn (page &'a SkillCreatorPage) native_focus_lease['a]() &'a api.NativeLease {
	return page.focus_owner.lease()
}
