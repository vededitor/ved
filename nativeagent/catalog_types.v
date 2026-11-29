// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

// Typed snapshots and completions for external project, filesystem, skills,
// context-server and trust services. Source-local decisions live in catalog_*.v.
pub const max_skill_file_size = u64(100 * 1024)
pub const max_skill_descriptions_size = 50 * 1024
pub const agents_dir_name = '.agents'
pub const skills_prefix = '.agents/skills'
pub const skill_file_name = 'SKILL.md'
pub const rules_file_rel_paths = ['.rules', '.cursorrules', '.windsurfrules', '.clinerules',
	'.github/copilot-instructions.md', 'AGENT.md', 'AGENTS.md', 'CLAUDE.md', 'GEMINI.md']

pub enum SkillSourceKind {
	built_in
	global
	project_local
}

pub struct SkillSource implements IClone {
pub mut:
	kind               SkillSourceKind
	worktree_id        u64
	worktree_root_name string
}

pub fn (source &SkillSource) precedence() int {
	return match source.kind {
		.built_in { 0 }
		.global { 1 }
		.project_local { 2 }
	}
}

pub fn (source &SkillSource) display_label() string {
	return match source.kind {
		.built_in { 'built-in' }
		.global { 'global' }
		.project_local { source.worktree_root_name.clone() }
	}
}

pub fn (source &SkillSource) scope_prefix() string {
	if source.kind == .project_local { return source.worktree_root_name.clone() }
	return ''
}

pub fn (source &SkillSource) matches_scope(scope string) bool {
	if source.kind == .project_local { return scope.len > 0 && source.worktree_root_name == scope }
	return scope.len == 0
}

pub struct SkillLoadWarning implements IClone {
pub mut:
	actual_len int
	max_len    int
}

pub fn (warning &SkillLoadWarning) message() string {
	return 'Skill description is ${warning.actual_len} characters, exceeding the ${warning.max_len}-character limit. The skill was loaded, but long descriptions may consume more model-context tokens.'
}

pub struct Skill implements IClone {
pub mut:
	name                     string
	description              string
	source                   SkillSource
	directory_path           string
	skill_file_path          string
	load_warnings            []SkillLoadWarning
	disable_model_invocation bool
	embedded_body            ?string
}

pub struct SkillSummary implements IClone {
pub mut:
	name        string
	description string
	location    string
}

pub struct SkillLoadError implements IClone {
pub mut:
	path    string
	message string
}

pub struct SkillLoadResult implements IClone {
pub mut:
	skill ?Skill
	error ?SkillLoadError
}

pub enum SkillLoadingIssueKind {
	load_failed
	description_too_long
	catalog_budget_exceeded
}

pub struct SkillLoadingIssueData implements IClone {
pub mut:
	path    string
	message string
	kind    SkillLoadingIssueKind
}

pub struct SkillLoadingIssue implements IClone {
pub mut:
	project_id u64
	path       string
	message    string
	kind       SkillLoadingIssueKind
}

pub struct SkillLoadingIssuesUpdated implements IClone {
pub mut:
	project_id u64
	issues     []SkillLoadingIssue
}

pub struct NativeAvailableSkill implements IClone {
pub mut:
	name            string
	description     string
	source          string
	skill_file_path string
	warning         ?string
}

pub struct ProjectSkillGroup implements IClone {
pub mut:
	worktree_id        u64
	worktree_root_name string
	skills             []Skill
}

pub struct SkillIndex implements IClone {
pub mut:
	global_skills        []Skill
	remote_global_skills map[u64][]Skill
	project_skills       []ProjectSkillGroup
}

pub struct WorktreeEntry implements IClone {
pub mut:
	id                 u64
	path               string
	is_dir             bool
	is_file            bool
	is_fifo            bool
	size               u64
	expansion_required bool
}

pub struct Worktree implements IClone {
pub mut:
	id            u64
	root_name     string
	abs_path      string
	visible       bool   = true
	local         bool   = true
	scan_complete bool   = true
	trusted       bool   = true
	path_style    string = 'unix'
	entries       []WorktreeEntry
}

pub struct Project implements IClone {
pub mut:
	id                      u64
	worktrees               []Worktree
	remote_global_skills    bool
	context_server_store_id u64
	path_style              string = 'unix'
	local                   bool   = true
}

pub struct RulesFileContext implements IClone {
pub mut:
	path_in_worktree string
	text             string
	project_entry_id u64
}

pub struct WorktreeContext implements IClone {
pub mut:
	root_name  string
	abs_path   string
	rules_file ?RulesFileContext
}

pub struct ProjectContext implements IClone {
pub mut:
	worktrees  []WorktreeContext
	has_rules  bool
	os         string
	arch       string
	skills     []SkillSummary
	has_skills bool
}

pub fn new_project_context(worktrees []WorktreeContext, cx &NativeContext) ProjectContext {
	mut has_rules := false
	for worktree in worktrees { if worktree.rules_file != none { has_rules = true } }
	return ProjectContext{ worktrees: worktrees.clone(), has_rules: has_rules, os: cx.catalog_host.os.clone(), arch: cx.catalog_host.arch.clone() }
}

pub fn (context &ProjectContext) with_skills(skills []SkillSummary) ProjectContext {
	return ProjectContext{ ...context, skills: skills.clone(), has_skills: skills.len > 0 }
}

pub struct PromptArgument implements IClone {
pub mut:
	name        string
	description ?string
	required    ?bool
}

pub struct ContextServerPrompt implements IClone {
pub mut:
	server_id   string
	name        string
	description ?string
	arguments   ?[]PromptArgument
}

pub struct ContextServerRegistry implements IClone {
pub mut:
	id              u64
	server_store_id u64
	prompts         []ContextServerPrompt
}

pub fn (registry &ContextServerRegistry) find_prompt(explicit_server_id ?string, name string) ?ContextServerPrompt {
	for prompt in registry.prompts {
		if prompt.name != name { continue }
		if server_id := explicit_server_id {
			if prompt.server_id != server_id { continue }
		}
		return prompt
	}
	return none
}

pub struct ProjectState implements IClone {
pub mut:
	project                 Project
	project_context         ProjectContext
	skills                  []Skill
	skill_loading_issues    []SkillLoadingIssue
	context_server_registry ContextServerRegistry
	needs_refresh           bool
	refresh_generation      u64
	maintain_task           ?u64
	subscriptions           []string
}

pub struct ProjectSkillFile implements IClone {
pub mut:
	relative_path string
	display_path  string
	size          u64
}

pub enum ProjectEventKind {
	worktree_paths_changed
	worktree_updated_entries
	global_skills_changed
	other
}

pub struct ProjectEvent implements IClone {
pub mut:
	kind          ProjectEventKind
	updated_paths []string
}

pub enum ContextServerRegistryEvent {
	tools_changed
	prompts_changed
}

pub struct AvailableCommand implements IClone {
pub mut:
	name        string
	description string
	category    string
	input_hint  ?string
}

pub enum LanguageModelEventKind {
	provider_state_changed
	thread_summary_model_changed
	other
}

pub struct LanguageModelEvent implements IClone {
pub mut:
	kind        LanguageModelEventKind
	provider_id string
}

pub enum CatalogThreadModelOperation {
	ensure_model
	refresh_model
	set_summarization_model
}

pub struct CatalogThreadModelRequest implements IClone {
pub mut:
	operation   CatalogThreadModelOperation
	thread_id   string
	provider_id string
	model       ?LanguageModel
}

pub enum CatalogOperation {
	is_global_skills_directory
	watch_global_skills_directory
	wait_worktree_scan
	expand_worktree_directory
	load_global_skills
	load_remote_global_skills
	open_buffer
	parse_skill_frontmatter
	read_local_skill_body
	load_remote_skill_file
	parse_skill_body
	subscribe_project
	subscribe_context_server_store
	subscribe_context_server_registry
	subscribe_trusted_worktrees
}

pub struct CatalogRequest implements IClone {
pub mut:
	id          u64
	agent_id    u64
	operation   CatalogOperation
	project_id  u64
	worktree_id u64
	entry_id    u64
	fs_id       u64
	path        string
	content     string
	source      SkillSource
}

pub struct CatalogBuffer implements IClone {
pub mut:
	text             string
	project_entry_id ?u64
}

// A completion contains only the result of an operation in an external module;
// continuations in this module perform the original Rust callback bodies.
pub struct CatalogCompletion implements IClone {
pub mut:
	request_id       u64
	error            ?string
	directory_exists bool
	buffer           CatalogBuffer
	skills           []SkillLoadResult
	skill            ?Skill
	text             string
	worktree         ?Worktree
}

pub enum CatalogTaskOwner {
	build
	body
}

pub struct CatalogPending implements IClone {
pub mut:
	owner          CatalogTaskOwner
	task_id        u64
	worktree_index int
	purpose        string
}

pub struct WorktreeRulesTask implements IClone {
pub mut:
	worktree_id   u64
	context       WorktreeContext
	stage         int
	request_id    u64
	selected_path string
	error         ?RulesLoadingError
}

pub struct SkillExpansion implements IClone {
pub mut:
	worktree_id u64
	stage       int
	paths       []string
	path_index  int
	request_id  u64
	done        bool
	error       ?string
}

pub struct ProjectContextBuildResult implements IClone {
pub mut:
	project_context ProjectContext
	skills          []Skill
	issues          []SkillLoadingIssueData
}

pub struct ProjectContextBuild implements IClone {
pub mut:
	id                     u64
	project                Project
	maintain               bool
	worktree_tasks         []WorktreeRulesTask
	trusted_worktree_ids   []u64
	trusted_root_names     []string
	trusted_worktree_index int
	project_stage          int
	expansion              SkillExpansion
	skill_files            []ProjectSkillFile
	skill_file_index       int
	project_request_id     u64
	current_content        string
	global_request_id      u64
	global_done            bool
	global_results         []SkillLoadResult
	project_results        []SkillLoadResult
	project_done           bool
	done                   bool
	result                 ?ProjectContextBuildResult
}

pub struct SkillBodyResolver implements IClone {
pub mut:
	project    Project
	project_id u64
	fs_id      u64
}

pub struct SkillsResolver implements IClone {
pub mut:
	agent_id   u64
	project_id u64
}

pub struct SkillBodyTask implements IClone {
pub mut:
	id         u64
	project    Project
	project_id u64
	fs_id      u64
	skill      Skill
	stage      int
	expansion  SkillExpansion
	request_id u64
	done       bool
	result     ?string
	error      ?string
}

pub struct CatalogState implements IClone {
pub mut:
	fs_id                u64
	global_scan_request  ?u64
	global_watch_request ?u64
	builds               map[u64]ProjectContextBuild
	bodies               map[u64]SkillBodyTask
	pending              map[u64]CatalogPending
}

pub struct CatalogHost implements IClone {
pub mut:
	projects                    map[u64]Project
	registries                  map[u64]ContextServerRegistry
	trusted_worktrees_available bool
	built_in_skills             []Skill
	skill_index_initialized     bool
	skill_index                 SkillIndex
	global_skills_dir           string = '~/.agents/skills'
	os                          string = 'linux'
	arch                        string = 'x86_64'
	requests                    []CatalogRequest
	issues_updated              []SkillLoadingIssuesUpdated
	context_notifications       []u64
	warnings                    []string
	thread_model_requests       []CatalogThreadModelRequest
}
