// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// External APIs remain explicit asynchronous requests. These records own every
// captured value formerly held by a Rust `async move` closure.
pub struct PanelOperations implements IClone {
pub mut:
	requests                   map[u64]OperationContinuation
	generation                 u64
	ai                         AiConfiguration
	rules                      []ProjectRuleSnapshot
	provider_pull_request_urls map[string]string
	workspace_alive            bool   = true
	queue_json                 string = '{}'
	diagnostics_json           string = '{}'
}

pub struct OperationContinuation implements IClone {
pub mut:
	kind                string
	parent_id           u64
	phase               string
	repo_id             u64
	generation          u64
	paths               []string
	tracked             []DiscardTarget
	staged              []GitStatusEntry
	trash_paths         []string
	project_paths       []ProjectPath
	trash_project_paths []ProjectPath
	message             string
	detail              string
	opts                CommitOptions
	stage               bool
	amend               bool
	remote_kind         RemoteOperationKind
	remotes             []Remote
	remote              Remote
	branch              string
	upstream_branch     string
	push_option         string
	rebase              bool
	fetch_options       []FetchOptions
	fetch_option        FetchOptions
	worktree_paths      []string
	waiting             []u64
	failures            map[int]string
	buffers             []BufferReloadSnapshot
	prior_message       string
	prior_head_loaded   bool
	diff                string
	recent_messages     []string
	stream_started      bool
	ai                  AiConfiguration
	recent_results      map[int]string
	rules_content       ?string
	part_index          int
	co_authors          []CoAuthor
	add_coauthors       bool
	subject             string
}

pub struct BufferReloadSnapshot implements IClone {
pub mut:
	id    u64
	dirty bool
}

pub struct CommitOptions {
pub mut:
	amend       bool
	signoff     bool
	allow_empty bool
	no_verify   bool
}

pub struct FetchOptions implements IClone {
pub mut:
	kind   string = 'remote'
	remote Remote
}

pub fn (o &FetchOptions) name() string {
	return if o.kind == 'all' {
		'All Remotes'
	} else if o.kind == 'unshallow' {
		'Unshallow'
	} else {
		o.remote.name.clone()
	}
}

pub struct RemoteAction implements IClone {
pub mut:
	kind   RemoteOperationKind
	remote ?Remote
	branch string
}

pub fn (a &RemoteAction) name() string {
	return match a.kind {
		.fetch { 'fetch' }
		.pull { 'pull' }
		.push { 'push' }
	}
}

// remote_output::format_output is an external module. Its parsed style is
// supplied by the host; this module retains the exact toast/action branching.
pub struct RemoteCommandOutput implements IClone {
pub mut:
	stdout  string
	stderr  string
	message string
	style   string = 'toast'
	label   string
	url     string
}

pub struct AiConfiguration implements IClone {
pub mut:
	enabled               bool
	model                 string
	provider              string
	provider_error        string
	authenticated         bool
	include_project_rules bool
	instructions          ?string
	user_agents_md        ?string
	prompt                string
	temperature           ?f64
}

// Worktree/rules names are external snapshots, kept ordered like RULES_FILE_NAMES.
pub struct ProjectRuleSnapshot implements IClone {
pub mut:
	worktree_id   u64
	worktree_path string
	path          string
	is_file       bool
	content       ?string
}

pub struct IgnorablePath implements IClone {
pub mut:
	path         string
	is_directory bool
}

pub struct AskPassDelegate implements IClone {
pub mut:
	operation    string
	workspace_id u64
}

// We only allow a single remote operation at a time to avoid concurrent
// credential prompts and competing ref/working-tree updates.
pub enum RemoteOperationKind {
	fetch
	pull
	push
}

pub struct CommitMessagePreparation implements IClone {
pub mut:
	message      string
	needs_rewrap bool
}
