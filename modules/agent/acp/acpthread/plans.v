// Translation of crates/acp_thread/src/acp_thread.rs:3557-3844.
// RunningTurn is defined with the translated thread/task runtime.
module acpthread

import os
import strconv
import time

pub enum PlanIdentityKind {
	legacy
	keyed
}

pub struct PlanIdentity implements IClone {
pub:
	kind PlanIdentityKind
	id   string
}

pub fn (self &PlanIdentity) key() string {
	return if self.kind == .legacy { 'legacy' } else { 'keyed:' + self.id }
}

pub struct Plan implements IClone {
pub mut:
	content     PlanContent
	meta        ?Metadata
	update_meta ?Metadata
	// Orders plans by their last meaningful change, so removing the visible plan can
	// fall back to the next most recently changed one.
	last_changed u64
}

pub enum PlanContentKind {
	items
	markdown
}

pub struct PlanContent implements IClone {
pub mut:
	kind     PlanContentKind
	items    []PlanEntry
	markdown ?&Markdown
	// The file the agent keeps this plan in. `markdown` is the plan to show either way.
	path ?string
}

pub struct PlanContentUpdate implements IClone {
pub mut:
	kind    PlanContentKind
	entries []AcpPlanEntry
	content string
	path    ?string
}

pub struct PlanStats implements IClone {
pub mut:
	in_progress_entry ?PlanEntry
	pending           u32
	completed         u32
	cancelled         u32
}

pub fn (self &Plan) is_empty(cx &App) bool {
	if self.content.kind == .items { return self.content.items.len == 0 }
	if markdown := self.content.markdown { return markdown.text.trim_space() == '' }
	return true
}

// Structured entries for item-based plans. Markdown plans have none.
pub fn (self &Plan) entries() []PlanEntry {
	if self.content.kind == .items { return self.content.items.clone() }
	return []PlanEntry{}
}

pub fn (self &Plan) stats() PlanStats {
	mut stats := PlanStats{}
	for entry in self.entries() {
		match entry.source.status {
			.in_progress {
				if stats.in_progress_entry == none { stats.in_progress_entry = entry.clone() }
				stats.pending++
			}
			.completed { stats.completed++ }
			.cancelled { stats.cancelled++ }
			else { stats.pending++ }
		}
	}
	return stats
}

pub fn (mut self Plan) replace(update PlanContentUpdate, meta ?Metadata, update_meta ?Metadata, mut cx App) bool {
	mut changed := false
	if self.content.kind == .items && update.kind == .items {
		changed = replace_plan_entries(mut self.content.items, update.entries.clone(), mut cx)
	} else if self.content.kind == .markdown && update.kind == .markdown {
		if mut markdown := self.content.markdown {
			content_changed := markdown.text != update.content
			if content_changed {
				update_markdown_in_place(mut markdown, update.content.clone(), mut cx)
			}
			path_changed := self.content.path != update.path
			self.content.path = update.path
			changed = content_changed || path_changed
		} else {
			self.content.markdown = new_markdown(update.content.clone())
			self.content.path = update.path
			changed = true
		}
	} else if update.kind == .items {
		mut entries := []PlanEntry{cap: update.entries.len}
		for source in update.entries { entries << PlanEntry.new(source.clone(), mut cx) }
		self.content = PlanContent{ kind: .items, items: entries }
		changed = true
	} else {
		self.content = PlanContent{ kind: .markdown, markdown: new_markdown(update.content.clone()), path: update.path }
		changed = true
	}
	self.meta = meta
	self.update_meta = update_meta
	return changed
}

pub fn replace_plan_entries(mut old_entries []PlanEntry, entries []AcpPlanEntry, mut cx App) bool {
	mut changed := old_entries.len != entries.len
	shared_length := if old_entries.len < entries.len { old_entries.len } else { entries.len }
	for index in 0 .. shared_length {
		old := &old_entries[index].source
		new := &entries[index]
		if old.content != new.content || old.priority != new.priority || old.status != new.status || old.priority_other != new.priority_other || old.status_other != new.status_other {
			changed = true
		}
	}
	new_length := entries.len
	for index in 0 .. shared_length {
		if old_entries[index].source.content != entries[index].content {
			mut markdown := old_entries[index].content
			update_markdown_in_place(mut markdown, entries[index].content.clone(), mut cx)
		}
		old_entries[index].source = entries[index].clone()
	}
	for index in shared_length .. entries.len {
		old_entries << PlanEntry.new(entries[index].clone(), mut cx)
	}
	old_entries.trim(new_length)
	return changed
}

pub struct PlanEntry implements IClone {
pub mut:
	source  AcpPlanEntry
	content &Markdown = &Markdown{}
}

pub fn PlanEntry.new(source AcpPlanEntry, mut cx App) PlanEntry {
	return PlanEntry{ content: new_markdown(source.content.clone()), source: source }
}

pub fn plan_id_from_v1(plan_id string) string { return plan_id }

pub fn plan_entry_from_v1(entry AcpPlanEntry) !AcpPlanEntry {
	priority := match entry.priority {
		.high { AcpPlanEntryPriority.high }
		.medium { AcpPlanEntryPriority.medium }
		.low { AcpPlanEntryPriority.low }
		// V2 preserves future wire names through its Other variant.
		.other { AcpPlanEntryPriority.other }
	}
	status := match entry.status {
		.pending { AcpPlanEntryStatus.pending }
		.in_progress { AcpPlanEntryStatus.in_progress }
		.completed { AcpPlanEntryStatus.completed }
		else { entry.status }
	}
	return AcpPlanEntry{ content: entry.content.clone(), priority: priority, status: status, priority_other: entry.priority_other.clone(), status_other: entry.status_other.clone(), meta: entry.meta }
}

pub struct TokenUsage implements IClone {
pub mut:
	max_tokens        u64
	used_tokens       u64
	input_tokens      u64
	output_tokens     u64
	max_output_tokens ?u64
}

pub struct SessionCost implements IClone {
pub mut:
	amount   f64
	currency string
	meta     ?Metadata
}

pub const token_usage_warning_threshold = f32(0.8)

pub fn (self &TokenUsage) ratio() TokenUsageRatio {
	mut warning_threshold := token_usage_warning_threshold
	$if !prod {
		if environment := os.getenv_opt('ZED_THREAD_WARNING_THRESHOLD') {
			warning_threshold = f32(strconv.atof64(environment) or { panic(err) })
		}
	}
	// When the maximum is unknown because there is no selected model,
	// avoid showing the token limit warning.
	if self.max_tokens == 0 { return .normal }
	if self.used_tokens >= self.max_tokens { return .exceeded }
	if f32(self.used_tokens) / f32(self.max_tokens) >= warning_threshold { return .warning }
	return .normal
}

pub enum TokenUsageRatio {
	normal
	warning
	exceeded
}

pub struct RetryStatus implements IClone {
pub mut:
	last_error   string
	attempt      int
	max_attempts int
	started_at   time.Time
	duration     time.Duration
	meta         ?Metadata
}

pub const refusal_fallback_model_meta_key = 'refusal_fallback_model'

pub fn meta_with_refusal_fallback(model_name string) Metadata {
	return Metadata{
		values: {
			refusal_fallback_model_meta_key: JsonValue(model_name)
		}
	}
}

pub fn refusal_fallback_model_from_meta(meta ?Metadata) ?string {
	return meta_string(meta, refusal_fallback_model_meta_key)
}

pub fn stop_reason_from_v1(reason &AcpStopReason) ?AcpStopReason {
	return match *reason {
		.end_turn { AcpStopReason.end_turn }
		.max_tokens { AcpStopReason.max_tokens }
		.max_turn_requests { AcpStopReason.max_turn_requests }
		.refusal { AcpStopReason.refusal }
		.cancelled { AcpStopReason.cancelled }
		else { none }
	}
}
