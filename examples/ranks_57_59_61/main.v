module main

import modules.gpui.gpuiapp
import modules.collaboration.collabrpc
import modules.gpui.gpuiplatform

// The source connection guard is transferred into this scope and released when
// the scope exits. The shared counter remains available to its original owner.
fn finish_connection(guard collabrpc.ConnectionGuard) {
	assert guard.count.len == 1
	assert guard.count[0].load() == 1
}

fn main() {
	old_displays := {
		u64(1): gpuiapp.DisplayState{
			bounds: gpuiapp.Bounds{ width: 1280, height: 720 }
		}
	}
	new_displays := {
		u64(1): gpuiapp.DisplayState{
			bounds: gpuiapp.Bounds{ width: 1920, height: 1080 }
		}
		u64(2): gpuiapp.DisplayState{
			bounds: gpuiapp.Bounds{ x: 1920, width: 1280, height: 720 }
		}
	}
	events := gpuiapp.display_events(&old_displays, &new_displays)
	assert events.len == 2
	mut changed := false
	mut added := false
	for event in events {
		if event.kind == .changed && event.id == 1 {
			changed = event.changes.has(.bounds)
		}
		if event.kind == .added && event.id == 2 {
			added = true
		}
	}
	assert changed && added
	println('GPUI app: display additions and bounds changes are translated.')
	registry := collabrpc.registrations()
	assert registry.len == 176
	counter := collabrpc.new_connection_counter()
	guard := collabrpc.try_acquire_connection(&counter) or { panic(err) }
	assert counter.load() == 1
	finish_connection(guard)
	assert counter.load() == 0
	println('Collaboration RPC: ${registry.len} handlers; consumed connection guard released.')
	layout_text := 'close,minimize:maximize,close'
	layout := gpuiplatform.parse_button_layout(&layout_text) or { panic(err) }
	assert layout.left[0].present && layout.left[0].button == .close
	assert layout.left[1].present && layout.left[1].button == .minimize
	assert layout.right[0].present && layout.right[0].button == .maximize
	assert !layout.right[1].present
	clipboard := gpuiplatform.clipboard_string_with_metadata('Ownership-checked Zed V', 'source=demo')
	copy := gpuiplatform.clone_clipboard_item(&clipboard)
	assert gpuiplatform.clipboard_text(&copy) or { '' } == 'Ownership-checked Zed V'
	assert gpuiplatform.clipboard_text(&clipboard) or { '' } == 'Ownership-checked Zed V'
	println('GPUI platform: button layout and independent owned clipboard copies are translated.')
	println('Native platform, database and transport services remain explicit adapter contracts.')
}
