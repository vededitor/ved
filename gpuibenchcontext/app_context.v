// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

// Native values retain the generic entity/global payload; callbacks own FnOnce captures.
pub fn (mut cx BenchAppContext['a]) new_entity['a](callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .new_entity, callbacks: [callback] })
}

pub fn (mut cx BenchAppContext['a]) reserve_entity['a]() !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .reserve_entity })
}

pub fn (mut cx BenchAppContext['a]) insert_entity['a](reservation Handle, callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .insert_entity, owners: [reservation], callbacks: [callback] })
}

pub fn (mut cx BenchAppContext['a]) update_entity['a](entity &Handle, callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .update_entity, entity: entity.id(), owners: [entity.clone()], callbacks: [callback] })
}

pub fn (cx &BenchAppContext['a]) read_entity['a](entity &Handle, callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .read_entity, entity: entity.id(), owners: [entity.clone()], callbacks: [callback] })
}

pub fn (mut cx BenchAppContext['a]) update_window['a](window u64, callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .update_window, window: window, callbacks: [callback] })
}

pub fn (mut cx BenchAppContext['a]) with_window['a](entity u64, callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .with_window, entity: entity, callbacks: [callback] })
}

pub fn (cx &BenchAppContext['a]) read_window['a](window u64, callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .read_window, window: window, callbacks: [callback] })
}

pub fn (cx &BenchAppContext['a]) read_global['a](callback Once) !Value {
	return cx.runtime.api.get().dispatch(&cx.app, AppCall{ operation: .read_global, callbacks: [callback] })
}

pub fn (mut cx BenchAppContext['a]) as_mut['a](_ &Handle) &Resource {
	panic('Cannot use as_mut with BenchAppContext. Call update() instead.')
}

pub fn (cx &BenchAppContext['a]) background_spawn['a](future Future) Handle {
	return cx.runtime.api.get().background_spawn(&cx.background, future)
}

pub fn (mut cx BenchWindowContext['a]) new_entity['a](callback Once) !Value {
	return cx.cx.runtime.api.get().dispatch(&cx.cx.app, AppCall{ operation: .new_entity, window: cx.window, callbacks: [callback] })
}

pub fn (mut cx BenchWindowContext['a]) reserve_entity['a]() !Value { return cx.cx.reserve_entity() }

pub fn (mut cx BenchWindowContext['a]) insert_entity['a](reservation Handle, callback Once) !Value {
	return cx.cx.runtime.api.get().dispatch(&cx.cx.app, AppCall{ operation: .insert_entity, window: cx.window, owners: [reservation], callbacks: [callback] })
}

pub fn (mut cx BenchWindowContext['a]) update_entity['a](entity &Handle, callback Once) !Value {
	return cx.cx.update_entity(entity, callback)
}

pub fn (cx &BenchWindowContext['a]) read_entity['a](entity &Handle, callback Once) !Value {
	return cx.cx.read_entity(entity, callback)
}

pub fn (mut cx BenchWindowContext['a]) update_window['a](window u64, callback Once) !Value {
	return cx.cx.update_window(window, callback)
}

pub fn (mut cx BenchWindowContext['a]) with_window['a](entity u64, callback Once) !Value {
	return cx.cx.with_window(entity, callback)
}

pub fn (cx &BenchWindowContext['a]) read_window['a](window u64, callback Once) !Value {
	return cx.cx.read_window(window, callback)
}

pub fn (cx &BenchWindowContext['a]) read_global['a](callback Once) !Value {
	return cx.cx.read_global(callback)
}

pub fn (mut cx BenchWindowContext['a]) as_mut['a](entity &Handle) &Resource {
	return cx.cx.as_mut(entity)
}

pub fn (cx &BenchWindowContext['a]) background_spawn['a](future Future) Handle {
	return cx.cx.background_spawn(future)
}

pub fn (mut cx BenchWindowContext['a]) update_window_entity['a](entity &Handle, callback Once) !Value {
	return cx.cx.runtime.api.get().dispatch(&cx.cx.app, AppCall{ operation: .with_window, entity: entity.id(), owners: [entity.clone()], callbacks: [callback] }) or {
		if err is EntityWindowMissingError {
			return error('entity has no current window; use `update` instead of `update_in`')
		}
		return err
	}
}

pub fn (mut cx BenchWindowContext['a]) new_window_entity['a](callback Once) !Value {
	return cx.new_entity(callback)
}

pub fn (mut cx BenchWindowContext['a]) replace_root_view['a](callback Once) !Value {
	return cx.cx.runtime.api.get().dispatch(&cx.cx.app, AppCall{ operation: .replace_root, window: cx.window, callbacks: [callback] })
}

pub fn (mut cx BenchWindowContext['a]) focus['a](entity &Handle) ! {
	mut result := cx.cx.runtime.api.get().dispatch(&cx.cx.app, AppCall{ operation: .focus, window: cx.window, entity: entity.id(), owners: [entity.clone()] })!
	result.drop()
}
