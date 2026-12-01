// SPDX-License-Identifier: Apache-2.0
module gpuiapp

pub fn (state &DisplayState) changes_from(previous &DisplayState) DisplayChanges {
	mut changes := DisplayChanges.bounds
	changes.clear(.bounds)
	if state.bounds != previous.bounds { changes.set(.bounds) }
	if state.refresh_interval_ns != previous.refresh_interval_ns { changes.set(.refresh_interval) }
	return changes
}

pub fn read_displays(displays &[]Display) map[u64]DisplayState {
	mut result := map[u64]DisplayState{}
	for display in displays { result[display.id] = display.state }
	return result
}

pub fn display_events(previous &map[u64]DisplayState, current &map[u64]DisplayState) []DisplayEvent {
	mut events := []DisplayEvent{}
	// Removed displays precede both additions and changes, as in removed.chain(...).
	for id, _ in previous { if id !in current { events << DisplayEvent{ kind: .removed, id: id } } }
	for id, state in current {
		if prior := previous[id] {
			changes := state.changes_from(&prior)
			if int(changes) != 0 {
				events << DisplayEvent{ kind: .changed, id: id, changes: changes }
			}
		} else {
			events << DisplayEvent{ kind: .added, id: id }
		}
	}
	return events
}

pub fn (mut app App) displays_changed() {
	snapshot := app.platform.snapshot()
	current := read_displays(&snapshot.displays)
	events := display_events(&app.displays_by_id, &current)
	app.displays_by_id = current
	for event in events {
		if event.kind != .changed { continue }
		handles := app.windows()
		for handle in handles {
			id := event.id
			app.update_window(handle, fn [id] (mut window Window, mut _ App) {
				if display := window.display_id {
					if display == id { window.display_notifications++ }
				}
			}) or { app.logs << err.msg() }
		}
	}
	for event in events { app.invoke_observers(.display, 0, '', ObserverEvent{ display: event }) }
}

pub fn (app &App) knows_display(id u64) bool { return id in app.displays_by_id }

pub fn (app &App) display_refresh_interval(id u64) ?i64 {
	state := app.displays_by_id[id] or { return none }
	return state.refresh_interval_ns
}

pub enum PlatformEventKind {
	keyboard_layout
	text_scale
	thermal
	displays
	sleep
	wake
	lifecycle
	memory_warning
	power
	quit
	reopen
	open_urls
	notification
	missing_glyphs
}

pub struct PlatformEvent {
pub:
	kind         PlatformEventKind
	phase        AppLifecyclePhase
	urls         []string
	notification SystemNotificationResponse
	glyphs       []MissingGlyph
}

pub fn (cell &AppCell) platform_event(event &PlatformEvent) bool {
	// Weakly held native callbacks upgrade before arriving here. A quit request
	// made during an update is rejected for the platform to retry asynchronously.
	borrow := cell.try_borrow_mut(@FILE_LINE) or {
		if event.kind == .quit { return false }
		panic(err)
	}
	core := borrow.core.get()
	lock core.state {
		core.state.handle_platform_event(event)
	}
	return true
}

pub fn (mut app App) handle_platform_event(event &PlatformEvent) {
	match event.kind {
		.keyboard_layout {
			snapshot := app.platform.snapshot()
			app.keyboard_layout_name = snapshot.keyboard_layout
			app.keyboard_mapper_name = snapshot.keyboard_mapper
			app.invoke_observers(.keyboard_layout, 0, '', ObserverEvent{})
		}
		.text_scale { app.invoke_observers(.text_scale, 0, '', ObserverEvent{}) }
		.thermal { app.invoke_observers(.thermal, 0, '', ObserverEvent{}) }
		.displays { app.displays_changed() }
		.sleep { app.invoke_observers(.sleep, 0, '', ObserverEvent{}) }
		.wake { app.invoke_observers(.wake, 0, '', ObserverEvent{}) }
		.lifecycle {
			app.start_update()
			app.invoke_observers(.lifecycle, 0, '', ObserverEvent{ phase: event.phase })
			app.finish_update()
		}
		.memory_warning {
			app.start_update()
			app.invoke_observers(.memory_warning, 0, '', ObserverEvent{})
			app.finish_update()
		}
		.power { app.cached_power = app.platform.snapshot().power }
		.quit { app.shutdown() }
		.missing_glyphs { app.invoke_missing_glyphs(&event.glyphs) }
		.reopen {
			app.invoke_owned_reopen()
			for callback in app.reopen_callbacks { callback(mut app) }
		}
		.open_urls {
			app.invoke_owned_urls(&event.urls)
			for callback in app.open_urls_callbacks { callback(&event.urls) }
		}
		.notification {
			app.invoke_owned_notification(&event.notification)
			if app.notification_callbacks.len > 0 {
				app.notification_callbacks[0](&event.notification, mut app)
			}
		}
	}
}
