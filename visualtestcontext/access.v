// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

pub fn (context &VisualTestAppContext) has_global(type_id &string) bool {
	context.app.enter_read()
	defer { context.app.leave_read() }
	core := context.app.core.get()
	rlock core.state {
		return core.state.api.has_global(&core.state, type_id)
	}
}

pub fn (context &VisualTestAppContext) read_global[R](type_id &string, callback fn (&Value, &App) R) R {
	scoped_result[R]()
	context.app.enter_read()
	defer { context.app.leave_read() }
	core := context.app.core.get()
	rlock core.state {
		mut value := core.state.api.global_value(&core.state, type_id)
		defer { value.drop() }
		return callback(&value, &core.state)
	}
}

pub fn (context &VisualTestAppContext) set_global(type_id string, value Value) {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		api.set_global(mut core.state, type_id, value)
	}
}

pub fn (context &VisualTestAppContext) update_global[R](type_id &string, callback fn (mut Value, mut App) R) R {
	scoped_result[R]()
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		mut lease := api.lease_global(mut core.state, type_id)
		result := callback(mut lease.value, mut core.state)
		api.end_global_lease(mut core.state, lease)
		return result
	}
}

pub fn (context &VisualTestAppContext) new_entity(type_id string, builder EntityBuilder) Entity {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		return api.new_entity(mut core.state, type_id, builder)
	}
}

pub fn (context &VisualTestAppContext) reserve_entity(type_id string) Reservation {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		return api.reserve_entity(mut core.state, type_id)
	}
}

pub fn (context &VisualTestAppContext) insert_entity(reservation Reservation, builder EntityBuilder) Entity {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		return api.insert_entity(mut core.state, reservation, builder)
	}
}

pub fn (context &VisualTestAppContext) update_entity[R](entity &Entity, callback fn (mut Value, mut App) R) R {
	scoped_result[R]()
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		mut lease := api.lease_entity(mut core.state, entity)
		result := callback(mut lease.value, mut core.state)
		api.end_entity_lease(mut core.state, lease)
		return result
	}
}

pub fn (context &VisualTestAppContext) read_entity[R](entity &Entity, callback fn (&Value, &App) R) R {
	scoped_result[R]()
	context.app.enter_read()
	defer { context.app.leave_read() }
	core := context.app.core.get()
	rlock core.state {
		mut value := core.state.api.entity_value(&core.state, entity)
		defer { value.drop() }
		return callback(&value, &core.state)
	}
}

pub fn (context &VisualTestAppContext) update_window[R](handle WindowHandle, callback fn (Entity, mut Window, mut App) R) !R {
	scoped_result[R]()
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		mut window := api.begin_window(mut core.state, handle)!
		result := callback(window.root.clone(), mut window, mut core.state)
		api.end_window(mut core.state, window)
		return result
	}
}

pub fn (context &VisualTestAppContext) with_window[R](entity_id u64, callback fn (mut Window, mut App) R) ?R {
	scoped_result[R]()
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		handle := api.find_window(&core.state, entity_id) or { return none }
		mut window := api.begin_window(mut core.state, handle) or { return none }
		result := callback(mut window, mut core.state)
		api.end_window(mut core.state, window)
		return result
	}
}

pub fn (context &VisualTestAppContext) read_window[R](handle WindowHandle, type_id &string, callback fn (Entity, &App) R) !R {
	scoped_result[R]()
	context.app.enter_read()
	defer { context.app.leave_read() }
	core := context.app.core.get()
	rlock core.state {
		root := core.state.api.read_window(&core.state, handle, type_id)!
		return callback(root, &core.state)
	}
}

pub fn (context &VisualTestAppContext) capture_screenshot(handle WindowHandle) !Image {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		mut window := api.begin_window(mut core.state, handle)!
		image := api.render_to_image(mut window) or {
			api.end_window(mut core.state, window)
			return err
		}
		api.end_window(mut core.state, window)
		return image
	}
}
