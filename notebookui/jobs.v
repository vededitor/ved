// SPDX-License-Identifier: GPL-3.0-or-later
module notebookui

pub enum JobKind {
	notebook_language
	refresh_language
	launch_kernel
	save
	reload
}

pub struct Job {
	view          ?WeakNotebookEditor
	languages     ?Handle
	task          ?Handle
	project       ?Handle
	notebook      ?NotebookData
	language_task ?Handle
pub:
	kind          JobKind
	host          Host
	language_name OptionalText
	path          ProjectPath
	destination   SaveDestination
mut:
	started bool
}

fn (job &Job) upgrade() ?NotebookEditor {
	if view := job.view { return view.upgrade() }
	return none
}

fn (job &Job) languages_clone() !Handle {
	if value := job.languages { return value.clone() }
	return error('notebookui: task has no language registry')
}

fn (job &Job) task_clone() !Handle {
	if value := job.task { return value.clone() }
	return error('notebookui: task has no pending native kernel')
}

fn (job &Job) project_clone() !Handle {
	if value := job.project { return value.clone() }
	return error('notebookui: task has no project')
}

fn (job &Job) notebook_clone() !NotebookData {
	if value := job.notebook { return value.clone() }
	return error('notebookui: task has no notebook snapshot')
}

fn (job &Job) language_task_clone() !Handle {
	if value := job.language_task { return value.clone() }
	return error('notebookui: task has no shared language future')
}

pub fn (item &NotebookItem) notebook_language(host Host) Job {
	return Job{ kind: .notebook_language, host: host, languages: item.inner.get().languages.clone(), language_name: item.language_name() }
}

fn (job &Job) resolve_language() !OptionalHandle {
	if job.language_name.found {
		languages := job.languages_clone()!
		defer { drop_owned(languages) }
		if language := job.host.language_for_name(job.host.resource.get(), &languages, &job.language_name.text) {
			return optional_handle(language)
		}
	}
	return optional_handle(none)
}

pub fn (mut job Job) run() !OptionalHandle {
	assert !job.started, 'Notebook tasks can only be polled to completion once'
	job.started = true
	match job.kind {
		.notebook_language { return job.resolve_language() }
		.refresh_language {
			language := job.resolve_language()!
			if editor := job.upgrade() {
				defer { drop_owned(editor) }
				cells := editor.cells()
				defer { drop_owned(cells) }
				for index in 0 .. cells.len {
					if cells[index].kind == .code {
						job.host.emit(Command{ action: .set_cell_language, target: cells[index].entity.clone(), language: language.get_clone() })!
					}
				}
			}
			return language
		}
		.launch_kernel {
			task := job.task_clone()!
			defer { drop_owned(task) }
			if kernel := job.host.await_kernel(job.host.resource.get(), &task) {
				defer { drop_owned(kernel) }
				if editor := job.upgrade() {
					defer { drop_owned(editor) }
					editor.set_kernel(Kernel{ kind: .running, running: kernel.clone() })
					editor.notify()!
				}
			} else {
				message := err.msg()
				job.host.report('Kernel failed to start: ${message}')
				if editor := job.upgrade() {
					defer { drop_owned(editor) }
					editor.kernel_errored(message.clone())!
				}
			}
		}
		.save { job.run_save()! }
		.reload { job.run_reload()! }
	}
	return optional_handle(none)
}

pub fn (editor &NotebookEditor) save_impl(destination SaveDestination, project Handle) !Handle {
	notebook := editor.to_notebook()!
	item := editor.notebook_item()
	defer { drop_owned(item) }
	path := item.path()
	// Preserve the source's eager saved state even when serialization or I/O fails.
	editor.mark_as_saved()!
	host := editor.host()
	return host.schedule(host.resource.get(), Job{ kind: .save, view: editor.downgrade(), host: host.clone(), project: project, notebook: notebook, path: path, destination: destination })
}

fn (job &Job) run_save() ! {
	notebook := job.notebook_clone()!
	json := job.host.serialize_notebook(job.host.resource.get(), &notebook, true) or { return error('Failed to serialize notebook: ${err.msg()}') }
	project := job.project_clone()!
	defer { drop_owned(project) }
	buffer := job.host.open_buffer(job.host.resource.get(), &project, &job.path)!
	defer { drop_owned(buffer) }
	job.host.emit(Command{ action: .set_buffer_text, target: buffer.clone(), text: json })!
	if !job.destination.new_path {
		job.host.emit(Command{ action: .save_buffer, target: buffer.clone(), secondary: project.clone() })!
	} else {
		job.host.emit(Command{ action: .save_buffer_as, target: buffer.clone(), secondary: project.clone(), path: job.destination.path.clone() })!
		// The buffer now lives at the new path, so the notebook must follow it.
		entry := job.host.entry_id(job.host.resource.get(), &project, &job.destination.path)!
		editor := job.upgrade() or { return error('notebookui: editor was dropped while saving to a new path') }
		defer { drop_owned(editor) }
		item := editor.notebook_item()
		defer { drop_owned(item) }
		item.set_path(job.destination.path.clone(), entry.value)
	}
}

pub fn (editor &NotebookEditor) reload(project Handle) !Handle {
	// The Rust argument is unused: the closure opens through this.project.
	drop_owned(project)
	item := editor.notebook_item()
	defer { drop_owned(item) }
	host := editor.host()
	return host.schedule(host.resource.get(), Job{ kind: .reload, view: editor.downgrade(), host: host.clone(), path: item.path(), languages: editor.inner.get().languages.clone(), language_task: editor.language_task() })
}

fn (job &Job) run_reload() ! {
	editor := job.upgrade() or { return error('notebookui: editor was dropped before reload') }
	project := editor.project().clone()
	defer { drop_owned(project) }
	drop_owned(editor)
	buffer := job.host.open_buffer(job.host.resource.get(), &project, &job.path)!
	defer { drop_owned(buffer) }
	text := job.host.buffer_text(job.host.resource.get(), &buffer)!
	repaired_json := ensure_cell_ids(&job.host, &text)!
	parsed := job.host.parse_notebook(job.host.resource.get(), &repaired_json) or { return error('Failed to parse notebook: ${err.msg()}') }
	notebook := upgrade_notebook(parsed, &job.host)!
	view := job.upgrade() or { return error('notebookui: editor was dropped during reload') }
	defer { drop_owned(view) }
	languages := job.languages_clone()!
	defer { drop_owned(languages) }
	language_task := job.language_task_clone()!
	defer { drop_owned(language_task) }
	mut order := []string{cap: notebook.cells.len}
	mut cells := map[string]Cell{}
	for index in 0 .. notebook.cells.len {
		id := notebook.cells[index].id.clone()
		order << id.clone()
		loaded := job.host.make_cell(LoadCell{ cell: notebook.cells[index].clone(), languages: languages.clone(), language_task: language_task.clone() })!
		cells[id] = loaded
	}
	list := job.host.new_list(job.host.resource.get(), uint(order.len), 1000.0)!
	mut core := unsafe { view.inner.get() }
	core.gate.mutex.lock()
	core.state.order = order.clone()
	core.state.original_order = order.clone()
	core.state.cells = cells
	core.state.list = list
	core.gate.mutex.unlock()
	view.notify()!
}

pub struct OpenJob {
pub:
	project   Handle
	languages Handle
	path      ProjectPath
	host      Host
mut:
	started bool
}

pub fn try_open(project &Handle, path &ProjectPath, host &Host) !OptionalHandle {
	info := host.project_info(host.resource.get(), project)!
	defer { drop_owned(info) }
	// Single-file worktrees have an empty relative path; fall back to the absolute path.
	absolute := host.absolute_path(host.resource.get(), project, path)!
	relative_extension := host.path_extension(host.resource.get(), &path.path)!
	mut is_notebook := relative_extension == notebook_extension
	if !is_notebook && absolute.found {
		absolute_extension := host.path_extension(host.resource.get(), &absolute.text)!
		is_notebook = is_notebook || absolute_extension == notebook_extension
	}
	if !is_notebook { return optional_handle(none) }
	task := host.schedule_open(host.resource.get(), OpenJob{ project: project.clone(), languages: info.languages.clone(), path: path.clone(), host: host.clone() })!
	return optional_handle(task)
}

fn unicode_blank(text &string) bool {
	for point in text.runes() {
		if !(point >= 0x09 && point <= 0x0d) && point !in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2000,
			0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028,
			0x2029, 0x202f, 0x205f, 0x3000] {
			return false
		}
	}
	return true
}

pub fn (mut job OpenJob) run() !NotebookItem {
	assert !job.started, 'Notebook opening task can only complete once'
	job.started = true
	// TODO: watch for changes to the file.
	buffer := job.host.open_buffer(job.host.resource.get(), &job.project, &job.path)!
	defer { drop_owned(buffer) }
	text := job.host.buffer_text(job.host.resource.get(), &buffer)!
	mut notebook := NotebookData{}
	if !unicode_blank(&text) {
		parsed := job.host.parse_notebook(job.host.resource.get(), &text) or {
			// Pre-process to ensure IDs exist, only after the original parser fails.
			repaired := ensure_cell_ids(&job.host, &text)!
			job.host.parse_notebook(job.host.resource.get(), &repaired)!
		}
		notebook = upgrade_notebook(parsed, &job.host)!
	}
	entry := job.host.entry_id(job.host.resource.get(), &job.project, &job.path)!
	id := entry.value or { return error('Entry not found') }
	entity := job.host.create_entity(job.host.resource.get(), .notebook)!
	return new_notebook_item(job.path.clone(), job.languages.clone(), notebook, id, entity)
}

pub fn ensure_cell_ids(host &Host, text &string) !string {
	json := host.parse_json(host.resource.get(), text)!
	defer { drop_owned(json) }
	cells := host.json_cells(host.resource.get(), &json)!
	defer { drop_owned(cells) }
	for index in 0 .. cells.len {
		if !host.json_has_id(host.resource.get(), &cells[index])! {
			id := host.uuid(host.resource.get())!
			host.json_set_id(host.resource.get(), &cells[index], &id)!
		}
	}
	return host.serialize_json(host.resource.get(), &json)
}

pub fn upgrade_notebook(parsed ParsedNotebook, host &Host) !NotebookData {
	match parsed.kind {
		.v4 { return parsed.notebook.clone() }
		.v4_quirks {
			host.report('Repairing notebook cell IDs: ${parsed.quirks}')
			return host.upgrade_format(host.resource.get(), &parsed)
		}
		.legacy, .v3 { return host.upgrade_format(host.resource.get(), &parsed) }
		.unsupported { return error('Unsupported notebook format') }
	}
}
