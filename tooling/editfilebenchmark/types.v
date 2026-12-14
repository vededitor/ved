module editfilebenchmark

import sync.arc

pub const seed = u64(0x5eed5eed)
pub const old_text_chunk_size = 512
pub const new_text_chunk_size = 512
pub const file_project_path = 'root/src/workspace_snapshot.rs'
pub const file_abs_path = '/root/src/workspace_snapshot.rs'
pub const rust_module_header_lines = 10
pub const rust_function_lines = 12
pub const rust_function_body_lines = 11

pub struct EditOp implements Owned, IClone {
pub:
	old_text string
	new_text string
}
pub struct EditFixture implements Owned, IClone {
pub:
	name string
	old_file_text string
	expected_file_text string
	edits []EditOp
}
pub struct PartialEdit implements Owned, IClone {
pub:
	old_text string
	new_text ?string
}
pub struct Payload implements Owned, IClone {
pub:
	path string = file_project_path
	has_edits bool
	edits []PartialEdit
}
pub struct EditOutput implements Owned, IClone {
pub:
	success bool
	new_text string
	error_message string
}

pub enum HandleKind { context executor fs project language_registry fake_server_stream context_server_store context_server_registry model project_context templates thread weak_thread action_log edit_tool buffer lsp_registration fake_server editor window input_sender input event_stream event_receiver task other }
struct Resource implements Drop {
	id u64
	kind HandleKind
	@[required]
	release fn (HandleKind,u64)
}
fn (mut resource Resource) drop() { resource.release(resource.kind,resource.id) }
pub struct Handle implements Owned {
	owner arc.Arc[Resource]
}
pub fn native_handle(id u64, kind HandleKind, release fn(HandleKind,u64)) Handle { return Handle{owner:arc.new(Resource{id:id,kind:kind,release:release})} }
pub fn (handle &Handle) clone() Handle { return Handle{owner:handle.owner.clone()} }
pub fn (handle &Handle) id() u64 { return handle.owner.get().id }
pub fn (handle &Handle) kind() HandleKind { return handle.owner.get().kind }
pub fn (handle &Handle) strong_count() u64 { return u64(handle.owner.strong_count()) }

pub enum Operation {
	create_context create_settings_store set_settings_global load_test_fonts init_base_theme init_editor update_language_defaults allow_edit_file_tool
	get_executor create_fake_fs insert_tree create_project project_languages add_rust_language register_fake_lsp context_server_store create_context_server_registry test_model create_project_context create_templates create_thread downgrade_thread action_log create_edit_tool open_local_buffer register_buffer next_fake_server register_did_change create_window create_editor set_editor_style focus_editor window_root draw_frame
	create_input send_partial send_full create_event_stream run_edit_tool run_until_parked remove_window update_context quit_context finish_benchmark
}
pub struct Request implements Owned, IClone {
pub:
	operation Operation
	handles []u64
	text string
	path string
	flag bool
	second_flag bool
	width int
	height int
}
pub struct Reply implements Owned {
pub:
	handles []Handle
}
pub struct EditPoll implements Owned, IClone {
pub:
	ready bool
	output ?EditOutput
}
pub struct Diagnostic implements Owned, IClone {
pub:
	uri string
	version int
	start_line int
	start_character int
	end_line int
	end_character int = 1
	severity string = 'warning'
	message string = 'bench diagnostic'
}
pub struct ChangeNotification implements Owned, IClone {
pub:
	uri string
	version int
}

pub struct Host implements Owned {
pub:
	call fn (&Request) !Reply = missing_call
	poll_edit fn (&Handle) !EditPoll = missing_poll
	register_diagnostic_handler fn (&Handle, fn(&ChangeNotification) Diagnostic) ! = missing_diagnostics
	benchmark fn (BenchmarkRegistration) ! = missing_benchmark
}
pub fn shared_host(host Host) arc.Arc[Host] { return arc.new(host) }
fn missing_call(_ &Request) !Reply { return error('GPUI/project/editor/tool host unavailable') }
fn missing_poll(_ &Handle) !EditPoll { return error('EditFileTool future poll host unavailable') }
fn missing_diagnostics(_ &Handle, _ fn(&ChangeNotification) Diagnostic) ! { return error('fake language-server notification host unavailable') }
fn missing_benchmark(_ BenchmarkRegistration) ! { return error('Criterion benchmark executor unavailable') }

pub struct RandomSource implements Owned {
pub mut:
	state []u64
}
pub struct Generators {
pub:
	seed_rng fn(u64)!RandomSource = missing_rng
	random_rust_file fn(mut RandomSource,int)![]string = missing_random_file
	identifier fn(mut RandomSource,int)!string = missing_identifier
	range fn(mut RandomSource,int,int)!int = missing_range
}
fn missing_rng(_ u64) !RandomSource { return error('rand::StdRng::seed_from_u64 unavailable') }
fn missing_random_file(mut _ RandomSource,_ int) ![]string { return error('bench_utils::random_rust_file unavailable') }
fn missing_identifier(mut _ RandomSource,_ int) !string { return error('bench_utils::rust_identifier unavailable') }
fn missing_range(mut _ RandomSource,_ int,_ int) !int { return error('rand::Rng::random_range unavailable') }

pub enum PatternKind { localized_rewrite many_small_changes insert_helper_blocks }
pub struct EditPattern implements Copy {
pub:
	kind PatternKind
	start_line int
	line_count int
	every_nth_line int
}
pub struct LineRange implements Copy {
pub mut:
	start int
	end int
}
