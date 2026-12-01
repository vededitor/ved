// SPDX-License-Identifier: Apache-2.0
module gpuiapp

pub fn (app &App) has_global(type_id &string) bool { return *type_id in app.globals_by_type }

// The lexical inspector borrows validated map storage synchronously.
pub fn (app &App) global(type_id &string, inspect fn (&Value)) {
	assert *type_id in app.globals_by_type && app.globals_by_type[*type_id].len == 1, 'no state of type ${type_id} exists'
	inspect(unsafe { &app.globals_by_type[*type_id][0] })
}

pub fn (app &App) try_global(type_id &string, inspect fn (&Value)) bool {
	if *type_id !in app.globals_by_type || app.globals_by_type[*type_id].len == 0 { return false }
	inspect(unsafe { &app.globals_by_type[*type_id][0] })
	return true
}

pub fn (mut app App) global_mut(type_id &string, callback fn (mut Value)) {
	app.push_effect(Effect{ kind: .notify_global_observers, global_type: type_id.clone() })
	assert *type_id in app.globals_by_type && app.globals_by_type[*type_id].len == 1, 'no state of type ${type_id} exists'
	callback(mut app.globals_by_type[*type_id][0])
}

pub fn (mut app App) default_global(type_id &string, factory fn () Value, callback fn (mut Value)) {
	app.push_effect(Effect{ kind: .notify_global_observers, global_type: type_id.clone() })
	if *type_id !in app.globals_by_type { app.globals_by_type[type_id.clone()] = [factory()] }
	callback(mut app.globals_by_type[*type_id][0])
}

pub fn (mut app App) set_global(value Value) {
	type_id := value.type_key()
	app.push_effect(Effect{ kind: .notify_global_observers, global_type: type_id.clone() })
	app.globals_by_type[type_id] = [value]
}

pub fn (mut app App) remove_global(type_id &string) CallbackOutput {
	app.push_effect(Effect{ kind: .notify_global_observers, global_type: type_id.clone() })
	assert *type_id in app.globals_by_type && app.globals_by_type[*type_id].len == 1, 'no global added for ${type_id}'
	value := app.globals_by_type[*type_id].pop()
	app.globals_by_type.delete(*type_id)
	return new_callback_output(value)
}

pub fn (mut app App) lease_global(type_id &string) GlobalLease {
	assert *type_id in app.globals_by_type && app.globals_by_type[*type_id].len == 1, 'no global registered of type ${type_id}'
	value := app.globals_by_type[*type_id].pop()
	app.globals_by_type.delete(*type_id)
	return new_global_lease(value)
}

pub fn new_global_lease(value Value) GlobalLease {
	return GlobalLease{ type_id: value.type_key(), global: [value] }
}

pub fn (lease &GlobalLease) deref(inspect fn (&Value)) { inspect(&lease.global[0]) }

pub fn (mut lease GlobalLease) deref_mut(callback fn (mut Value)) { callback(mut lease.global[0]) }

pub fn (mut app App) end_global_lease(mut lease GlobalLease) {
	app.push_effect(Effect{ kind: .notify_global_observers, global_type: lease.type_id.clone() })
	app.globals_by_type[lease.type_id.clone()] = [lease.global.pop()]
}

pub fn (app &App) read_global[R](type_id &string, callback fn (&Value, &App) R) R {
	validate_scoped_result[R]()
	assert *type_id in app.globals_by_type && app.globals_by_type[*type_id].len == 1, 'no state of type ${type_id} exists'
	// The validated map projection is borrowed synchronously with App.
	return callback(unsafe { &app.globals_by_type[*type_id][0] }, app)
}

pub fn (mut app App) init_colors() { app.set_global(app.colors_default()) }

fn missing_colors_default() GlobalColors {
	panic('Colors::default adapter unavailable: install app.colors_default')
}
