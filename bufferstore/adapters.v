// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

pub enum NativeKind {
	rpc
	load_file
	write_file
	refresh_entries
	serialize_operations
	reload
	wait_version
	wait_edits
}

pub struct NativeRequest implements Owned {
pub:
	kind     NativeKind
	owners   []arc.Arc[bufferstore.Resource]
	paths    []arc.Arc[bufferstore.Path]
	saves    []SaveFile
	rpc      RpcRequest
	versions []Version
	edit_ids []u64
}

pub struct NativePoll implements IClone {
pub:
	ready        bool
	response     RpcResponse
	loaded       []LoadedFile
	files        []arc.Arc[bufferstore.File]
	operations   []WireOperation
	transactions []Transaction
}

fn (poll &NativePoll) clone() NativePoll {
	mut loaded := []LoadedFile{}
	for i := 0; i < poll.loaded.len; i++ { loaded << poll.loaded[i].clone() }
	mut files := []arc.Arc[bufferstore.File]{}
	for i := 0; i < poll.files.len; i++ { files << poll.files[i].clone() }
	return NativePoll{ ready: poll.ready, response: poll.response.clone(), loaded: loaded, files: files, operations: poll.operations.clone(), transactions: poll.transactions.clone() }
}

pub struct ReadOnlyQuery implements IClone {
pub:
	worktree_id u64
	path        string
	absolute    bool
}

pub struct LineEndingQuery implements IClone {
pub:
	locations     []ProjectPath
	language_name ?string
}

pub enum HandlerKind {
	buffer_reloaded
	buffer_saved
	update_buffer_file
	save_buffer
	reload_buffers
}

// Only APIs imported from GPUI, language/text, worktree, protobuf and RPC cross
// this boundary. Load deduplication, routing and all continuations are local.
pub struct Host implements Copy {
pub:
	enqueue                 fn (Job) !Resource                              = missing_enqueue
	detach                  fn (Task)                                       = missing_detach
	wait_io                 fn () !                                         = missing_wait
	begin                   fn (NativeRequest) !Resource                    = missing_begin
	poll                    fn (&Resource) !NativePoll                      = missing_poll
	send                    fn (&arc.Arc[bufferstore.Resource], &Message) ! = missing_send
	register_handler        fn (HandlerKind) = missing_register
	find_worktree           fn (&arc.Arc[bufferstore.Resource], u64) ?arc.Arc[bufferstore.Resource] = missing_worktree
	worktree_is_local       fn (&arc.Arc[bufferstore.Resource]) bool     = missing_is_local
	worktree_snapshot       fn (&arc.Arc[bufferstore.Resource]) Snapshot = missing_snapshot
	file_from_proto         fn (&FileProto, arc.Arc[bufferstore.Resource]) !arc.Arc[bufferstore.File] = missing_file
	file_to_proto           fn (&File) FileProto                           = missing_file_proto
	file_full_path          fn (&File) string                              = missing_full_path
	project_path_from_proto fn (&PathProto) ?ProjectPath                   = default_path_from_proto
	buffer_info             fn (&arc.Arc[bufferstore.Resource]) BufferInfo = missing_info
	buffer_from_proto       fn (&BufferWireState, []arc.Arc[bufferstore.File], u32, Capability) !arc.Arc[bufferstore.Resource] = missing_from_proto
	buffer_to_proto         fn (&arc.Arc[bufferstore.Resource]) BufferWireState = missing_to_proto
	reserve_buffer          fn () Reservation                                                   = missing_reserve
	text_buffer             fn (&TextBuild) Resource                                            = missing_text
	build_buffer            fn (BufferBuild) arc.Arc[bufferstore.Resource]                      = missing_build
	local_buffer            fn (&string) arc.Arc[bufferstore.Resource]                          = missing_local_buffer
	set_language            fn (&arc.Arc[bufferstore.Resource], &arc.Arc[bufferstore.Resource]) = missing_language
	plain_text              fn () arc.Arc[bufferstore.Resource]                                   = missing_plain
	set_encoding            fn (&arc.Arc[bufferstore.Resource], &string, bool)                    = missing_encoding
	set_capability          fn (&arc.Arc[bufferstore.Resource], Capability)                       = missing_capability
	set_line_ending         fn (&arc.Arc[bufferstore.Resource], LineEnding)                       = missing_line_ending
	file_updated            fn (&arc.Arc[bufferstore.Resource], arc.Arc[bufferstore.File])        = missing_file_updated
	did_save                fn (&arc.Arc[bufferstore.Resource], &Version, ?Timestamp)             = missing_saved
	did_reload              fn (&arc.Arc[bufferstore.Resource], &Version, LineEnding, ?Timestamp) = missing_reloaded
	apply_ops               fn (&arc.Arc[bufferstore.Resource], []Operation)                      = missing_apply
	give_up_waiting         fn (&arc.Arc[bufferstore.Resource])              = missing_give_up
	push_transaction        fn (&arc.Arc[bufferstore.Resource], Transaction) = missing_push
	finalize_transaction    fn (&arc.Arc[bufferstore.Resource])              = missing_finalize
	forget_transaction      fn (&arc.Arc[bufferstore.Resource], u64)         = missing_forget
	operation_from_proto    fn (&WireOperation) !Operation                   = missing_operation
	transaction_from_proto  fn (&WireTransaction) !Transaction               = missing_transaction
	transaction_to_proto    fn (&Transaction) WireTransaction                = missing_transaction_proto
	split_operations        fn (&[]WireOperation) [][]WireOperation          = missing_split
	line_ending_setting     fn (&LineEndingQuery) LineEndingSetting          = missing_setting
	path_read_only          fn (&ReadOnlyQuery) bool                         = missing_read_only
	upstream_via_collab     fn (&arc.Arc[bufferstore.Resource]) bool         = missing_collab
	subscribe               fn (SubscriptionSpec) Resource                   = missing_subscribe
	detach_subscription     fn (Resource)   = missing_detach_subscription
	emit                    fn (u64, Event) = missing_emit
	log                     fn (&string)    = missing_log
	debug_panic             fn (&string)    = missing_debug
}

fn no_release(_ u64) {}

fn missing_enqueue(_ Job) !Resource { return error('missing GPUI task enqueue adapter') }

fn missing_detach(_ Task) { panic('missing GPUI detach adapter') }

fn missing_wait() ! { return error('missing executor wait adapter') }

fn missing_begin(_ NativeRequest) !Resource {
	return error('missing native async operation adapter')
}

fn missing_poll(_ &Resource) !NativePoll { return error('missing native future poll adapter') }

fn missing_send(_ &arc.Arc[bufferstore.Resource], _ &Message) ! {
	return error('missing RPC send adapter')
}

fn missing_register(_ HandlerKind) { panic('missing RPC handler registration adapter') }

fn missing_worktree(_ &arc.Arc[bufferstore.Resource], _ u64) ?arc.Arc[bufferstore.Resource] {
	return none
}

fn missing_is_local(_ &arc.Arc[bufferstore.Resource]) bool {
	panic('missing worktree locality adapter')
}

fn missing_snapshot(_ &arc.Arc[bufferstore.Resource]) Snapshot {
	panic('missing worktree snapshot adapter')
}

fn missing_file(_ &FileProto, _ arc.Arc[bufferstore.Resource]) !arc.Arc[bufferstore.File] {
	return error('missing File::from_proto adapter')
}

fn missing_file_proto(_ &File) FileProto { panic('missing File::to_proto adapter') }

fn missing_full_path(_ &File) string { panic('missing file full-path adapter') }

fn default_path_from_proto(path &PathProto) ?ProjectPath {
	if path.path.contains('\x00') { return none }
	return project_path(path.worktree_id, path.path.clone())
}

fn missing_info(_ &arc.Arc[bufferstore.Resource]) BufferInfo {
	panic('missing Buffer read adapter')
}

fn missing_from_proto(_ &BufferWireState, _ []arc.Arc[bufferstore.File], _ u32, _ Capability) !arc.Arc[bufferstore.Resource] {
	return error('missing Buffer::from_proto adapter')
}

fn missing_to_proto(_ &arc.Arc[bufferstore.Resource]) BufferWireState {
	panic('missing Buffer::to_proto adapter')
}

fn missing_reserve() Reservation { panic('missing GPUI reserve entity adapter') }

fn missing_text(_ &TextBuild) Resource { panic('missing text::Buffer construction adapter') }

fn missing_build(_ BufferBuild) arc.Arc[bufferstore.Resource] {
	panic('missing Buffer::build adapter')
}

fn missing_local_buffer(_ &string) arc.Arc[bufferstore.Resource] {
	panic('missing Buffer::local adapter')
}

fn missing_language(_ &arc.Arc[bufferstore.Resource], _ &arc.Arc[bufferstore.Resource]) {
	panic('missing Buffer::set_language adapter')
}

fn missing_plain() arc.Arc[bufferstore.Resource] { panic('missing PLAIN_TEXT adapter') }

fn missing_encoding(_ &arc.Arc[bufferstore.Resource], _ &string, _ bool) {
	panic('missing Buffer encoding adapter')
}

fn missing_capability(_ &arc.Arc[bufferstore.Resource], _ Capability) {
	panic('missing Buffer capability adapter')
}

fn missing_line_ending(_ &arc.Arc[bufferstore.Resource], _ LineEnding) {
	panic('missing Buffer line-ending adapter')
}

fn missing_file_updated(_ &arc.Arc[bufferstore.Resource], _ arc.Arc[bufferstore.File]) {
	panic('missing Buffer::file_updated adapter')
}

fn missing_saved(_ &arc.Arc[bufferstore.Resource], _ &Version, _ ?Timestamp) {
	panic('missing Buffer::did_save adapter')
}

fn missing_reloaded(_ &arc.Arc[bufferstore.Resource], _ &Version, _ LineEnding, _ ?Timestamp) {
	panic('missing Buffer::did_reload adapter')
}

fn missing_apply(_ &arc.Arc[bufferstore.Resource], _ []Operation) {
	panic('missing Buffer::apply_ops adapter')
}

fn missing_give_up(_ &arc.Arc[bufferstore.Resource]) {
	panic('missing Buffer::give_up_waiting adapter')
}

fn missing_push(_ &arc.Arc[bufferstore.Resource], _ Transaction) {
	panic('missing Buffer history adapter')
}

fn missing_finalize(_ &arc.Arc[bufferstore.Resource]) {
	panic('missing Buffer history finalization adapter')
}

fn missing_forget(_ &arc.Arc[bufferstore.Resource], _ u64) {
	panic('missing Buffer::forget_transaction adapter')
}

fn missing_operation(_ &WireOperation) !Operation {
	return error('missing operation protobuf decoder')
}

fn missing_transaction(_ &WireTransaction) !Transaction {
	return error('missing transaction protobuf decoder')
}

fn missing_transaction_proto(_ &Transaction) WireTransaction {
	panic('missing transaction protobuf encoder')
}

fn missing_split(_ &[]WireOperation) [][]WireOperation {
	panic('missing language::proto::split_operations adapter')
}

fn missing_setting(_ &LineEndingQuery) LineEndingSetting {
	panic('missing language settings adapter')
}

fn missing_read_only(_ &ReadOnlyQuery) bool { panic('missing worktree read-only settings adapter') }

fn missing_collab(_ &arc.Arc[bufferstore.Resource]) bool {
	panic('missing proto client transport adapter')
}

fn missing_subscribe(_ SubscriptionSpec) Resource { panic('missing GPUI subscription adapter') }

fn missing_detach_subscription(_ Resource) { panic('missing GPUI subscription detach adapter') }

fn missing_emit(_ u64, _ Event) { panic('missing GPUI emit adapter') }

fn missing_log(_ &string) {}

fn missing_debug(message &string) { panic(*message) }

fn (host &Host) log_message(message string) { host.log(&message) }

fn (host &Host) debug(message string) { host.debug_panic(&message) }
