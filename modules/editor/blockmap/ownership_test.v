// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module blockmap

import modules.text.multibuffer
import sync.arc

__global release_count int

fn count_release(_ u64) { release_count++ }

fn owned_render_resource_scope() {
	first := new_renderer(RenderResource{ id: 17, on_release: count_release })
	second := first.clone()
	assert first.strong_count() == 2
	assert second.strong_count() == 2
}

fn test_render_resource_releases_after_final_arc_owner() {
	release_count = 0
	owned_render_resource_scope()
	assert release_count == 1
}

fn retained_custom_scope() arc.Weak[CustomBlock] {
	resource := new_renderer(RenderResource{ id: 22, on_release: count_release })
	block := arc.new(CustomBlock{ id: 1, renderer: arc.new(RenderSlot{ state: RenderState{ renderer: resource } }) })
	other := block.clone()
	assert block.strong_count() == 2
	assert other.get().id == 1
	return block.downgrade()
}

fn test_custom_block_releases_renderer_when_last_snapshot_owner_drops() {
	release_count = 0
	weak := retained_custom_scope()
	assert weak.upgrade() == none
	assert release_count == 1
}

fn first_renderer(_ u64, mut window Window, mut app App, input RenderInput) !Element {
	assert input.editor_style.theme_id == 'test'
	window.events << 'first-window'
	app.events << 'first-app'
	return Element{ kind: 'first' }
}

fn second_renderer(_ u64, mut window Window, mut app App, input RenderInput) !Element {
	assert input.height == 3 && input.line_height == 12 && input.indent_guide_padding == 4
	window.events << 'second-window'
	app.events << 'second-app'
	return Element{ kind: 'second' }
}

fn render_scope(block &CustomBlock, mut window Window, mut app App) !Element {
	margins := EditorMargins{}
	style := EditorStyle{ theme_id: 'test' }
	mut context := BlockContext{
		window:               &window
		app:                  &app
		margins:              &margins
		editor_style:         &style
		height:               3
		line_height:          12
		indent_guide_padding: 4
	}
	return block.render(mut context)
}

fn test_replaced_renderer_is_shared_with_old_block_and_receives_native_context() {
	wrap := unwrapped_snapshot(multibuffer.MultiBufferSnapshot{ singleton: true })
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	id := block_map.insert_block_raw(BlockProperties{ height: 1, render: new_renderer(RenderResource{ callback: first_renderer }) }, &wrap.buffer)
	old := block_map.custom_blocks_by_id[id].clone()
	mut window := Window{}
	mut app := App{}
	assert (render_scope(old.get(), mut window, mut app) or { panic(err) }).kind == 'first'
	block_map.replace_blocks(RenderReplacements{ values: {
		id: new_renderer(RenderResource{ callback: second_renderer })
	} })
	assert (render_scope(old.get(), mut window, mut app) or { panic(err) }).kind == 'second'
	assert window.events == ['first-window', 'second-window']
	assert app.events == ['first-app', 'second-app']
}

fn test_missing_renderer_and_spacer_adapter_return_errors() {
	mut window := Window{}
	mut app := App{}
	mut failed := false
	missing_renderer(0, mut window, mut app, RenderInput{}) or { failed = true }
	assert failed
	failed = false
	spacer_renderer(0, mut window, mut app, RenderInput{}) or { failed = true }
	assert failed
}

fn snapshot_owner_scope() arc.Weak[CustomBlock] {
	wrap := unwrapped_snapshot(multibuffer.MultiBufferSnapshot{ singleton: true })
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	id := block_map.insert_block_raw(BlockProperties{ height: 1, render: new_renderer(RenderResource{ id: 1, on_release: count_release }) }, &wrap.buffer)
	snapshot := block_map.snapshot()
	owner := snapshot.custom_blocks_by_id[id].clone()
	weak := owner.downgrade()
	block_map.retain_blocks_raw(fn (_ &CustomBlock) bool { return false })
	if mut retained := weak.upgrade() {
		assert retained.get().id == id
		retained.drop()
	} else {
		panic('snapshot owner missing')
	}
	assert release_count == 0
	return weak
}

fn test_snapshot_arc_keeps_custom_renderer_after_removal() {
	release_count = 0
	weak := snapshot_owner_scope()
	assert weak.upgrade() == none
	assert release_count == 1
}

fn replace_renderer_owner_scope() {
	wrap := unwrapped_snapshot(multibuffer.MultiBufferSnapshot{ singleton: true })
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	id := block_map.insert_block_raw(BlockProperties{ height: 1, render: new_renderer(RenderResource{ id: 1, on_release: count_release }) }, &wrap.buffer)
	snapshot := block_map.snapshot()
	block_map.replace_blocks(RenderReplacements{ values: {
		id: new_renderer(RenderResource{ id: 2, on_release: count_release })
	} })
	assert release_count == 1
	assert snapshot.custom_blocks_by_id[id].get().id == id
}

fn test_renderer_slot_replacement_drops_previous_callback_once() {
	release_count = 0
	replace_renderer_owner_scope()
	assert release_count == 2
}
