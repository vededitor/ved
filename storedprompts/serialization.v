// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

import json2

struct RulesTemplateData {
	path_in_worktree string
	text             string
}

struct WorktreeTemplateData {
	root_name  string
	abs_path   string
	rules_file ?RulesTemplateData
}

struct ProjectTemplateData {
	worktrees  []WorktreeTemplateData
	has_rules  bool
	os         string
	arch       string
	skills     []SkillSummary
	has_skills bool
}

// Preserve the Rust Serialize field names and omit project_entry_id exactly
// as its serde(skip) attribute specifies. Arc paths serialize as path text.
pub fn project_context_json(context &ProjectContext) string {
	mut worktrees := []WorktreeTemplateData{}
	for index in 0 .. context.worktrees.len {
		worktrees << worktree_template_data(&context.worktrees[index])
	}
	data := ProjectTemplateData{
		worktrees:  worktrees
		has_rules:  context.has_rules
		os:         context.os.clone()
		arch:       context.arch.clone()
		skills:     context.skill_summaries.clone()
		has_skills: context.has_skill_catalog
	}
	return json2.encode(data)
}

fn worktree_template_data(worktree &WorktreeContext) WorktreeTemplateData {
	mut rules := ?RulesTemplateData(none)
	if worktree.rules_file.has_value() {
		rules = rules_template_data(&worktree.rules_file.entries[0])
	}
	return WorktreeTemplateData{ root_name: worktree.root_name.clone(), abs_path: worktree.abs_path.get().clone(), rules_file: rules }
}

fn rules_template_data(value &RulesFileContext) RulesTemplateData {
	return RulesTemplateData{ path_in_worktree: value.path_in_worktree.get().clone(), text: value.text.clone() }
}
