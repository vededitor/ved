// SPDX-License-Identifier: GPL-3.0-or-later
// Placeholder data/contracts for connection.rs, submission.rs, GPUI and ACP.
module acpthread

pub enum SubmissionTransport {
	completion
	receipt
	agent_owned
}

pub enum SubmissionState {
	pending
	accepted
	disconnected
	completed
	failed
	cancelled
}

pub enum SubmissionResponseKind {
	accepted
	legacy_completed
}

pub struct AcpPromptResponse implements IClone {
pub mut:
	message_id  string
	meta        ?Metadata
	stop_reason AcpStopReason
	usage       ?AcpUsage
}

pub struct SubmissionResponse implements IClone {
pub mut:
	kind     SubmissionResponseKind
	response AcpPromptResponse
}

pub struct SubmissionRecord implements IClone {
pub mut:
	id            u64
	content       []AcpContentBlock
	state         SubmissionState
	receipt       ?AcpPromptResponse
	echoed        bool
	error_message string
	task          Task
}

pub fn (r &SubmissionRecord) is_unsettled() bool {
	return r.state == .pending || (r.state == .accepted && !r.echoed)
}

pub fn (r &SubmissionRecord) is_recoverable() bool {
	return r.is_unsettled() || r.state in [.failed, .cancelled, .disconnected]
}

pub struct Submission implements IClone {
pub mut:
	id   u64
	task Task
}

pub struct ReceiptSubmission implements IClone {
pub mut:
	task    Task
	applied ?u64
}

pub struct SessionSubmissions implements IClone {
pub mut:
	transport SubmissionTransport
	records   []SubmissionRecord
	next_id   u64
	latest_id ?u64
}

pub fn (s &SessionSubmissions) get(id u64) ?SubmissionRecord {
	for record in s.records { if record.id == id { return record.clone() } }
	return none
}

pub fn (s &SessionSubmissions) has_unsettled() bool {
	for record in s.records { if record.is_unsettled() { return true } }
	return false
}

pub fn (s &SessionSubmissions) pending_receipt_ids() []u64 {
	mut ids := []u64{}
	for record in s.records { if record.state == .pending { ids << record.id } }
	return ids
}

pub fn (s &SessionSubmissions) recoverable() []SubmissionRecord {
	mut records := []SubmissionRecord{}
	if s.transport == .receipt {
		for record in s.records { if record.is_recoverable() { records << record.clone() } }
	}
	return records
}

pub fn (mut s SessionSubmissions) register(content []AcpContentBlock) u64 {
	s.next_id++
	s.latest_id = s.next_id
	s.records << SubmissionRecord{ id: s.next_id, content: content }
	return s.next_id
}

pub fn (mut s SessionSubmissions) forget(id u64) bool {
	for i, record in s.records {
		if record.id == id {
			s.records.delete(i)
			return true
		}
	}
	return false
}

pub fn (mut s SessionSubmissions) observe_echo(message_id string) []u64 {
	mut changed := []u64{}
	for mut record in s.records {
		if receipt := record.receipt {
			if receipt.message_id == message_id && !record.echoed {
				record.echoed = true
				changed << record.id
			}
		}
	}
	return changed
}

pub fn (mut s SessionSubmissions) disconnect() []u64 {
	mut changed := []u64{}
	if s.transport != .receipt { return changed }
	for mut record in s.records {
		if record.is_unsettled() {
			record.state = .disconnected
			changed << record.id
		}
	}
	return changed
}

pub struct AcpPromptCapabilities implements IClone {
pub mut:
	image            bool
	audio            bool
	embedded_context bool
}

pub struct AcpAvailableCommand implements IClone {
pub mut:
	name        string
	description string
	meta        ?Metadata
}

pub struct AcpSessionConfigOption implements IClone {
pub mut:
	id    string
	value string
}

pub struct AcpNotice implements IClone {
pub mut:
	title string
	severity string = 'info'
	description ?string
	message string
	meta    ?Metadata
}

pub struct AcpCost implements IClone {
pub mut:
	amount   f64
	currency string
	meta     ?Metadata
}

pub struct AcpUsageUpdate implements IClone {
pub mut:
	used u64
	size u64
	cost Patch[AcpCost]
	meta Patch[Metadata]
}

pub struct AgentSessionInfo implements IClone {
pub mut:
	session_id string
	work_dirs  ?[]string
	title      ?string
	updated_at ?string
	created_at ?string
	meta       ?Metadata
}

pub struct AgentSessionInfoUpdate implements IClone {
pub mut:
	version    ProtocolVersion = .v2
	title      Patch[string]
	work_dirs  Patch[[]string]
	updated_at Patch[string]
	created_at Patch[string]
	meta       Patch[Metadata]
}

pub struct SubagentAssociation implements IClone {
pub mut:
	can_cancel  bool
	title       ?string
	description ?string
	work_dirs   ?[]string
}

pub struct AcpSubagentUpdate implements IClone {
pub mut:
	can_cancel  Patch[bool]
	title       Patch[string]
	description Patch[string]
	work_dirs   Patch[[]string]
}

pub struct AgentConnection implements IClone {
pub mut:
	telemetry_id                          string
	transport                             SubmissionTransport
	supports_truncate                     bool
	supports_set_title                    bool
	supports_retry                        bool
	client_user_message_ids               bool
	answers_permission_requests_on_cancel bool = true
	announces_subagents                   bool
	connected                             bool
}

pub fn (c &AgentConnection) validate_prompt_content(_content &[]AcpContentBlock) ! {
	if !c.connected { return error('external AgentConnection is not connected') }
}

pub fn (c &AgentConnection) request(operation string, mut cx App) !Task {
	if !c.connected { return error('external AgentConnection is not connected: ${operation}') }
	return cx.queue_task(operation)
}

pub struct ListOffset {
pub mut:
	item_ix        int
	offset_in_item f32
}

pub struct TextEdit implements IClone {
pub mut:
	start       Point
	end         Point
	replacement string
}

// Collaborative buffer anchors and text_diff belong to another module. The
// adapter must use the old snapshot's anchors; a blind overwrite is not valid.
pub fn text_diff_external(_before &BufferSnapshot, _after string) ![]TextEdit {
	return error('external language.text_diff is not connected')
}

pub fn apply_buffer_edits_external(_buffer &Buffer, _edits &[]TextEdit) !Buffer {
	return error('external language.Buffer.edit is not connected')
}
