// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

// Explicit lexical destruction compensates for omitted scope cleanup of some
// borrow-heavy and fallible methods in the unmodified ownership compiler.

@[markused]
pub fn (mut value Snapshot) drop() {
	value.selections.clear()
	value.lines.clear()

	value.creases.clear()
	value.closing_braces.clear()
	value.anchors.clear()
	value.buffer_points.clear()
	unsafe {
		value.selections.free()
		value.lines.free()
		value.creases.free()
		value.closing_braces.free()
		value.anchors.free()
		value.buffer_points.free()
	}
}

@[markused]
pub fn (mut value CodegenData) drop() {
	value.alternative.clear()
	value.last_equal_ranges.clear()
	value.inserted_row_ranges.clear()
	value.deleted_row_ranges.clear()
	value.old_buffer.clear()

	value.old_snapshot.drop()
	unsafe {
		value.alternative.free()
		value.last_equal_ranges.free()
		value.inserted_row_ranges.free()
		value.deleted_row_ranges.free()
		value.old_buffer.free()
		value.error_message.free()
	}
}

@[markused]
pub fn (mut value PromptData) drop() {
	value.mentions.clear()

	unsafe {
		value.mentions.free()
	}
}

@[markused]
pub fn (mut value EditorData) drop() {
	value.snapshot.drop()
	value.highlights.drop()
	value.block_rows.clear()
	value.blocks.clear()
	unsafe {
		value.block_rows.free()
		value.blocks.free()
	}
}

@[markused]
pub fn (mut value WorkspaceData) drop() {
	value.terminal_panel_active.clear()
	value.agent_terminal.clear()
	value.active_editor.clear()
	value.active_terminal.clear()

	unsafe {
		value.terminal_panel_active.free()
		value.agent_terminal.free()
		value.active_editor.free()
		value.active_terminal.free()
	}
}

@[markused]
pub fn (mut value Highlights) drop() {
	value.foreground.clear()
	value.pending.clear()
	value.transformed.clear()
	value.inserted.clear()

	unsafe {
		value.foreground.free()
		value.pending.free()
		value.transformed.free()
		value.inserted.free()
		value.pending_color.free()
		value.transformed_color.free()
		value.inserted_color.free()
	}
}

@[markused]
pub fn (mut value Decorations) drop() {
	value.removed_line_block_ids.clear()

	value.prompt_editor.drop()
	unsafe {
		value.removed_line_block_ids.free()
	}
}

@[markused]
pub fn (mut value InlineAssist) drop() {
	value.subscriptions.clear()
	value.decorations.clear()

	value.editor.drop()
	value.codegen.drop()
	value.workspace.drop()
	unsafe {
		value.subscriptions.free()
		value.decorations.free()
	}
}

@[markused]
pub fn (mut value EditorInlineAssists) drop() {
	value.assist_ids.clear()
	value.watcher.clear()
	value.subscriptions.clear()

	value.editor.drop()
	unsafe {
		value.assist_ids.free()
		value.watcher.free()
		value.subscriptions.free()
	}
}

@[markused]
pub fn (mut value InlineAssistGroup) drop() {
	value.assist_ids.clear()

	unsafe {
		value.assist_ids.free()
	}
}

@[markused]
pub fn (mut value Block) drop() {
	value.prompt.clear()
	value.deleted.clear()

	unsafe {
		value.prompt.free()
		value.deleted.free()
	}
}

@[markused]
pub fn (mut value BlockRender) drop() {
	value.prompt.clear()
	value.deleted.clear()

	unsafe {
		value.prompt.free()
		value.deleted.free()
		value.background.free()
		value.border_color.free()
	}
}

@[markused]
pub fn (mut value Target) drop() {
	value.editor.clear()
	value.terminal.clear()

	unsafe {
		value.editor.free()
		value.terminal.free()
	}
}

@[markused]
pub fn (mut value NativeCodegen) drop() {
	value.leases.clear()

	value.data.drop()
	unsafe {
		value.leases.free()
	}
}

@[markused]
pub fn (mut value NativePrompt) drop() {
	value.leases.clear()

	value.data.drop()
	unsafe {
		value.leases.free()
	}
}

@[markused]
pub fn (mut value NativeDeleted) drop() {
	value.leases.clear()

	unsafe {
		value.leases.free()
	}
}

@[markused]
pub fn (mut value CodegenRequest) drop() {
	value.editor.drop()
	value.buffer.drop()
	value.prompt_builder.drop()
	unsafe {
		value.session_id.free()
	}
}

@[markused]
pub fn (mut value PromptRequest) drop() {
	value.history.clear()

	value.buffer.drop()
	value.codegen.drop()
	value.fs.drop()
	value.thread_store.drop()
	value.project.drop()
	value.workspace.drop()
	unsafe {
		value.history.free()
		value.session_id.free()
	}
}

@[markused]
pub fn (mut value DeletedRequest) drop() {
	value.buffer.drop()
}

@[markused]
pub fn (mut value AssistRenderer) drop() {
	value.prompt.drop()
}

@[markused]
pub fn (mut value Text) drop() {
	unsafe { value.value.free() }
}

struct BlockBatch implements Owned, Drop {
mut:
	values []Block
}

fn (mut batch BlockBatch) drop() {
	batch.values.clear()
	unsafe { batch.values.free() }
}

@[markused]
pub fn (mut value Observation) drop() {
	unsafe { value.kind.free() }
}

@[markused]
pub fn (mut value DialogRequest) drop() {
	value.buttons.clear()
	unsafe {
		value.message.free()
		value.buttons.free()
	}
}

@[markused]
pub fn (mut value Operation) drop() {
	value.ids.clear()
	value.model.clear()
	value.language.clear()
	value.message_id.clear()
	value.session_id.clear()
	value.prompt.clear()
	value.project.clear()
	value.workspace.clear()
	value.thread_store.clear()
	value.highlights.clear()
	unsafe {
		value.ids.free()
		value.model.free()
		value.language.free()
		value.message_id.free()
		value.session_id.free()
		value.prompt.free()
		value.project.free()
		value.workspace.free()
		value.thread_store.free()
		value.highlights.free()
		value.text.free()
		value.phase.free()
		value.completion_kind.free()
		value.completion_type.free()
	}
}

@[markused]
pub fn (mut value StartRequest) drop() {
	value.codegen.drop()
	value.context.drop()
	unsafe {
		value.model.drop()
		value.prompt.free()
	}
}
