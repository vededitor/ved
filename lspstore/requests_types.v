module lspstore

// Owned snapshots replace Arc/Rc request captures. A request remains pending until
// every participating host request has a response or an explicit failure.
pub struct RequestChild implements IClone {
pub mut:
	server_id          u64
	request_id         u64
	complete           bool
	result             string
	error              string
	deadline_ms        i64
	completed_sequence u64
}

pub struct RequestOperation implements IClone {
pub mut:
	id                         u64
	kind                       string
	method                     string
	buffer_id                  u64
	buffer_version             u64
	position                   PointUtf16
	range                      LspRange
	children                   []RequestChild
	dependencies               []u64
	done                       bool
	cancelled                  bool
	remote                     bool
	absent                     bool
	ignore_errors              bool
	unordered                  bool
	error                      string
	result                     string
	stage                      string
	push_to_history            bool
	sender_id                  u64
	remote_request_id          u64
	rpc_response_request       u64
	rpc_complete               bool
	rpc_result                 string
	transaction_import_request u64
	server_id                  u64
	indices                    []int
	completions                []Completion
	completion_responses       []CompletionResponse
	label_children             []RequestChild
	label_indices              []int
	locations                  []LocationLink
	call_items                 []CallHierarchyItem
	incoming                   []IncomingCall
	outgoing                   []OutgoingCall
	actions                    []CodeAction
	hovers                     []Hover
	signatures                 []SignatureHelp
	symbols                    []Symbol
	hints                      map[u64][]InlayHint
	action                     CodeAction
	transaction                ProjectTransaction
	commit_ranges              []LspRange
	buffer_ids                 []u64
	format_ranges              map[u64][]LspRange
	format_versions            map[u64]u64
	query                      string
	trigger                    string
	retries_left               int
	retry_at_ms                i64
	known_text                 string
	token_start                int
	token_end                  int
	value_bool                 bool
	worktree_id                u64
	path                       string
	previous_path              string
	is_dir                     bool
}

pub enum CompletionSourceKind {
	lsp
	buffer_word
	custom
	dap
}

pub struct CompletionSource implements IClone {
pub mut:
	kind           CompletionSourceKind
	server_id      u64
	insert_range   ?LspRange
	lsp_completion LspCompletionItem
	lsp_defaults   string
	resolved       bool
	word_range     LspRange
	sort_text      string
}

pub struct LspCompletionItem implements IClone {
pub mut:
	label                 string
	detail                string
	filter_text           string
	sort_text             string
	insert_text           string
	text_edit             ?CompletionTextEdit
	additional_text_edits []TextEdit
	documentation         ?CompletionDocumentation
	insert_text_format    int
	insert_text_mode      ?int
	data                  string
	raw_json              string
}

pub struct CompletionTextEdit implements IClone {
pub mut:
	new_text string
	replace  LspRange
	insert   ?LspRange
}

pub struct CoreCompletion implements IClone {
pub mut:
	replace_range LspRange
	new_text      string
	source        CompletionSource
}

pub struct Completion implements IClone {
pub mut:
	replace_range             LspRange
	new_text                  string
	source                    CompletionSource
	documentation             ?CompletionDocumentation
	label                     CodeLabel
	match_start               ?int
	snippet_deduplication_key ?string
	insert_text_mode          ?int
	icon_path                 ?string
	icon_color                ?string
	confirm                   ?string
	group                     ?string
}

pub struct CompletionContext implements IClone {
pub mut:
	trigger_kind      int = 1
	trigger_character ?string
}

pub struct CompletionResponse implements IClone {
pub mut:
	completions     []Completion
	is_incomplete   bool
	display_options map[string]string
	server_id       u64
}

pub enum LspActionKind {
	action
	command
	code_lens
}

pub struct LspCommand implements IClone {
pub mut:
	title     string
	command   string
	arguments []string
}

pub struct LspAction implements IClone {
pub mut:
	kind             LspActionKind
	title            string
	edit             ?WorkspaceEdit
	command          ?LspCommand
	data             string
	raw_json         string
	code_action_kind string
	range            ?LspRange
	disabled_reason  ?string
	is_preferred     ?bool
}

pub struct CodeAction implements IClone {
pub mut:
	server_id  u64
	range      LspRange
	resolved   bool
	lsp_action LspAction
}

pub struct LocationLink implements IClone {
pub mut:
	buffer_id              u64
	uri                    string
	origin_selection_range ?LspRange
	target_range           LspRange
	target_selection_range LspRange
}

pub struct CallHierarchyItem implements IClone {
pub mut:
	buffer_id       u64
	server_id       u64
	name            string
	kind            int
	detail          string
	uri             string
	range           LspRange
	selection_range LspRange
	data            string
}

pub struct IncomingCall implements IClone {
pub mut:
	from        CallHierarchyItem
	from_ranges []LspRange
}

pub struct OutgoingCall implements IClone {
pub mut:
	to          CallHierarchyItem
	from_ranges []LspRange
}

pub struct HoverBlock implements IClone {
pub mut:
	text        string
	language    string
	is_markdown bool
}

pub struct Hover implements IClone {
pub mut:
	contents []HoverBlock
	range    ?LspRange
}

pub struct SignatureHelp implements IClone {
pub mut:
	signatures       []SignatureInformation
	active_signature ?int
	active_parameter ?int
}

pub struct SignatureInformation implements IClone {
pub mut:
	label         string
	documentation string
	parameters    []string
}

pub enum SymbolLocationKind {
	in_project
	outside_project
}

pub struct SymbolLocation implements IClone {
pub mut:
	kind        SymbolLocationKind
	worktree_id u64
	path        string
	signature   []u8
}

pub struct CoreSymbol implements IClone {
pub mut:
	language_server_name      string
	source_worktree_id        u64
	source_language_server_id u64
	path                      SymbolLocation
	name                      string
	kind                      int
	range                     LspRange
	container_name            ?string
}

pub struct Symbol implements IClone {
pub mut:
	language_server_name      string
	source_worktree_id        u64
	source_language_server_id u64
	path                      SymbolLocation
	name                      string
	kind                      int
	range                     LspRange
	container_name            ?string
	label                     CodeLabel
}

pub enum HintResolveState {
	resolved
	resolving
	can_resolve
}

pub struct InlayHint implements IClone {
pub mut:
	id            u64
	position      PointUtf16
	label         string
	tooltip       string
	padding_left  bool
	padding_right bool
	kind          int
	text_edits    []TextEdit
	resolve_state HintResolveState
	server_id     u64
	resolve_data  string
}

pub struct InlayChunk implements IClone {
pub mut:
	start_row       int
	end_row         int
	version         u64
	fetched_servers []u64
	hints           map[u64][]InlayHint
	fetch_id        u64
}

pub struct HintResolveOperation implements IClone {
pub mut:
	id             u64
	buffer_id      u64
	hint_id        u64
	buffer_version u64
	server_id      u64
	request_id     u64
	resolve_data   string
	done           bool
	error          string
}

pub struct ResolvedHint implements IClone {
pub mut:
	resolved   bool
	hint       InlayHint
	request_id u64
}

pub struct SerializedSymbol implements IClone {
pub mut:
	language_server_name string
	source_worktree_id   u64
	language_server_id   u64
	name                 string
	kind                 int
	start                ?PointUtf16
	end                  ?PointUtf16
	worktree_id          u64
	path                 string
	signature            []u8
	container_name       ?string
}

pub struct SerializedCompletion implements IClone {
pub mut:
	old_replace_start ?PointUtf16
	old_replace_end   ?PointUtf16
	old_insert_start  ?PointUtf16
	old_insert_end    ?PointUtf16
	new_text          string
	source            int
	server_id         u64
	lsp_completion    string
	lsp_defaults      ?string
	resolved          bool
	buffer_word_start ?PointUtf16
	buffer_word_end   ?PointUtf16
	sort_text         ?string
}

pub struct SerializedCodeAction implements IClone {
pub mut:
	server_id  u64
	start      ?PointUtf16
	end        ?PointUtf16
	lsp_action string
	kind       int
	resolved   bool
}

pub struct CompletionDocumentationResponse implements IClone {
pub mut:
	documentation             string
	documentation_is_markdown bool
	old_replace_start         ?PointUtf16
	old_replace_end           ?PointUtf16
	old_insert_start          ?PointUtf16
	old_insert_end            ?PointUtf16
	new_text                  string
	lsp_completion            string
}

// The outer Pending distinguishes transport progress; this wrapper preserves a
// successfully completed operation that intentionally produced no transaction.
pub struct OptionalTransaction implements IClone {
pub mut:
	transaction ?Transaction
}

pub struct RpcEnvelope implements IClone {
pub mut:
	project_id         u64
	sender_id          u64
	original_sender_id ?u64
	request_id         u64
	buffer_id          u64
	server_id          u64
	version            u64
	version_vector     map[u64]u64
	method             string
	payload            string
	position           ?PointUtf16
	range              ?LspRange
	buffer_ids         []u64
	only_servers       []u64
	only_server_names  []string
	stop_previous      bool
}

pub struct RpcQueryResponse implements IClone {
pub mut:
	request_id u64
	server_id  u64
	result     string
	error      string
	complete   bool
}

pub struct RowRange implements IClone {
pub:
	start int
	end   int
}

fn optional_transaction_from_operation(op &RequestOperation) OptionalTransaction {
	if transaction := op.transaction.transactions[op.buffer_id] {
		return OptionalTransaction{ transaction: transaction.clone() }
	}
	return OptionalTransaction{}
}
