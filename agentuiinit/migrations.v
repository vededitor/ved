// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

pub struct MigrationPoll implements Owned, Drop {
pub:
	pending      bool
	debug_result string
	native       []Handle
mut:
	released bool
}

pub fn (mut response MigrationPoll) drop() {
	if response.released { return }
	response.released = true
	unsafe {
		response.native.free()
		response.debug_result.free()
	}
}

pub interface MigrationFuture {
mut:
	poll() !MigrationPoll
	drop()
}

pub interface WriteFuture {
mut:
	poll() !bool
	drop()
}

pub struct KvpRead implements Owned {
pub:
	values []string
}

pub struct MigrationToast implements Owned {
pub:
	message           string
	autohide          bool   = true
	notification_type string = 'RulesToSkillsMigrationRerunToast'
}

pub interface MigrationHost {
mut:
	start_rerun_migration(fs Handle) !MigrationFuture
	update_context() !
	show_migration_toast(workspace &Handle, toast MigrationToast)
	detach_migration(task MigrationTask)
	key_value_store() Handle
	read_kvp(store &Handle, key &string) !KvpRead
	write_kvp(store &Handle, key string, value string) WriteFuture
	detach_database_write(task BackfillWrite)
	backfill_editor_layout(fs Handle)
	log_info(message string)
	log_error(message string)
}

pub const migration_message = 'Rules-to-skills migration rerun. Please double-check AGENTS.md and Skills for missing or duplicated prompts.'

pub struct MigrationTask implements Owned, Drop {
	workspace WeakHandle @[required]
mut:
	fs     []Handle
	future []MigrationFuture
	done   bool
}

pub fn (mut task MigrationTask) drop() {
	task.workspace.drop()
	unsafe {
		task.fs.free()
		task.future.free()
	}
}

pub fn rerun_rules_to_skills_migration(workspace &Handle, fs Handle, mut host MigrationHost) {
	host.detach_migration(MigrationTask{ workspace: workspace.downgrade(), fs: [fs] })
}

pub fn (mut task MigrationTask) poll(mut host MigrationHost) !bool {
	if task.done { return true }
	if task.future.len == 0 {
		future := host.start_rerun_migration(task.fs.pop()) or {
			task.done = true
			return err
		}
		task.future << future
	}
	mut result := task.future[0].poll() or {
		task.done = true
		return err
	}
	defer { result.drop() }
	if result.pending { return false }
	task.done = true
	unsafe { task.future.free() }
	host.log_info('Forced rules-to-skills migration result: ${result.debug_result}')
	host.update_context()!
	show_rules_to_skills_migration_toast(&task.workspace, migration_message, mut host)
	return true
}

pub fn show_rules_to_skills_migration_toast(workspace &WeakHandle, message string, mut host MigrationHost) {
	mut owner := workspace.upgrade() or { return }
	defer { owner.drop() }
	host.show_migration_toast(&owner, MigrationToast{ message: message })
}

pub struct BackfillWrite implements Owned, Drop {
	store Handle @[required]
mut:
	future []WriteFuture
	done   bool
}

pub fn (mut task BackfillWrite) drop() {
	task.store.drop()
	unsafe { task.future.free() }
}

pub fn (mut task BackfillWrite) poll(mut host MigrationHost) !bool {
	if task.done { return true }
	if task.future.len == 0 {
		task.future << host.write_kvp(&task.store, parallel_agent_layout_backfill_key.clone(), '1'.to_owned())
	}
	if !task.future[0].poll()! { return false }
	task.done = true
	unsafe { task.future.free() }
	return true
}

pub fn maybe_backfill_editor_layout(fs Handle, is_new_install bool, mut host MigrationHost) {
	mut fs_owner := fs
	defer { fs_owner.drop() }
	mut store := host.key_value_store()
	defer { store.drop() }
	read := host.read_kvp(&store, &parallel_agent_layout_backfill_key) or {
		host.log_error(err.msg())
		KvpRead{}
	}
	already_backfilled := read.values.len > 0
	if !already_backfilled {
		if !is_new_install { host.backfill_editor_layout(fs_owner.clone()) }
		host.detach_database_write(BackfillWrite{ store: store.clone() })
	}
}
