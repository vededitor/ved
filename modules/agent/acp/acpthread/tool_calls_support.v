module acpthread

// External module boundary for crates/acp_thread/src/acp_thread.rs.
// ACP records retain every field consumed by the translated logic.
// Diff/terminal rendering is a headless adapter; process and GUI creation
// belong to the omitted terminal, diff, language and GPUI modules.

pub enum AcpToolKind {
	read
	edit
	delete
	move
	search
	execute
	think
	fetch
	switch_mode
	other
	unknown
}

pub enum AcpToolStatus {
	pending
	in_progress
	paused
	completed
	failed
	cancelled
	unknown
}

pub enum PermissionOptionKind {
	allow_once
	allow_always
	reject_once
	reject_always
	unknown
}

pub struct PermissionOption implements IClone {
pub mut:
	id   string
	name string
	kind PermissionOptionKind
}

pub struct PermissionOptions implements IClone {
pub mut:
	kind      PermissionOptionsKind
	options   []PermissionOption
	choices   []PermissionOptionChoice
	patterns  []PermissionPattern
	tool_name string
}

pub struct AcpRequestPermissionRequest implements IClone {
pub mut:
	request_id         string
	session_id         string
	title              string
	description        ?string
	subject_kind       string
	subject_command    string
	subject_cwd        string
	subject_other_type string
	subject_tool_call  ?AcpToolCallUpdate
	options            PermissionOptions
	meta               ?Metadata
}

pub struct AcpRequestPermissionOutcome implements IClone {
pub mut:
	cancelled bool
	option_id string
}

// oneshot::Sender placeholder. A host can inspect/take the single response.
// A second send is rejected, preserving one-shot ownership semantics.
@[heap]
pub struct PermissionResponseSender {
pub mut:
	closed           bool
	response         ?RequestPermissionOutcome
	generic_response ?AcpRequestPermissionOutcome
}

pub fn (mut sender PermissionResponseSender) send(response RequestPermissionOutcome) ! {
	if sender.closed { return error('permission response receiver is closed') }
	sender.response = response
	sender.closed = true
}

pub fn (mut sender PermissionResponseSender) send_generic(response AcpRequestPermissionOutcome) ! {
	if sender.closed { return error('permission response receiver is closed') }
	sender.generic_response = response
	sender.closed = true
}

pub struct AcpToolCallCapabilities implements IClone {
pub mut:
	cancel ?bool
}

pub struct AcpLegacyDiff implements IClone {
pub mut:
	path     string
	old_text ?string
	new_text string
	meta     ?Metadata
}

pub enum AcpDiffPatchFormat {
	git_patch
	other
}

pub struct AcpDiffPatch implements IClone {
pub mut:
	format AcpDiffPatchFormat
	text   string
}

pub struct AcpDiffChange implements IClone {
pub mut:
	path      string
	old_path  ?string
	operation string
	file_type string
}

pub struct AcpDiff implements IClone {
pub mut:
	patch   ?AcpDiffPatch
	changes []AcpDiffChange
	meta    ?Metadata
}

pub struct AcpSessionReference implements IClone {
pub mut:
	session_id string
	meta       ?Metadata
}

pub enum AcpToolContentKind {
	content
	diff
	terminal
	session
	unknown
}

pub struct AcpToolCallContent implements IClone {
pub mut:
	kind        AcpToolContentKind
	content     AcpContent
	diff        AcpDiff
	legacy_diff AcpLegacyDiff
	terminal_id string
	session     AcpSessionReference
	meta        ?Metadata
	// Retained for future protocol variants rather than silently dropping them.
	unknown_payload ?JsonValue
}

pub struct AcpToolCallUpdateFields implements IClone {
pub mut:
	title      ?string
	name       ?string
	kind       ?AcpToolKind
	status     ?AcpToolStatus
	content    ?[]AcpToolCallContent
	locations  ?[]ToolCallLocation
	raw_input  ?JsonValue
	raw_output ?JsonValue
}

pub struct AcpToolCallUpdateV1 implements IClone {
pub mut:
	tool_call_id string
	fields       AcpToolCallUpdateFields
	meta         ?Metadata
}

pub struct AcpToolCallV1 implements IClone {
pub mut:
	tool_call_id string
	fields       AcpToolCallUpdateFields
	meta         ?Metadata
}

pub struct AcpToolCallUpdate implements IClone {
pub mut:
	tool_call_id string
	title        Patch[string]
	name         Patch[string]
	kind         Patch[AcpToolKind]
	status       Patch[AcpToolStatus]
	content      Patch[[]AcpToolCallContent]
	locations    Patch[[]ToolCallLocation]
	raw_input    Patch[JsonValue]
	raw_output   Patch[JsonValue]
	capabilities Patch[AcpToolCallCapabilities]
	meta         Patch[Metadata]
}

// A shared GPUI Entity<Terminal> is represented by a heap handle. It stores
// observable display state but never launches a shell or simulates a process.
@[heap]
pub struct Terminal implements IClone {
pub mut:
	id                string
	process_backed    bool
	command_label     string
	output            string
	exit_code         ?int
	complete          bool
	cwd               ?string
	output_byte_limit ?u64
	raw_output        []u8
	breadcrumb_title  string
	exit_status       ?AcpTerminalExitStatus
	killed            bool
	user_stopped      bool
	legacy_created    bool
	legacy_exited     bool
	can_cancel_value  bool
	meta              ?Metadata
	output_meta       ?Metadata
	backend           &ProcessTerminal = &ProcessTerminal{}
}

pub fn (terminal &Terminal) is_process_backed() bool { return terminal.process_backed }

pub fn (mut terminal Terminal) update_command_label(label string, mut cx App) {
	terminal.command_label = label
	cx.notify()
}

pub fn (terminal &Terminal) to_markdown(cx &App) string {
	return '```sh\n${terminal.command_label}\n${terminal.output}\n```'
}

// Diff rendering is an external-module adapter. The source text is retained;
// syntax highlighting and editor buffer attachment need the full Zed modules.
@[heap]
pub struct Diff implements IClone {
pub mut:
	path      string
	old_text  ?string
	new_text  string
	finalized bool
}

pub fn new_finalized_diff(path string, old_text ?string, new_text string, registry &LanguageRegistry) &Diff {
	return &Diff{ path: path, old_text: old_text, new_text: new_text, finalized: true }
}

pub fn (diff &Diff) to_markdown(cx &App) string {
	return '### ${diff.path}\n\n```\n${diff.new_text}\n```'
}

pub struct DiffPatch implements IClone {
pub mut:
	fallback ?&Markdown
	changes  []AcpDiffChange
}

pub fn new_diff_patch(source &AcpDiff, registry &LanguageRegistry, mut cx App) DiffPatch {
	return DiffPatch{
		fallback: new_markdown(tool_patch_preview(source))
		changes:  source.changes.clone()
	}
}

pub fn diff_change_label(change &AcpDiffChange) string {
	if old_path := change.old_path {
		if old_path != change.path { return '${change.operation}: ${old_path} → ${change.path}' }
	}
	return '${change.operation}: ${change.path}'
}

pub struct AcpContent implements IClone {
pub mut:
	content AcpContentBlock
	meta    ?Metadata
}

// content::from_v1 boundary: ACP scalar records use the common v2 shape here.
// Unknown block/resource variants remain errors, as in the omitted converter.
fn acp_content_from_v1(block &AcpContentBlock) !AcpContentBlock {
	if block.kind == .other { return error('unsupported v1 content block variant') }
	if block.kind == .resource && block.resource.kind == .other {
		return error('unsupported v1 embedded resource variant')
	}
	return block.clone()
}

pub struct PermissionResponseTask implements IClone {
pub mut:
	slot &PermissionResponseSender = &PermissionResponseSender{}
	task Task
}

pub fn (response &PermissionResponseTask) legacy_outcome() ?RequestPermissionOutcome {
	if outcome := response.slot.response { return outcome.clone() }
	if response.slot.closed { return RequestPermissionOutcome{ kind: .cancelled } }
	return none
}

pub fn (response &PermissionResponseTask) generic_outcome() ?AcpRequestPermissionOutcome {
	if outcome := response.slot.generic_response { return outcome.clone() }
	if response.slot.closed { return AcpRequestPermissionOutcome{ cancelled: true } }
	return none
}

pub fn (options &PermissionOptions) option_for_id(id string) ?PermissionOption {
	if options.kind == .flat {
		for option in options.options { if option.id == id { return option.clone() } }
	} else {
		for choice in options.choices {
			if choice.allow.id == id { return choice.allow.clone() }
			if choice.deny.id == id { return choice.deny.clone() }
		}
	}
	return none
}

pub struct AcpToolCallContentChunk implements IClone {
pub mut:
	tool_call_id string
	content      AcpToolCallContent
	meta         ?Metadata
}
