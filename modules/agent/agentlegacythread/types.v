// SPDX-License-Identifier: GPL-3.0-or-later
module agentlegacythread

import modules.llm.languagemodelcore as model
import modules.llm.providers.openaiclient as wire
import sync.arc

$if !ownership ? { $compile_error('agentlegacythread requires V -ownership') }

pub const version = '0.2.0'
pub const version_v0_1_0 = '0.1.0'
pub type MessageId = u64
pub type TokenUsage = model.TokenUsage
pub enum Role { user assistant system }
pub enum DetailedSummaryKind { not_generated generating generated }

pub struct DetailedSummaryState implements IClone {
pub:
	kind DetailedSummaryKind
	// An owned zero-or-one shared string represents the Generated payload.
	text []model.SharedString
}

pub struct DateTime implements Copy { pub: seconds i64 nanoseconds u32 }
pub struct ProjectSnapshot implements IClone { pub: data wire.JsonValue }
pub struct ToolResultContent implements IClone { pub: data wire.JsonValue }

pub struct SerializedThread implements Owned {
pub mut:
	version string
	summary model.SharedString @[required]
	updated_at DateTime
	messages []SerializedMessage
	initial_project_snapshot []arc.Arc[ProjectSnapshot]
	cumulative_token_usage TokenUsage
	request_token_usage []TokenUsage
	detailed_summary_state DetailedSummaryState
	model []SerializedLanguageModel
	tool_use_limit_reached bool
	profile []model.SharedString
}

pub struct SerializedLanguageModel implements IClone { pub: provider string model string }

pub struct SerializedThreadV0_1_0 implements Owned {
pub:
	// The structure did not change, so we are reusing the latest SerializedThread.
	// When making the next version, make sure this points to SerializedThreadV0_2_0
	saved SerializedThread @[required]
}

pub enum SegmentKind { text thinking redacted_thinking }
pub struct SerializedMessageSegment implements IClone {
pub:
	kind SegmentKind
	text string
	signature ?string
	data string
}

pub struct SerializedMessage implements IClone {
pub:
	id MessageId
	role Role
	segments []SerializedMessageSegment
	tool_uses []SerializedToolUse
pub mut:
	tool_results []SerializedToolResult
pub:
	context string
	creases []SerializedCrease
	is_hidden bool
}

pub struct SerializedToolUse implements IClone {
pub:
	id model.LanguageModelToolUseId @[required]
	name model.SharedString @[required]
	input wire.JsonValue
}

pub struct SerializedToolResult implements IClone {
pub:
	tool_use_id model.LanguageModelToolUseId @[required]
	is_error bool
	content ToolResultContent
	// None and Some(JSON null) remain distinct in memory, as in Rust.
	output []wire.JsonValue
}

pub struct LegacySerializedThread implements Owned {
pub:
	summary model.SharedString @[required]
	updated_at DateTime
	messages []LegacySerializedMessage
	initial_project_snapshot []arc.Arc[ProjectSnapshot]
}

pub struct LegacySerializedMessage implements IClone {
pub:
	id MessageId
	role Role
	text string
	tool_uses []SerializedToolUse
	tool_results []SerializedToolResult
}

pub struct SerializedCrease implements IClone {
pub:
	start u64
	end u64
	icon_path model.SharedString @[required]
	label model.SharedString @[required]
}

// Foreign serde implementations are explicit boundaries. The local record,
// enum, default, optional-field and version logic lives in serialization.v.
pub interface Codecs {
	decode_datetime(&string) !DateTime
	encode_datetime(DateTime) !string
	decode_project_snapshot(&wire.JsonValue) !ProjectSnapshot
	encode_project_snapshot(&ProjectSnapshot) !wire.JsonValue
	decode_tool_result_content(&wire.JsonValue) !ToolResultContent
	encode_tool_result_content(&ToolResultContent) !wire.JsonValue
}

pub struct MissingCodecs {}
pub fn (_ MissingCodecs) decode_datetime(_ &string) !DateTime { return error('chrono DateTime<Utc> serde adapter is not connected') }
pub fn (_ MissingCodecs) encode_datetime(_ DateTime) !string { return error('chrono DateTime<Utc> serde adapter is not connected') }
pub fn (_ MissingCodecs) decode_project_snapshot(_ &wire.JsonValue) !ProjectSnapshot { return error('ProjectSnapshot serde adapter is not connected') }
pub fn (_ MissingCodecs) encode_project_snapshot(_ &ProjectSnapshot) !wire.JsonValue { return error('ProjectSnapshot serde adapter is not connected') }
pub fn (_ MissingCodecs) decode_tool_result_content(_ &wire.JsonValue) !ToolResultContent { return error('LanguageModelToolResultContent serde adapter is not connected') }
pub fn (_ MissingCodecs) encode_tool_result_content(_ &ToolResultContent) !wire.JsonValue { return error('LanguageModelToolResultContent serde adapter is not connected') }
