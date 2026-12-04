// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

import sync.arc

pub enum OperationKind {
	install_global
	cancel_prediction
	terminal_enabled
	terminal_assist
	open_settings
	focus_prompt
	select_all
	focus_editor
	select_no_scroll
	scroll
	remove_blocks
	prompt_cursor
	prompt_unlink
	codegen_stop
	codegen_undo
	highlights
	toast
	bug
	telemetry
	anthropic
	propagate
}

pub struct Operation implements IClone, Drop {
pub mut:
	kind            OperationKind
	target          u64
	workspace_id    u64
	window_id       u64
	assist_id       u64
	enabled         bool
	ids             []u64
	anchor          Anchor
	scroll          ScrollPosition
	text            string
	phase           string
	model           []arc.Arc[Model]
	language        []string
	message_id      []string
	session_id      []string
	completion_kind string
	completion_type string
	prompt          []string
	project         []arc.Weak[Project]
	workspace       []arc.Weak[Workspace]
	thread_store    []arc.Arc[ThreadStore]
	highlights      []Highlights
}

pub struct Observation implements IClone, Drop {
pub mut:
	kind      string
	target    u64
	assist_id u64
}

pub struct SplitRange implements Owned, IClone {
pub:
	buffer arc.Arc[Buffer]
	start  ?Anchor
	end    ?Anchor
}

pub struct CodegenRequest implements Owned, IClone, Drop {
pub mut:
	buffer              arc.Arc[MultiBuffer]
	editor              arc.Arc[Editor]
	range               AnchorRange
	initial_transaction ?u64
	session_id          string
	prompt_builder      arc.Arc[Resource]
}

pub struct NativeCodegen implements Owned, Drop {
pub mut:
	id     u64
	data   CodegenData
	leases []arc.Arc[Lease]
}

pub struct PromptRequest implements Owned, IClone, Drop {
pub mut:
	window_id    u64
	assist_id    u64
	session_id   string
	history      []string
	buffer       arc.Arc[PromptBuffer]
	codegen      arc.Arc[Codegen]
	fs           arc.Arc[Resource]
	thread_store arc.Arc[ThreadStore]
	project      arc.Weak[Project]
	workspace    arc.Weak[Workspace]
}

pub struct NativePrompt implements Owned, Drop {
pub mut:
	id     u64
	data   PromptData
	leases []arc.Arc[Lease]
}

pub struct DeletedRequest implements Owned, IClone, Drop {
pub mut:
	window_id u64
	buffer    arc.Arc[Buffer]
	range     PointRange
	options   DeletedEditorOptions
}

pub struct NativeDeleted implements Owned, Drop {
pub mut:
	id      u64
	max_row u32
	leases  []arc.Arc[Lease]
}

pub struct DialogRequest implements IClone, Drop {
pub mut:
	window_id    u64
	workspace_id u64
	message      string
	buttons      []string
}

pub struct DialogPoll implements Copy {
pub:
	pending bool
	choice  ?int
}

pub struct StartRequest implements Owned, IClone, Drop {
pub mut:
	codegen arc.Arc[Codegen]
	model   arc.Arc[Model]
	prompt  string
	context arc.Arc[ContextTask]
}

pub struct Backend implements Owned {
pub:
	name                string                                         = 'unconnected inline assistant services'
	call                fn (&Operation) !                              = missing_call
	observe             fn (&Observation) !Lease                       = missing_observe
	uuid                fn () !string                                  = missing_uuid
	split_ranges        fn (&Snapshot, PointRange) ![]SplitRange       = missing_split
	create_codegen      fn (&CodegenRequest) !NativeCodegen            = missing_codegen
	create_prompt       fn (&PromptRequest) !NativePrompt              = missing_prompt
	create_deleted      fn (&DeletedRequest) !NativeDeleted            = missing_deleted
	insert_blocks       fn (u64, &[]Block) ![]u64                      = missing_blocks
	configuration       fn () !Configuration                           = missing_configuration
	authenticate        fn (&string) !Lease                            = missing_authenticate
	warning             fn (&DialogRequest) !Lease                     = missing_warning
	poll_dialog         fn (&string) !DialogPoll                       = missing_dialog_poll
	poll_authentication fn (&string) !bool                             = missing_authentication_poll
	load_context        fn (arc.Arc[MentionSet]) !arc.Arc[ContextTask] = missing_context
	start               fn (&StartRequest) ! = missing_start
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

fn missing_call(_ &Operation) ! { return error('inlineassistant: native operation unavailable') }

fn missing_observe(_ &Observation) !Lease {
	return error('inlineassistant: native subscription unavailable')
}

fn missing_uuid() !string { return error('inlineassistant: UUID service unavailable') }

fn missing_split(_ &Snapshot, _ PointRange) ![]SplitRange {
	return error('inlineassistant: native multibuffer range conversion unavailable')
}

fn missing_codegen(_ &CodegenRequest) !NativeCodegen {
	return error('inlineassistant: BufferCodegen unavailable')
}

fn missing_prompt(_ &PromptRequest) !NativePrompt {
	return error('inlineassistant: PromptEditor unavailable')
}

fn missing_deleted(_ &DeletedRequest) !NativeDeleted {
	return error('inlineassistant: deleted-lines editor unavailable')
}

fn missing_blocks(_ u64, _ &[]Block) ![]u64 {
	return error('inlineassistant: editor block insertion unavailable')
}

fn missing_configuration() !Configuration {
	return error('inlineassistant: model registry unavailable')
}

fn missing_authenticate(_ &string) !Lease {
	return error('inlineassistant: provider authentication unavailable')
}

fn missing_warning(_ &DialogRequest) !Lease {
	return error('inlineassistant: warning prompt unavailable')
}

fn missing_dialog_poll(_ &string) !DialogPoll {
	return error('inlineassistant: warning prompt completion unavailable')
}

fn missing_authentication_poll(_ &string) !bool {
	return error('inlineassistant: authentication completion unavailable')
}

fn missing_context(_ arc.Arc[MentionSet]) !arc.Arc[ContextTask] {
	return error('inlineassistant: mention context unavailable')
}

fn missing_start(_ &StartRequest) ! { return error('inlineassistant: code generation unavailable') }

fn (mut assistant InlineAssistant) effect(operation Operation) {
	mut native := operation
	defer { native.drop() }
	if native.window_id == 0 { native.window_id = assistant.environment.current_window_id }
	assistant.backend.get().call(&native) or { assistant.errors << err.msg() }
}

fn (assistant &InlineAssistant) subscription(kind string, target u64, assist_id u64) !arc.Arc[Lease] {
	mut request := Observation{ kind: kind, target: target, assist_id: assist_id }
	defer { request.drop() }
	value := assistant.backend.get().observe(&request)!
	return arc.new(value)
}

fn (mut assistant InlineAssistant) set_scroll(owner &arc.Arc[Editor], position ScrollPosition) {
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	data.scroll = position
	owner.get().state.replace(data.clone())
	assistant.effect(Operation{ kind: .scroll, target: owner.get().id, scroll: position })
}

fn (mut assistant InlineAssistant) set_prompt_cursor(owner &arc.Arc[PromptEditor], enabled bool) {
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	data.show_cursor_when_unfocused = enabled
	owner.get().state.replace(data.clone())
	assistant.effect(Operation{ kind: .prompt_cursor, target: owner.get().id, enabled: enabled })
}

fn (mut assistant InlineAssistant) remove_blocks(owner &arc.Arc[Editor], ids []u64) {
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	for id in ids {
		data.blocks.delete(id)
		data.block_rows.delete(id)
	}
	owner.get().state.replace(data.clone())
	assistant.effect(Operation{ kind: .remove_blocks, target: owner.get().id, ids: ids })
}

fn (assistant &InlineAssistant) add_blocks(owner &arc.Arc[Editor], blocks []Block) ![]u64 {
	mut batch := BlockBatch{ values: blocks }
	defer { batch.drop() }
	ids := assistant.backend.get().insert_blocks(owner.get().id, &batch.values)!
	if ids.len != batch.values.len {
		return error('inlineassistant: native block insertion returned ${ids.len} IDs for ${batch.values.len} blocks')
	}
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	for index, id in ids { data.blocks[id] = batch.values[index].clone() }
	owner.get().state.replace(data.clone())
	return ids
}

fn (mut assistant InlineAssistant) report(event string, phase string, session string, language []string, message_id []string) {
	if assistant.environment.model.len == 0 { return }
	session_ids := if session.len > 0 { [session.clone()] } else { []string{} }
	assistant.effect(Operation{ kind: .telemetry, text: event, phase: phase.clone(), session_id: session_ids, completion_kind: 'inline', model: assistant.environment.model.clone(), language: language.clone(), message_id: message_id.clone() })
	assistant.effect(Operation{ kind: .anthropic, text: 'Editor', phase: phase, completion_type: 'Editor', model: assistant.environment.model.clone(), language: language, message_id: message_id })
}

fn (assistant &InlineAssistant) create_codegen_owned(request CodegenRequest) !NativeCodegen {
	mut owned := request
	defer { owned.drop() }
	return assistant.backend.get().create_codegen(&owned)
}

fn (assistant &InlineAssistant) create_prompt_owned(request PromptRequest) !NativePrompt {
	mut owned := request
	defer { owned.drop() }
	return assistant.backend.get().create_prompt(&owned)
}

fn (assistant &InlineAssistant) create_deleted_owned(request DeletedRequest) !NativeDeleted {
	mut owned := request
	defer { owned.drop() }
	return assistant.backend.get().create_deleted(&owned)
}

fn (assistant &InlineAssistant) start_owned(request StartRequest) ! {
	mut owned := request
	defer { owned.drop() }
	assistant.backend.get().start(&owned)!
}
