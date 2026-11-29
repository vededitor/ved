// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

import rand

pub struct Duration {
pub mut:
	seconds     u64
	nanoseconds u32
}

pub fn Duration.from_milliseconds(milliseconds i64) Duration {
	value := if milliseconds < 0 { u64(0) } else { u64(milliseconds) }
	return Duration{ seconds: value / 1000, nanoseconds: u32(value % 1000) * 1000000 }
}

pub fn (duration Duration) milliseconds() i64 {
	if duration.seconds > u64(9223372036854775807) / 1000 { return i64(9223372036854775807) }
	base := duration.seconds * 1000
	extra := u64(duration.nanoseconds / 1000000)
	if base > u64(9223372036854775807) - extra { return i64(9223372036854775807) }
	return i64(base + extra)
}

pub fn jitter_retry_delay(delay Duration) Duration {
	fraction := rand.f64() * maximum_retry_jitter_fraction
	seconds_float := (f64(delay.seconds) + f64(delay.nanoseconds) / 1000000000.0) * fraction
	jitter := duration_from_seconds_f64(seconds_float)
	seconds := jitter.seconds
	combined_nanos := u64(delay.nanoseconds) + u64(jitter.nanoseconds)
	carry := combined_nanos / 1000000000
	maximum := ~u64(0)
	if delay.seconds > maximum - seconds || delay.seconds + seconds > maximum - carry {
		return Duration{ seconds: maximum, nanoseconds: 999999999 }
	}
	return Duration{ seconds: delay.seconds + seconds + carry, nanoseconds: u32(combined_nanos % 1000000000) }
}

pub fn jitter_retry_delay_ms(delay i64) i64 {
	return jitter_retry_delay(Duration.from_milliseconds(delay)).milliseconds()
}

pub fn SkillLoadingIssueData.from_load_error(load_error SkillLoadError) SkillLoadingIssueData {
	return SkillLoadingIssueData{ path: load_error.path.clone(), message: load_error.message.clone(), kind: .load_failed }
}

pub fn SkillLoadingIssueData.from_load_warning(skill &Skill, warning &SkillLoadWarning) SkillLoadingIssueData {
	return SkillLoadingIssueData{ path: skill.skill_file_path.clone(), message: warning.message(), kind: .description_too_long }
}

pub fn SkillLoadingIssueData.catalog_budget_exceeded(path string, message string) SkillLoadingIssueData {
	return SkillLoadingIssueData{ path: path.clone(), message: message.clone(), kind: .catalog_budget_exceeded }
}

pub fn NativeAvailableSkill.from_skill(skill &Skill) NativeAvailableSkill {
	mut warning := ?string(none)
	if skill.load_warnings.len > 0 { warning = skill.load_warnings[0].message() }
	return NativeAvailableSkill{ name: skill.name.clone(), description: skill.description.clone(), source: skill.source.display_label(), skill_file_path: skill.skill_file_path.clone(), warning: warning }
}

pub fn NativeAgent.new_agent(thread_store ThreadStore, templates Templates, fs_id u64, mut cx NativeContext) &NativeAgent {
	$if !ownership ? {
		$compile_error('Build nativeagent with V -ownership; see scripts/build.sh')
	}
	cx.logs << 'Creating new NativeAgent'
	agent_id := cx.allocate_id()
	subscriptions := [
		'language_model_registry',
		'app_quit',
		'release',
	]
	// Install the registry subscription before provider authentication can emit
	// model updates. The host delivers callbacks after this constructor returns.
	for subscription in subscriptions {
		cx.request(HostRequest{
			agent_id: agent_id
			kind:     'subscribe_native_agent'
			payload:  {
				'event': subscription.clone()
			}
		})
	}
	if !cx.catalog_host.skill_index_initialized {
		cx.catalog_host.skill_index = SkillIndex{}
		cx.catalog_host.skill_index_initialized = true
	}
	mut agent := &NativeAgent{ id: agent_id, thread_store: thread_store, templates: templates.clone(), fs_id: fs_id, models: LanguageModels.new_models(mut cx), skills_state: .idle, subscriptions: subscriptions.clone() }
	cx.agents[agent.id] = agent
	return agent
}

pub fn (mut agent NativeAgent) on_release(mut cx NativeContext) {
	for project_id, _ in agent.projects {
		cx.catalog_host.skill_index.remote_global_skills.delete(project_id)
	}
	// Removing the weak-handle registry entry makes late entity upgrades fail.
	cx.agents.delete(agent.id)
}

pub fn (mut agent NativeAgent) set_sibling_thread_host(host_id u64) {
	agent.sibling_thread_host = host_id
}

pub fn (agent &NativeAgent) sibling_thread_host_id() ?u64 { return agent.sibling_thread_host }

pub fn (agent &NativeAgent) language_models() LanguageModels { return agent.models.clone() }

pub fn mcp_annotations_to_acp(annotations ?Annotations) ?Annotations {
	if value := annotations { return value.clone() }
	return none
}

pub fn mcp_message_content_to_acp_content_block(content McpMessageContent) ContentBlock {
	annotations := mcp_annotations_to_acp(content.annotations)
	match content.kind {
		.text {
			return ContentBlock{ kind: .text, text: content.text.clone(), annotations: annotations }
		}
		.image {
			return ContentBlock{ kind: .image, data: content.data.clone(), mime_type: content.mime_type.clone(), has_mime_type: true, annotations: annotations }
		}
		.audio {
			return ContentBlock{ kind: .audio, data: content.data.clone(), mime_type: content.mime_type.clone(), has_mime_type: true, annotations: annotations }
		}
		.resource {
			mut block := ContentBlock{ kind: .resource_link, uri: content.resource.uri.clone(), name: content.resource.uri.clone(), annotations: annotations }
			if mime := content.resource.mime_type {
				block.mime_type = mime.clone()
				block.has_mime_type = true
			}
			return block
		}
	}
}
