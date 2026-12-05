module replcell

import sync.arc

fn async_registry() arc.Arc[LanguageRegistry] { return arc.new(LanguageRegistry{ id: 17 }) }

fn test_registry_change_stream_drains_and_cancels_its_subscription() {
	languages := async_registry()
	source := 'injections'.to_owned()
	mut buffer, mut task := new_cell_buffer(&source, languages.clone())
	assert languages.get().subscriber_count() == 1
	languages.get().publish_change()
	assert task.poll()
	assert buffer.get().reparse_count() == 0
	buffer.get().set_unknown_injections(true)
	languages.get().publish_change()
	languages.get().publish_change()
	assert task.poll()
	assert buffer.get().reparse_count() == 2
	buffer.drop()
	languages.get().publish_change()
	assert !task.poll()
	assert languages.get().subscriber_count() == 0
}

fn test_registry_closed_stream_terminates_and_releases_subscription() {
	languages := async_registry()
	source := 'code'.to_owned()
	buffer, mut task := new_cell_buffer(&source, languages.clone())
	buffer.get().set_unknown_injections(true)
	languages.get().publish_change()
	languages.get().close_changes()
	assert !task.poll()
	assert buffer.get().reparse_count() == 1
	assert languages.get().subscriber_count() == 0
}

fn test_code_language_task_retains_shared_future_and_applies_completion() {
	languages := async_registry()
	mut pending := new_language_task()
	mut cell := new_code_cell(CellSource{}, 'async-code'.to_owned(), map[string]string{}, 'x'.to_owned(), languages.clone(), pending.clone())
	assert cell.editor().strong_count() == 2
	assert pending.future.strong_count() == 2
	assert cell.editor().get().language_name() == ''
	cell.poll_tasks()
	assert cell.editor().strong_count() == 2
	language := arc.new(Language{ name: 'Python' })
	pending.complete(&language)
	cell.poll_tasks()
	assert cell.editor().get().language_name() == 'Python'
	assert cell.editor().strong_count() == 1
	assert pending.future.strong_count() == 1
	assert language.strong_count() == 3
	pending.drop()
	assert language.strong_count() == 2
	cell.drop()
	assert language.strong_count() == 1
	assert languages.get().subscriber_count() == 0
}

fn pending_code_weak(languages &arc.Arc[LanguageRegistry], task SharedLanguageTask) arc.Weak[Editor] {
	cell := new_code_cell(CellSource{}, 'cancel-code'.to_owned(), map[string]string{}, 'x'.to_owned(), languages.clone(), task)
	return cell.editor().downgrade()
}

fn test_dropping_code_cancels_pending_language_and_weak_reparse_capture() {
	languages := async_registry()
	pending := new_language_task()
	weak := pending_code_weak(&languages, pending.clone())
	if _ := weak.upgrade() {
		assert false, 'canceled code task retained its buffer'
	}
	assert pending.future.strong_count() == 1
	assert languages.get().subscriber_count() == 0
}

fn test_code_set_language_consumes_the_optional_owner_and_releases_on_none() {
	mut cell := new_code_cell(CellSource{}, 'move-language'.to_owned(), map[string]string{}, 'x'.to_owned(), async_registry(), ready_language_task(none))
	language := arc.new(Language{ name: 'V' })
	weak := language.downgrade()
	cell.set_language([language])
	assert cell.editor().get().language_name() == 'V'
	mut retained := weak.upgrade() or { panic('language was not moved into buffer') }
	assert retained.strong_count() == 2
	retained.drop()
	cell.set_language([]arc.Arc[Language]{})
	assert cell.editor().get().language_name() == ''
	if _ := weak.upgrade() {
		assert false, 'clearing language did not release the moved owner'
	}
}

fn pending_markdown_weak(languages &arc.Arc[LanguageRegistry], mut app App) arc.Weak[Editor] {
	cell := new_markdown_cell('detached'.to_owned(), map[string]string{}, '# Markdown'.to_owned(), languages.clone(), mut app)
	return cell.editor().downgrade()
}

fn editor_alive(weak &arc.Weak[Editor]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn test_detached_markdown_task_retains_buffer_until_completion_and_releases_it() {
	languages := async_registry()
	mut app := App{}
	weak := pending_markdown_weak(&languages, mut app)
	assert app.language_tasks.len == 1
	assert editor_alive(&weak)
	assert languages.get().subscriber_count() == 0
	assert app.poll_tasks() == 0
	language := arc.new(Language{ name: 'Markdown' })
	name := 'Markdown'.to_owned()
	languages.get().resolve_language(&name, &language)
	assert app.poll_tasks() == 1
	assert app.language_tasks.len == 0
	assert !editor_alive(&weak)
	assert language.strong_count() == 1
}

fn test_executor_drop_cancels_detached_task_and_editor_subscription_tracks_blur() {
	languages := async_registry()
	mut app := App{}
	mut cell := new_markdown_cell('blurred'.to_owned(), map[string]string{}, ''.to_owned(), languages.clone(), mut app)
	assert cell.is_editing()
	cell.editor().get().blur()
	cell.editor().get().blur()
	cell.poll_tasks(mut app)
	assert !cell.is_editing()
	assert app.events.map(it.kind) == ['markdown-finished-editing', 'notify']
	weak := cell.editor().downgrade()
	cell.drop()
	assert editor_alive(&weak)
	app.drop()
	assert !editor_alive(&weak)
	assert languages.get().subscriber_count() == 0
}

fn test_markdown_language_failure_logs_once_and_preserves_existing_language() {
	languages := async_registry()
	mut app := App{}
	cell := new_markdown_cell('failure'.to_owned(), map[string]string{}, 'source'.to_owned(), languages.clone(), mut app)
	language := arc.new(Language{ name: 'Existing' })
	cell.editor().get().set_language(&language)
	name := 'Markdown'.to_owned()
	message := 'language unavailable'.to_owned()
	languages.get().reject_language(&name, &message)
	assert app.poll_tasks() == 1
	assert cell.editor().get().language_name() == 'Existing'
	assert app.events.len == 1
	assert app.events[0].kind == 'language-load-error'
	assert app.events[0].id == 'language unavailable'
	assert app.poll_tasks() == 0
}
