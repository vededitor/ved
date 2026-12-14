// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module dbkvp

import modules.storage.appdatabase
import os

fn test_app_store() {
	db := open(':memory:')!
	store := from_app_db(&db)
	assert store.read_kvp('key-1')!.value == none
	store.write_kvp('key-1', 'one')!
	assert store.read_kvp('key-1')!.value? == 'one'
	store.write_kvp('key-1', 'one-2')!
	store.write_kvp('key-2', 'two')!
	assert store.read_kvp('key-1')!.value? == 'one-2'
	store.delete_kvp('key-1')!
	assert store.read_kvp('key-1')!.value == none
	assert store.read_kvp('key-2')!.value? == 'two'
}

fn test_scoped_kvp() {
	db := open(':memory:')!
	store := from_app_db(&db)
	first := 'namespace-a'
	second := 'namespace-b'
	a := store.scoped(&first)
	b := store.scoped(&second)
	assert a.read('key-1')!.value == none
	store.write_kvp('key-1', 'base')!
	a.write('key-1', 'value-a1')!
	b.write('key-1', 'value-b1')!
	assert a.read('key-1')!.value? == 'value-a1'
	assert b.read('key-1')!.value? == 'value-b1'
	a.write('key-2', 'value-a2')!
	a.delete('key-1')!
	assert a.read('key-1')!.value == none
	assert a.read('key-2')!.value? == 'value-a2'
	a.write('key-3', 'value-a3')!
	a.delete_all()!
	assert a.read('key-2')!.value == none
	assert a.read('key-3')!.value == none
	assert b.read('key-1')!.value? == 'value-b1'
	assert store.read_kvp('key-1')!.value? == 'base'
}

fn test_bound_text_and_retained_app_connection() {
	db := open(':memory:')!
	store := from_app_db(&db)
	other := store.clone()
	drop_owned(db)
	store.write_kvp('', '')!
	assert other.read_kvp('')!.value? == ''
	namespace := "user's settings"
	scope := other.scoped(&namespace)
	scope.write("a'b", 'café\x00end')!
	assert scope.read("a'b")!.value? == 'café\x00end'
	scope.write("a'b", 'updated')!
	assert scope.read("a'b")!.value? == 'updated'
}

fn write_global(directory &string) ! {
	mut owner := GlobalDatabase{directory: directory.clone()}
	first := owner.global()
	second := owner.global()
	assert first.deref() == second.deref()
	assert first.read_kvp('key')!.value == none
	first.write_kvp('key', 'first')!
	second.write_kvp('key', 'second')!
	assert first.read_kvp('key')!.value or { panic('missing value') } == 'second'
	assert execute(first.deref(), "SELECT name FROM sqlite_master WHERE name = 'scoped_kv_store'", [])!.value == none
}

fn test_lazy_global_store_persists_separately() {
	dir := os.join_path(os.temp_dir(), 'dbkvp-${os.getpid()}')
	os.mkdir(dir)!
	defer { os.rmdir_all(dir) or {} }
	write_global(&dir)!
	assert os.is_file(os.join_path(dir, '0-global', 'db.sqlite'))
	mut owner := GlobalDatabase{directory: dir.clone()}
	store := owner.global()
	assert store.read_kvp('key')!.value? == 'second'
	store.delete_kvp('key')!
	assert store.read_kvp('key')!.value == none
}

struct Queue {
mut:
	tasks []appdatabase.WriteTask
	errors []string
}

fn (mut queue Queue) detach(task appdatabase.WriteTask) {
	queue.tasks << task
}

fn (mut queue Queue) log_error(message &string) {
	queue.errors << message.clone()
}

fn (mut queue Queue) run_next() {
	task := queue.tasks.pop()
	task.run(mut queue)
}

fn test_dismissal_uses_presence_and_logs_errors() {
	cx := appdatabase.Ui2Context{database: open(':memory:')!}
	mut queue := Queue{}
	item := Dismissable{key: 'notice'}
	store := from_app_db(&cx.database)
	assert !item.dismissed(&cx, mut queue)
	item.set_dismissed(true, &cx, mut queue)
	assert !item.dismissed(&cx, mut queue)
	queue.run_next()
	assert store.read_kvp('notice')!.value? == '1'
	store.write_kvp('notice', '')!
	assert item.dismissed(&cx, mut queue)
	item.set_dismissed(false, &cx, mut queue)
	queue.run_next()
	assert !item.dismissed(&cx, mut queue)
	assert queue.errors.len == 0
	execute(store.connection.get(), 'DROP TABLE kv_store', [])!
	assert !item.dismissed(&cx, mut queue)
	item.set_dismissed(true, &cx, mut queue)
	queue.run_next()
	assert queue.errors.len == 2
	assert queue.errors[0].contains('kv_store') && queue.errors[1].contains('kv_store')
}

fn test_queued_write_retains_database_until_completion() {
	cx := appdatabase.Ui2Context{database: open(':memory:')!}
	weak := cx.database.connection.downgrade()
	mut queue := Queue{}
	item := Dismissable{key: 'test'}
	item.set_dismissed(true, &cx, mut queue)
	drop_owned(cx)
	lease := weak.upgrade() or { panic('lost queued write') }
	assert lease.strong_count() == 2
	drop_owned(lease)
	queue.run_next()
	assert queue.errors.len == 0
	assert weak.upgrade() == none
}

fn test_scoped_errors_keep_the_operation_context() {
	db := open(':memory:')!
	store := from_app_db(&db)
	namespace := 'settings'
	scope := store.scoped(&namespace)
	execute(store.connection.get(), 'DROP TABLE scoped_kv_store', [])!
	if _ := scope.read('k') { assert false } else { assert err.msg().starts_with('Failed to read from scoped_kv_store') }
	scope.write('k', 'v') or {
		assert err.msg().starts_with('Failed to write to scoped_kv_store')
		assert store.read_kvp('k')!.value == none
		return
	}
	assert false
}

fn test_discarded_dismissal_drops_lease_without_writing() {
	cx := appdatabase.Ui2Context{database: open(':memory:')!}
	mut queue := Queue{}
	item := Dismissable{key: 'notice'}
	item.set_dismissed(true, &cx, mut queue)
	assert cx.database.connection.strong_count() == 2
	drop_owned(queue.tasks.pop())
	assert cx.database.connection.strong_count() == 1
	assert !item.dismissed(&cx, mut queue)
}

fn failed_callback() ! {
	return error('callback failure')
}

fn test_callback_writes_still_use_the_host_error_log() {
	mut queue := Queue{}
	appdatabase.write_and_log(failed_callback, mut queue)
	assert queue.errors.len == 0
	queue.run_next()
	assert queue.errors == ['callback failure']
}

fn test_open_preserves_existing_unscoped_data() {
	dir := os.join_path(os.temp_dir(), 'dbkvp-migration-${os.getpid()}')
	os.mkdir(dir)!
	defer { os.rmdir_all(dir) or {} }
	write_global(&dir)!
	db := open(os.join_path(dir, '0-global', 'db.sqlite'))!
	store := from_app_db(&db)
	namespace := 'added'
	scope := store.scoped(&namespace)
	assert store.read_kvp('key')!.value? == 'second'
	assert scope.read('key')!.value == none
	scope.write('key', 'scoped')!
	assert scope.read('key')!.value? == 'scoped'
	assert store.read_kvp('key')!.value? == 'second'
}
