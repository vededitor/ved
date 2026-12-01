// SPDX-License-Identifier: Apache-2.0
module gpuiapp

// Asset::Source hashing and asynchronous CachedLoad belong to sibling modules.
// The caller supplies their typed cache key and completes the one pending load.
pub fn asset_key(type_id &string, source_hash u64) string { return '${type_id}:${source_hash}' }

pub fn (mut app App) remove_asset(type_id &string, source_hash u64) {
	app.loading_assets.delete(asset_key(type_id, source_hash))
}

pub fn (mut app App) asset_entry(type_id &string, source_hash u64, source string, inspect fn (&CachedLoad)) {
	key := app.ensure_asset(type_id, source_hash, source)
	// Cache storage is stable during this lexical inspector and does not escape.
	inspect(unsafe { &app.loading_assets[key] })
}

fn (mut app App) ensure_asset(type_id &string, source_hash u64, source string) string {
	key := asset_key(type_id, source_hash)
	if key !in app.loading_assets {
		task := app.platform.request(.load_asset, [type_id.clone(), source], [], [source_hash], false, 0)
		app.loading_assets[key.clone()] = CachedLoad{ task: task }
	}
	return key
}

pub fn (load &CachedLoad) is_ready() bool { return load.output.len > 0 }

pub fn (load &CachedLoad) task_id() u64 { return load.task.id }

pub fn (load &CachedLoad) get() []Value {
	if !load.is_ready() { return []Value{} }
	// Asset::Output is Clone; its typed adapter retains shared owners as needed.
	return [load.copy_output(&load.output[0])]
}

pub fn (mut app App) fetch_asset(type_id &string, source_hash u64, source string) []Value {
	key := app.ensure_asset(type_id, source_hash, source)
	return app.loading_assets[key].get()
}

@[unsafe]
pub fn (mut app App) complete_asset(type_id &string, source_hash u64, value Value, clone_output fn (&Value) Value) ! {
	key := asset_key(type_id, source_hash)
	if key !in app.loading_assets { return error('asset load was removed') }
	app.loading_assets[key].output = [value]
	app.loading_assets[key].copy_output = clone_output
}

fn missing_asset_clone(_ &Value) Value { panic('Asset::Output clone adapter unavailable') }
