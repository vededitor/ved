module rustanalyzerext

import sync.arc

pub const rust_analyzer_name = 'rust-analyzer'

// Native GPUI/project/buffer/language entities retain their actual external
// allocation. Cloning these handles adds an Arc owner, never a snapshot copy.
pub struct Native implements Drop {
pub:
	id u64
	release fn (u64) = no_resource
}
fn no_resource(_ u64) {}
pub fn (mut native Native) drop() { native.release(native.id) }

pub struct Handle {
	native arc.Arc[Native]
}
pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{native: arc.new(Native{id: id, release: release})}
}
pub fn (value &Handle) clone() Handle { return Handle{native: value.native.clone()} }
pub fn (value &Handle) id() u64 { return value.native.get().id }
pub fn (value &'a Handle) borrow['a]() &'a Native { return value.native.get() }

pub struct Target implements Copy {
pub:
	id u64
	generation u64
}

pub struct Anchor implements IClone {
pub:
	id u64
	// Lossless text::Anchor payload for the external proto/UTF-16 adapters.
	payload []u8
}

pub struct PointUtf16 implements Copy {
pub:
	row u32
	column u32
}

pub struct DisjointSelection implements IClone {
pub:
	start Anchor
	head Anchor
}

pub struct EditorState {
pub:
	target Target
	// Zero-or-one owners encode Option<Entity<Project>> and workspace handles.
	project []Handle
	workspace []Target
	selection_count int
	newest_head Anchor
	disjoint_selections []DisjointSelection
	buffer_languages []string
}

pub struct SelectionMatch {
pub:
	anchor Anchor
	language Handle
	server_id u64
	buffer Handle
}

pub struct SelectionMatchOption {
pub:
	values []SelectionMatch
}

pub struct UpstreamClient {
pub:
	present bool
	project_id u64
	client []Handle
}

pub struct Request implements IClone {
pub:
	project_id u64
	buffer_id u64
	server_id u64
	anchor Anchor
	position PointUtf16
}

pub struct ProtoLocation implements IClone {
pub:
	payload []u8
}

// The external LocationLink owns target buffer and all origin/target anchor
// ranges. Retain its complete native value instead of reducing it to a URI.
pub struct LocationLink {
pub:
 native Handle @[required]
}

pub struct ExpandedMacro implements IClone {
pub:
	name string
	expansion string
}
pub fn (value &ExpandedMacro) is_empty() bool { return value.name.len == 0 && value.expansion.len == 0 }

pub struct DocsUrls implements IClone {
pub:
	web ?string
	local ?string
}
pub fn (value &DocsUrls) is_empty() bool { return value.web == none && value.local == none }

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path string
}

pub enum ActionKind {
	cancel_flycheck
	run_flycheck
	clear_flycheck
	go_to_parent_module
	expand_macro_recursively
	open_docs
}

pub enum LogLevel { info debug error }

// Owned async-move captures; editor/workspace targets remain weak generation
// keys. The native executor owns a queued Job and calls run_job once.
pub struct Job implements Owned {
pub:
	kind ActionKind
	project Handle
	buffer []Handle
	language []Handle
	anchor Anchor
	server_id u64
	upstream UpstreamClient
	lsp_store []Handle
	editor Target
	workspace []Target
	navigation []Handle
	path []ProjectPath
}

pub interface Host {
mut:
	language_server_names(project &Handle) []string
	register_action(editor Target, action ActionKind) !
	find_specific_language_server(editor &EditorState, language &string, server &string) !SelectionMatchOption
	navigation_entry(editor &EditorState, head &Anchor) !Handle
	lsp_store(project &Handle) !Handle
	upstream_client(lsp_store &Handle) UpstreamClient
	spawn(job Job) !
	remote_buffer_id(buffer &Handle) u64
	anchor_to_utf16(buffer &Handle, anchor &Anchor) PointUtf16
	rpc_parent(client &Handle, request &Request) ![]ProtoLocation
	// Implement location_link_from_proto futures as a join-all: preserve order
	// and await every conversion before collecting the first conversion error.
	decode_locations(links []ProtoLocation, lsp_store &Handle) ![]LocationLink
	local_parent(project &Handle, buffer &Handle, request &Request) ![]LocationLink
	navigate(editor Target, links []LocationLink, navigation &Handle, declaration bool, split bool) !
	rpc_macro(client &Handle, request &Request) !ExpandedMacro
	local_macro(project &Handle, buffer &Handle, request &Request) !ExpandedMacro
	create_buffer(project &Handle, language &Handle, remote bool) !Handle
	// Validate the weak workspace first; set text/capability and create the
	// active read-only editor inside that single workspace update.
	add_macro_editor(workspace Target, buffer Handle, title string, text string, read_only bool, activate bool) !
	rpc_docs(client &Handle, request &Request) !DocsUrls
	local_docs(project &Handle, buffer &Handle, request &Request) !DocsUrls
	// Url::parse + scheme==file + to_file_path + background fs::metadata.
	// Invalid URL/non-file URL/unconvertible path/missing file all return false.
	local_document_exists(url &string) bool
	// Generation check emulates WeakEntity::update. A missing workspace is
	// ignored by open_docs, as is its unused update result in the Rust source.
	open_url_in_workspace(workspace Target, url &string) bool
	multibuffer_snapshot(editor &EditorState) !Handle
	path_for_anchor(project &Handle, snapshot &Handle, anchor &Anchor) []ProjectPath
	flycheck(project &Handle, kind ActionKind, path &[]ProjectPath) !
	log(level LogLevel, message string)
}
