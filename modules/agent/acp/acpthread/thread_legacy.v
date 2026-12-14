// SPDX-License-Identifier: GPL-3.0-or-later
// acp_thread.rs:5126-5352. Typed v1 session-update dispatch.
module acpthread

import json2
import modules.agent.acp.acpconfigoptions

pub enum AcpSessionUpdateKind {
	user_message_chunk
	agent_message_chunk
	agent_thought_chunk
	tool_call
	tool_call_update
	compaction_update
	compaction_summary_chunk
	plan
	plan_update
	plan_removed
	notice
	session_info_update
	available_commands_update
	current_mode_update
	config_option_update
	usage_update
	session_message
	session_message_chunk
	other
}

// The schema/conversion modules are external dependencies. Their adapter exposes
// v1 IDs and converted content with the same owning V representations as v2.
pub struct AcpSessionUpdate {
pub mut:
	kind                     AcpSessionUpdateKind
	message_id               ?string
	content                  AcpContentBlock
	tool_call                AcpToolCallV1
	tool_call_update         AcpToolCallUpdateV1
	compaction_update        AcpCompactionUpdate
	compaction_summary_chunk AcpCompactionSummaryChunk
	plan                     AcpPlan
	plan_update              AcpPlanUpdate
	plan_id                  string
	notice                   AcpNotice
	session_info_update      AgentSessionInfoUpdate
	available_commands       []AcpAvailableCommand
	current_mode_id          string
	config_options           []json2.Any
	usage_update             AcpUsageUpdate
	usage_meta               ?Metadata
	session_message          AcpSessionMessage
	session_message_chunk    AcpSessionMessageChunk
}

// Source rationale (acp_thread.rs:5177-5179):
// We optimistically add the full user prompt before calling `prompt`.
// Some ACP servers echo user chunks back over updates. Skip echoed
// chunks only when they match the local optimistic message.
// Source rationale (acp_thread.rs:5289-5289):
// v1 has no way to clear the cost, so a missing cost leaves it unchanged.
pub fn (mut t AcpThread) handle_session_update(source AcpSessionUpdate, mut cx App) ! {
	mut update := source
	// External v1 conversion rejects unsupported content before changing history.
	match update.kind {
		.user_message_chunk, .agent_message_chunk, .agent_thought_chunk {
			update.content = acp_content_from_v1(&update.content)!
		}
		.compaction_summary_chunk {
			update.compaction_summary_chunk.content = acp_content_from_v1(&update.compaction_summary_chunk.content)!
		}
		.session_message_chunk {
			update.session_message_chunk.content = acp_content_from_v1(&update.session_message_chunk.content)!
		}
		.session_message {
			if update.session_message.content.state == .value {
				mut converted := []AcpContentBlock{}
				for block in update.session_message.content.value {
					converted << acp_content_from_v1(&block)!
				}
				update.session_message.content.value = converted
			}
		}
		.compaction_update {
			if update.compaction_update.summary.state == .value {
				mut converted := []AcpContentBlock{}
				for block in update.compaction_update.summary.value {
					converted << acp_content_from_v1(&block)!
				}
				update.compaction_update.summary.value = converted
			}
		}
		else {}
	}
	match update.kind {
		.user_message_chunk {
			// The full prompt is optimistically added before prompt(). Some servers
			// echo chunks; skip only chunks matching that local optimistic message.
			mut already_in_user_message := false
			i := t.entries.len - 1
			if i >= 0 && t.entries[i].kind == .user_message && t.entries[i].user.identity.kind == .legacy {
				already_in_user_message = t.entries[i].user.is_optimistic && update.content in t.entries[i].user.content.source_blocks()
					&& can_merge_message_chunks(t.entries[i].user.identity.id, update.message_id)
				if already_in_user_message && t.entries[i].user.identity.id == none {
					t.entries[i].user.identity.id = update.message_id
				}
			}
			if !already_in_user_message {
				t.push_user_content_block_from_agent(update.message_id, update.content, mut cx)
			}
		}
		.agent_message_chunk {
			t.push_assistant_content_block_with_message_id(update.message_id, update.content, false, false, mut cx)
		}
		.agent_thought_chunk {
			t.push_assistant_content_block_with_message_id(update.message_id, update.content, true, false, mut cx)
		}
		.tool_call { t.upsert_tool_call(update.tool_call, mut cx)! }
		.tool_call_update {
			t.update_tool_call(ToolCallUpdate{ kind: .v1, v1: update.tool_call_update }, mut cx)!
		}
		.compaction_update {
			metadata := MetadataUpdate{ version: .v1, patch: update.compaction_update.meta }
			t.upsert_context_compaction_update_inner(update.compaction_update.clone(), metadata, mut cx)
		}
		.compaction_summary_chunk {
			t.append_context_compaction_summary(update.compaction_summary_chunk, mut cx)
		}
		.plan { t.update_plan(update.plan, mut cx)! }
		.plan_update { t.apply_v1_plan_update(update.plan_update, mut cx)! }
		.plan_removed { t.remove_plan(plan_id_from_v1(update.plan_id), mut cx) }
		.notice { t.push_notice(update.notice, mut cx) }
		.session_info_update {
			update.session_info_update.version = .v1
			if update.session_info_update.meta.state == .null {
				update.session_info_update.meta.state = .undefined
			}
			t.update_session_info(&update.session_info_update, mut cx)
		}
		.available_commands_update {
			t.update_available_commands(update.available_commands, mut cx)
		}
		.current_mode_update {
			cx.emit(AcpThreadEvent{ kind: .mode_updated, id: update.current_mode_id })
		}
		.config_option_update {
			cx.emit(AcpThreadEvent{ kind: .config_options_updated, config_options: acpconfigoptions.from_v1(&update.config_options)! })
		}
		.usage_update {
			// V1 metadata describes this report, not a patch to the previous one.
			t.usage_meta = update.usage_meta
			// V1 cannot clear cost. Missing cost leaves the previous cost unchanged.
			mut usage := update.usage_update
			usage.meta = Patch[Metadata]{}
			if usage.cost.state == .null { usage.cost.state = .undefined }
			t.update_usage(&usage, mut cx)
		}
		.session_message {
			t.upsert_session_message_inner(update.session_message.clone(), .v1, mut cx)!
		}
		.session_message_chunk {
			t.append_session_message_chunk(update.session_message_chunk, mut cx)!
		}
		.other {}
	}
}
