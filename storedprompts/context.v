// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

import sync.arc

pub const rules_file_names = ['.rules', '.cursorrules', '.windsurfrules', '.clinerules',
	'.github/copilot-instructions.md', 'AGENT.md', 'AGENTS.md', 'CLAUDE.md', 'GEMINI.md']

// Shape of the agent_skills sibling's catalog-only summary.
pub struct SkillSummary implements IClone {
pub:
	name        string
	description string
	location    string
}

pub struct RulesFileContext implements IClone {
pub:
	path_in_worktree arc.Arc[string]
	text             string
	// This used for opening rules files. TODO: Since it isn't related to prompt templating, this
	// should be moved elsewhere.
	project_entry_id u64
}

// The private zero-or-one container preserves Option's states without copying
// an owning Option payload while reading it through an immutable context.
pub struct OptionalRulesFile implements IClone {
	entries []RulesFileContext
}

pub fn rules_file(value RulesFileContext) OptionalRulesFile {
	return OptionalRulesFile{ entries: [value] }
}

pub fn (rules &OptionalRulesFile) has_value() bool { return rules.entries.len == 1 }

pub struct WorktreeContext implements IClone {
pub:
	root_name  string
	abs_path   arc.Arc[string]
	rules_file OptionalRulesFile
}

pub struct ProjectContext implements IClone {
	skill_summaries   []SkillSummary
	has_skill_catalog bool
pub:
	worktrees []WorktreeContext
	// Whether any worktree has a rules_file. Provided as a field because handlebars can't do this.
	has_rules bool
	os        string
	arch      string
}

pub fn native_os() string {
	$if macos {
		return 'macos'
	}
	$if windows {
		return 'windows'
	}
	$if android {
		return 'android'
	}
	$if linux {
		return 'linux'
	}
	$if freebsd {
		return 'freebsd'
	}
	$if openbsd {
		return 'openbsd'
	}
	$if netbsd {
		return 'netbsd'
	}
	$if ios {
		return 'ios'
	}
	return 'unknown'
}

pub fn native_arch() string {
	$if amd64 {
		return 'x86_64'
	}
	$if arm64 {
		return 'aarch64'
	}
	$if i386 {
		return 'x86'
	}
	$if arm32 {
		return 'arm'
	}
	return 'unknown'
}

pub fn new_project_context(worktrees []WorktreeContext) ProjectContext {
	mut has_rules := false
	for index in 0 .. worktrees.len {
		if worktrees[index].rules_file.has_value() {
			has_rules = true
			break
		}
	}
	return ProjectContext{ worktrees: worktrees, has_rules: has_rules, os: native_os(), arch: native_arch() }
}

// Hidden skills (disable_model_invocation: true) and any skills dropped to fit
// the catalog description budget are excluded upstream by select_catalog_skills
// in agent.rs, which already returns only catalog SkillSummary values.
pub fn (context ProjectContext) with_skills(skills []SkillSummary) ProjectContext {
	has_skills := skills.len > 0
	return ProjectContext{ worktrees: context.worktrees, has_rules: context.has_rules, os: context.os, arch: context.arch, skill_summaries: skills, has_skill_catalog: has_skills }
}

// Keep a direct reference to the context so ownership checking sees the
// catalog's owner even when an interior array reference is promoted by V.
pub struct Skills['a] {
	owner &'a ProjectContext
}

pub fn (context &'a ProjectContext) skills['a]() Skills['a] { return Skills['a]{ owner: context } }

pub fn (skills &Skills['a]) len['a]() int { return skills.owner.skill_summaries.len }

// Return an explicit owned item copy. V currently permits an interior element
// reference to escape through a second accessor even with a named owner view.
pub fn (skills &Skills['a]) get['a](index int) SkillSummary {
	return skills.owner.skill_summaries[index].clone()
}

pub fn (context &ProjectContext) has_skills() bool { return context.has_skill_catalog }

pub struct ContentPromptDiagnosticContext implements IClone {
pub:
	line_number   u64
	error_message string
	code_content  string
}

pub struct ContentPromptContext implements IClone {
pub:
	content_type      string
	language_name     ?string
	is_insert         bool
	is_truncated      bool
	document_content  string
	user_prompt       string
	rewrite_section   ?string
	diagnostic_errors []ContentPromptDiagnosticContext
}

pub struct ContentPromptContextV2 implements IClone {
pub:
	content_type      string
	language_name     ?string
	is_truncated      bool
	document_content  string
	rewrite_section   string
	diagnostic_errors []ContentPromptDiagnosticContext
}

pub struct TerminalAssistantPromptContext implements IClone {
pub:
	os                string
	arch              string
	shell             ?string
	working_directory ?string
	latest_output     []string
	user_prompt       string
}
