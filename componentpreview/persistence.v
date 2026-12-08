module componentpreview

// Typed persistence/task placeholders replace the unported database/scheduler.
// Saving and cleanup remain deferred until the task is run; loading occurs when
// deserialize is called, before its UI-construction task runs, as in the source.
pub struct Database {
pub mut:
	rows           map[string]string
	fail_reads     bool
	fail_writes    bool
	cleaned_tables []string
}

fn row_key(workspace_id u64, item_id u64) string { return '${workspace_id}:${item_id}' }

pub struct OptionalPage implements IClone {
pub:
	value ?string
}

pub struct PersistenceAdapters {
pub:
	get_active_page       fn (&Database, u64, u64) !OptionalPage   = get_active_page
	save_active_page      fn (mut Database, u64, u64, string) !    = save_active_page
	delete_unloaded_items fn (mut Database, u64, &[]u64, string) ! = delete_unloaded_items
}

fn get_active_page(db &Database, item_id u64, workspace_id u64) !OptionalPage {
	if db.fail_reads { return error('database read failed') }
	if value := db.rows[row_key(workspace_id, item_id)] {
		return OptionalPage{ value: value.clone() }
	}
	return OptionalPage{}
}

fn save_active_page(mut db Database, item_id u64, workspace_id u64, page string) ! {
	if db.fail_writes { return error('database save failed') }
	db.rows[row_key(workspace_id, item_id)] = page
}

fn delete_unloaded_items(mut db Database, workspace_id u64, alive &[]u64, table string) ! {
	if db.fail_writes { return error('database cleanup failed') }
	prefix := '${workspace_id}:'
	keys := db.rows.keys()
	for key in keys {
		if key.starts_with(prefix) && key.all_after(':').u64() !in *alive { db.rows.delete(key) }
	}
	db.cleaned_tables << table
}

pub struct DeserializeTask implements Owned {
pub:
	registry     Registry
	dependencies Dependencies
	page         PreviewPage
}

pub fn deserialize(registry &Registry, dependencies Dependencies, workspace_id u64, item_id u64, db &Database, adapters &PersistenceAdapters) DeserializeTask {
	selected := adapters.get_active_page(db, item_id, workspace_id) or { OptionalPage{} }
	value := selected.value or { default_active_page_id().value }
	mut page := PreviewPage{}
	if value != default_active_page_id().value {
		for component in registry.components {
			if component.id == value {
				page = PreviewPage{ all_components: false, component_id: component.id.clone() }
				break
			}
		}
	}
	return DeserializeTask{ registry: registry.clone(), dependencies: dependencies, page: page }
}

pub fn (task DeserializeTask) run(mut host Host) !ComponentPreview {
	return new(&task.registry, task.dependencies, none, task.page, mut host)
}

pub enum PersistenceOperation {
	save
	cleanup
}

pub struct PersistenceTask implements Owned {
pub:
	operation    PersistenceOperation
	workspace_id u64
	item_id      u64
	active_page  string
	alive_items  []u64
}

pub fn cleanup(workspace_id u64, alive_items []u64) PersistenceTask {
	return PersistenceTask{ operation: .cleanup, workspace_id: workspace_id, alive_items: alive_items }
}

pub fn (preview &ComponentPreview) serialize(item_id u64) ?PersistenceTask {
	page := preview.active_page_id()
	workspace_id := preview.workspace_id or { return none }
	return PersistenceTask{ workspace_id: workspace_id, item_id: item_id, active_page: page.value }
}

pub fn (task PersistenceTask) run(mut db Database, adapters &PersistenceAdapters) ! {
	match task.operation {
		.save {
			adapters.save_active_page(mut db, task.item_id, task.workspace_id, task.active_page)!
		}
		.cleanup {
			adapters.delete_unloaded_items(mut db, task.workspace_id, &task.alive_items, 'component_previews')!
		}
	}
}
