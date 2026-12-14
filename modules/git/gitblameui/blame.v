module gitblameui

import sync.arc

pub const git_blame_max_author_chars_displayed = 20
pub const git_blame_gutter_margin = f32(0.5)
pub const git_blame_gutter_gap = f32(0.5)
pub const git_blame_avatar_size = f32(1)

pub struct Identity {
pub:
	id u64
}

pub enum DateStyle {
	relative
	absolute
	other
}

pub enum InlineLocation {
	status_bar
	inline_editor
}

pub struct Settings {
pub:
	inline_enabled      bool
	inline_location     InlineLocation
	inline_date_style   DateStyle
	show_commit_summary bool
	blame_date_style    DateStyle
	show_avatar         bool
}

pub struct BlameEntry implements IClone {
pub:
	sha            string
	author         ?string
	author_mail    ?string
	summary        ?string
	filename       string
	committer_time ?i64
	boundary       bool
}

pub struct PullRequest implements IClone {
pub:
	number u64
	url    string
}

pub struct Details implements IClone {
pub:
	message      string
	remote       ?string
	permalink    ?string
	pull_request ?PullRequest
}

pub struct RevisionTarget {
pub:
	revision string
	path     string
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct TextStyle {
pub:
	font        string
	line_height f32
}

pub struct Theme {
pub:
	rem_size     f32
	line_height  f32
	ui_font_size f32
	text_accent  u32
}

fn no_release(_ u64) {}

pub struct Subscription implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
	marker  arc.Arc[Identity]
}

pub fn subscription(id u64) Subscription {
	return Subscription{ id: id, marker: arc.new(Identity{ id: id }) }
}

fn (mut sub Subscription) drop() {
	sub.release(sub.id)
	sub.marker.drop()
}

pub struct StatusText implements IClone {
pub:
	text    string
	tooltip string
}

pub struct GitBlameStatus {
pub mut:
	text          ?StatusText
	active_editor []arc.Arc[Identity]
	subscriptions []Subscription
}

pub struct BlameContext {
pub:
	entry      BlameEntry
	details    ?Details
	tags       []string
	repository arc.Arc[Identity]
	workspace  arc.Weak[Identity]
	editor     []arc.Arc[Identity]
}

pub enum CommandKind {
	none
	status_open
	open_commit
	open_revision
	copy
	open_url
	context_menu
}

pub struct Command {
pub:
	kind             CommandKind
	context          []arc.Arc[BlameContext]
	text             string
	revision         string
	path             string
	stop_propagation bool
}

pub struct CommitSummary {
pub:
	sha              string
	subject          string
	commit_timestamp i64
	author_name      string
	has_parent       bool
}

pub struct Node {
pub:
	kind                     string
	id                       string
	text                     string
	style                    string
	font                     string
	line_height              f32
	color                    ?u32
	tooltip                  string
	selected                 bool
	max_height               f32
	link_color               u32
	link_underline_opacity   f32
	link_underline_thickness f32
	command                  []Command
	right_mouse              []Command
	hover                    []arc.Arc[BlameContext]
	retain                   []arc.Arc[Identity]
	children                 []Node
	summary                  []CommitSummary
}

pub struct EditorSnapshot {
pub:
	editor          arc.Arc[Identity]
	highlighted_sha ?string
	singleton       bool
	repository_id   ?u64
	git_blob        bool
	blob_path       string
}

pub struct GitBlob {
pub:
	path         string
	worktree_id  u64
	is_deleted   bool
	is_binary    bool
	display_name string
}

pub struct RevisionData {
pub:
	content string
	blame   string
}

pub struct OpenRequest implements IClone {
pub:
	repository arc.Arc[Identity]
	workspace  arc.Weak[Identity]
	path       string
	revision   string
}

pub struct OpenPlan {
pub:
	request           OpenRequest
	already_activated bool
	languages         []arc.Arc[Identity]
	worktree_id       u64
	display_name      string
}

pub interface Host {
	settings() Settings
	blame_entry_timestamp(entry &BlameEntry, style DateStyle) string
	longest_git_dates() []string
	unicode_width(text &string) int
	max_relative_timestamp() string
	avatar_rendered_size(rems f32) f32
	truncate_and_trailoff(text &string, max_chars int) string
	short_oid(sha &string) string
	short_sha_length() int
	highlighted_sha(editor u64) ?string
	has_mouse_context_menu(editor u64) bool
	avatar(sha &string, email ?string, remote ?string, size ?f32) Node
	valid_unix_timestamp(timestamp i64) ?i64
	now_utc() i64
	medium_absolute_timestamp(timestamp i64) string
	shallow_boundary_notice(repository &arc.Arc[Identity], workspace &arc.Weak[Identity]) ?Node
	commit_tag_chips(tags &[]string) []Node
	validate_repo_path(path &string) ?string
	revision_target(entry &BlameEntry, highlighted ?string) ?RevisionTarget
	previous_revision_target(entry &BlameEntry) ?RevisionTarget
	editors(workspace u64) []EditorSnapshot
	language_registry(workspace u64) arc.Arc[Identity]
	worktree_id_for_repo_path(repository u64, workspace u64, path &string) ?u64
	repo_path_file_name(path &string) ?string
	display_repo_path(path &string) string
	workspace_project(workspace u64) arc.Arc[Identity]
mut:
	active_blame_entry(editor u64) ?BlameEntry
	act_as_editor(item u64) ?arc.Arc[Identity]
	observe_editor(editor &arc.Arc[Identity]) Subscription
	notify()
	dispatch_open_git_blame_commit(editor u64)
	open_commit(sha string, repository arc.Weak[Identity], workspace arc.Weak[Identity], reveal_file ?string)
	write_clipboard(text string)
	open_url(url string)
	stop_propagation()
	hide_blame_popover(editor u64, reset bool)
	deploy_mouse_context_menu(editor u64, position Point, menu Node)
	schedule_blame_open(request OpenRequest)
	activate_item(workspace u64, editor &arc.Arc[Identity], focus bool, history bool)
	blame_buffer_at_revision(repository u64, path string, revision string) !RevisionData
	build_buffer(content string, file arc.Arc[GitBlob], languages arc.Arc[Identity]) !arc.Arc[Identity]
	singleton_multibuffer(buffer arc.Arc[Identity]) arc.Arc[Identity]
	editor_for_multibuffer(multibuffer arc.Arc[Identity], project arc.Arc[Identity]) arc.Arc[Identity]
	set_read_only(editor u64, value bool)
	set_should_serialize(editor u64, value bool)
	new_static_blame(multibuffer arc.Arc[Identity], project arc.Arc[Identity], repository arc.Arc[Identity], buffer arc.Arc[Identity], blame string, revision string) arc.Arc[Identity]
	set_blame(editor u64, blame arc.Arc[Identity])
	add_item_to_active_pane(workspace u64, editor arc.Arc[Identity], activate bool)
}

pub fn format_blame_text(entry &BlameEntry, style DateStyle, host &Host) string {
	timestamp := host.blame_entry_timestamp(entry, style)
	author := entry.author or { '' }
	if summary := entry.summary {
		if host.settings().show_commit_summary { return '${author}, ${timestamp} - ${summary}' }
	}
	return '${author}, ${timestamp}'
}

pub fn update(mut status GitBlameStatus, editor &arc.Arc[Identity], mut host Host) {
	settings := host.settings()
	mut text := ?StatusText(none)
	if settings.inline_enabled && settings.inline_location == .status_bar {
		if entry := host.active_blame_entry(editor.get().id) {
			text = StatusText{ text: format_blame_text(&entry, settings.inline_date_style, &host), tooltip: format_blame_text(&entry, .absolute, &host) }
		}
	}
	if text != status.text {
		status.text = text
		host.notify()
	}
}

pub fn render_status(status &GitBlameStatus, host &Host) Node {
	settings := host.settings()
	if !settings.inline_enabled || settings.inline_location != .status_bar {
		return Node{ kind: 'Div' }
	}
	if text := status.text {
		return Node{ kind: 'Div', children: [Node{ kind: 'Button', id: 'git-blame-status', text: text.text.clone(), tooltip: text.tooltip.clone(), style: 'label:Small start-icon:FileGit:Small:Hint', command: [Command{ kind: .status_open }] }] }
	}
	return Node{ kind: 'Div' }
}

pub fn activate_status(status &GitBlameStatus, mut host Host) {
	if status.active_editor.len > 0 {
		host.dispatch_open_git_blame_commit(status.active_editor[0].get().id)
	}
}

pub fn set_active_pane_item(mut status GitBlameStatus, item ?u64, mut host Host) {
	if id := item {
		if editor := host.act_as_editor(id) {
			status.active_editor = [editor.clone()]
			status.subscriptions = [host.observe_editor(&editor)]
			update(mut status, &editor, mut host)
			return
		}
	}
	status.text = none
	status.active_editor = []arc.Arc[Identity]{}
	status.subscriptions = []Subscription{}
	host.notify()
}

pub fn hide_setting() ?string { return none }

pub fn max_author_length() int { return git_blame_max_author_chars_displayed }

pub fn max_timestamp_width(host &Host) int {
	if host.settings().blame_date_style == .relative { return host.max_relative_timestamp().len }
	mut width := 0
	for date in host.longest_git_dates() {
		next := host.unicode_width(&date)
		if next > width { width = next }
	}
	return width
}

pub fn blame_entry_non_text_width(theme &Theme, host &Host) f32 {
	show := host.settings().show_avatar
	width := git_blame_gutter_margin * theme.rem_size + git_blame_gutter_gap * theme.rem_size * if show {
		f32(3)
	} else {
		f32(2)
	}
	return if show { width + host.avatar_rendered_size(git_blame_avatar_size) } else { width }
}

fn email_for_avatar(entry &BlameEntry) ?string {
	email := entry.author_mail or { return none }
	return email.trim_left('<').trim_right('>')
}

fn remote(context &BlameContext) ?string {
	if details := context.details {
		if value := details.remote { return value.clone() }
	}
	return none
}

fn command(kind CommandKind, context &arc.Arc[BlameContext], stop bool) Command {
	return Command{ kind: kind, context: [context.clone()], stop_propagation: stop }
}

pub fn render_blame_entry(style &TextStyle, entry BlameEntry, details ?Details, tags []string, repository arc.Arc[Identity], workspace arc.Weak[Identity], editor arc.Arc[Identity], index int, sha_color u32, host &Host) Node {
	context := arc.new(BlameContext{ entry: entry, details: details, tags: tags, repository: repository, workspace: workspace, editor: [editor] })
	return render_entry_context(style, &context, index, sha_color, host)
}

fn render_entry_context(style &TextStyle, context &arc.Arc[BlameContext], index int, sha_color u32, host &Host) Node {
	value := context.get()
	entry := &value.entry
	timestamp := host.blame_entry_timestamp(entry, host.settings().blame_date_style)
	author := entry.author or { '<no name>' }
	name := host.truncate_and_trailoff(&author, git_blame_max_author_chars_displayed)
	mut inner := [Node{ kind: 'Div', text: host.short_oid(&entry.sha), color: sha_color }]
	if host.settings().show_avatar {
		inner << host.avatar(&entry.sha, email_for_avatar(entry), remote(value), git_blame_avatar_size)
	}
	inner << Node{ kind: 'Text', text: name }
	highlighted := (host.highlighted_sha(value.editor[0].get().id) or { '' }) == entry.sha
	mut hover := []arc.Arc[BlameContext]{}
	if !host.has_mouse_context_menu(value.editor[0].get().id) { hover << context.clone() }
	return Node{
		kind:     'Div'
		style:    'mr-2'
		children: [Node{
			kind:        'Row'
			id:          'blame:${index}'
			font:        style.font.clone()
			line_height: style.line_height
			style:       'full-width gap-2 justify-between Hint hover:element-hover cursor-pointer selected:element-selected'
			selected:    highlighted
			right_mouse: [command(.context_menu, context, true)]
			command:     [command(.open_commit, context, false)]
			hover:       hover
			children:    [
				Node{ kind: 'Row', style: 'gap-2', children: inner },
				Node{ kind: 'Text', text: timestamp },
			]
		}]
	}
}

pub fn render_inline_blame_entry(style &TextStyle, entry &BlameEntry, host &Host) Node {
	return Node{
		kind:        'Row'
		id:          'inline-blame'
		style:       'full-width Hint gap-2'
		font:        style.font.clone()
		line_height: style.line_height
		children:    [
			Node{ kind: 'Icon', text: 'FileGit', style: 'Hint' },
			Node{ kind: 'Text', text: format_blame_text(entry, host.settings().inline_date_style, host) },
		]
	}
}

pub fn render_blame_entry_popover(entry BlameEntry, scroll arc.Arc[Identity], details ?Details, tags []string, markdown arc.Arc[Identity], repository arc.Arc[Identity], workspace arc.Weak[Identity], theme &Theme, host &Host) Node {
	context := arc.new(BlameContext{ entry: entry, details: details, tags: tags, repository: repository, workspace: workspace })
	return render_popover_context(&context, scroll, markdown, theme, host)
}

fn commit_time(entry &BlameEntry, host &Host) i64 {
	if value := entry.committer_time {
		if valid := host.valid_unix_timestamp(value) { return valid }
	}
	return host.now_utc()
}

fn render_popover_context(context &arc.Arc[BlameContext], scroll arc.Arc[Identity], markdown arc.Arc[Identity], theme &Theme, host &Host) Node {
	value := context.get()
	entry := &value.entry
	timestamp := commit_time(entry, host)
	author := entry.author or { '<no name>' }
	email := entry.author_mail or { '' }
	short_id := if entry.sha.len >= host.short_sha_length() {
		entry.sha[..host.short_sha_length()]
	} else {
		entry.sha.clone()
	}
	mut author_row := [
		host.avatar(&entry.sha, email_for_avatar(entry), remote(value), none),
		Node{ kind: 'Text', text: author.clone() },
	]
	if email.len > 0 {
		author_row << Node{ kind: 'Text', text: email.clone(), style: 'text-muted' }
	}
	mut body := [Node{ kind: 'Row', style: 'pb-1 gap-2 overflow-x-hidden flex-wrap border-b-1 border-variant', children: author_row }]
	if entry.boundary {
		if notice := host.shallow_boundary_notice(&value.repository, &value.workspace) {
			body << notice
		}
	}
	message := if value.details != none {
		Node{
			kind:                     'Markdown'
			style:                    'hover-markdown-style'
			link_color:               theme.text_accent
			link_underline_opacity:   0.4
			link_underline_thickness: 1
			retain:                   [
				markdown,
				scroll.clone(),
			]
		}
	} else {
		Node{ kind: 'Text', text: '<no commit message>' }
	}
	body << Node{ kind: 'Div', id: 'inline-blame-commit-message', style: 'track-scroll py-1.5 overflow-y-scroll', max_height: theme.line_height * 12 + theme.ui_font_size / 0.4, retain: [scroll], children: [message] }
	actions := popover_actions(context, short_id, host)
	body << popover_footer(host.medium_absolute_timestamp(timestamp), actions)
	summary := CommitSummary{ sha: entry.sha.clone(), subject: commit_subject(value), commit_timestamp: timestamp, author_name: author.clone(), has_parent: false }
	return Node{ kind: 'TooltipContainer', summary: [summary], style: 'occlude stop-mouse-move-propagation stop-left-mousedown-propagation', children: [Node{ kind: 'Column', style: 'width-rems:30', children: body }] }
}

fn popover_actions(context &arc.Arc[BlameContext], short_id string, host &Host) []Node {
	mut actions := host.commit_tag_chips(&context.get().tags)
	fill_popover_actions(context, short_id, mut actions)
	return actions
}

fn fill_popover_actions(context &arc.Arc[BlameContext], short_id string, mut actions []Node) {
	value := context.get()
	entry := &value.entry
	if detail := value.details {
		if pr := detail.pull_request {
			actions << Node{ kind: 'Button', id: 'pull-request-button', text: '#${pr.number}', style: 'Muted start-icon:PullRequest:Small:Muted', command: [Command{ kind: .open_url, text: pr.url.clone(), stop_propagation: true }] }
			actions << Node{ kind: 'Divider', style: 'vertical' }
		}
	}
	actions << Node{ kind: 'Button', id: 'commit-sha-button', text: short_id, style: 'Muted start-icon:FileGit:Small:Muted', command: [command(.open_commit, context, true)] }
	actions << Node{ kind: 'Divider', style: 'vertical' }
	actions << Node{ kind: 'CopyButton', id: 'copy-blame-sha', text: entry.sha.clone(), tooltip: 'Copy SHA', command: [Command{ kind: .copy, text: entry.sha.clone() }] }
}

fn popover_footer(timestamp string, actions []Node) Node {
	return Node{
		kind:     'Row'
		style:    'text-muted full-width justify-between pt-1 gap-1 flex-wrap border-t-1 border-variant'
		children: [
			Node{ kind: 'Text', text: timestamp },
			Node{ kind: 'Row', style: 'gap-1 min-w-0', children: actions },
		]
	}
}

fn commit_subject(context &BlameContext) string {
	if details := context.details { return trim_unicode_end(details.message.all_before('\n')) }
	return ''
}

fn trim_unicode_end(text string) string {
	runes := text.runes()
	mut end := runes.len
	for end > 0 {
		r := runes[end - 1]
		if (r >= 9 && r <= 13) || r in [rune(32), 133, 160, 5760, 8232, 8233, 8239, 8287, 12288] || (r >= 8192 && r <= 8202) {
			end--
		} else {
			break
		}
	}
	return runes[..end].string()
}

pub fn open_blame_commit(entry &BlameEntry, repository &arc.Arc[Identity], workspace &arc.Weak[Identity], mut host Host) {
	host.open_commit(entry.sha.clone(), repository.downgrade(), workspace.clone(), host.validate_repo_path(&entry.filename))
}

pub fn open_blame_revision(path string, revision string, repository arc.Arc[Identity], workspace arc.Weak[Identity], mut host Host) {
	open_buffer_blame_at_revision(repository, workspace, path, revision, mut host)
}

pub fn activate_command(action &Command, position Point, mut host Host) {
	if action.kind == .context_menu && action.stop_propagation { host.stop_propagation() }
	match action.kind {
		.copy { host.write_clipboard(action.text.clone()) }
		.open_url {
			if action.stop_propagation { host.stop_propagation() }
			host.open_url(action.text.clone())
			return
		}
		.open_commit {
			if action.context.len > 0 {
				value := action.context[0].get()
				open_blame_commit(&value.entry, &value.repository, &value.workspace, mut host)
			}
		}
		.open_revision {
			if action.context.len > 0 {
				value := action.context[0].get()
				open_buffer_blame_at_revision(value.repository.clone(), value.workspace.clone(), action.path.clone(), action.revision.clone(), mut host)
			}
		}
		.context_menu {
			if action.context.len > 0 {
				deploy_blame_entry_context_menu(&action.context[0], position, mut host)
			}
			return
		}
		else {}
	}
	if action.stop_propagation { host.stop_propagation() }
}

pub fn deploy_blame_entry_context_menu(context &arc.Arc[BlameContext], position Point, mut host Host) {
	value := context.get()
	if value.editor.len == 0 { return }
	editor := value.editor[0].get().id
	highlighted := host.highlighted_sha(editor)
	revision := host.revision_target(&value.entry, highlighted)
	previous := host.previous_revision_target(&value.entry)
	mut entries := [Node{ kind: 'Entry', text: 'Copy Commit SHA', command: [Command{ kind: .copy, text: value.entry.sha.clone() }] }]
	if detail := value.details {
		if permalink := detail.permalink {
			entries << Node{ kind: 'Entry', text: 'Open Commit Permalink', command: [Command{ kind: .open_url, text: permalink.clone() }] }
		}
	}
	if revision != none || previous != none { entries << Node{ kind: 'Separator' } }
	if target := revision { entries << revision_entry('Blame Revision', context, &target) }
	if target := previous { entries << revision_entry('Blame Previous Revision', context, &target) }
	host.hide_blame_popover(editor, false)
	host.deploy_mouse_context_menu(editor, position, Node{ kind: 'ContextMenu', style: 'on-blur-subscription:no-op', children: entries })
	host.notify()
}

fn revision_entry(title string, context &arc.Arc[BlameContext], target &RevisionTarget) Node {
	return Node{ kind: 'Entry', text: title, command: [Command{ kind: .open_revision, context: [context.clone()], path: target.path.clone(), revision: target.revision.clone() }] }
}

pub fn open_buffer_blame_at_revision(repository arc.Arc[Identity], workspace arc.Weak[Identity], path string, revision string, mut host Host) {
	host.schedule_blame_open(OpenRequest{ repository: repository, workspace: workspace, path: path, revision: revision })
}

pub fn prepare_open(request OpenRequest, mut host Host) !OpenPlan {
	workspace := request.workspace.upgrade() or { return error('workspace is no longer available') }
	languages := host.language_registry(workspace.get().id)
	worktree := host.worktree_id_for_repo_path(request.repository.get().id, workspace.get().id, &request.path) or { return error('project has no worktrees') }
	filename := host.repo_path_file_name(&request.path) or { host.display_repo_path(&request.path) }
	display_name := '${filename} @ ${host.short_oid(&request.revision)}'
	existing := activate_existing_blame_editor(workspace.get().id, &request.repository, &request.path, &request.revision, mut host)
	return OpenPlan{ request: request, already_activated: existing, languages: [languages], worktree_id: worktree, display_name: display_name }
}

pub fn run_open(request OpenRequest, mut host Host) ! {
	plan := prepare_open(request, mut host)!
	if plan.already_activated { return }
	revision := host.blame_buffer_at_revision(plan.request.repository.get().id, plan.request.path.clone(), plan.request.revision.clone())!
	file := arc.new(GitBlob{ path: plan.request.path.clone(), worktree_id: plan.worktree_id, display_name: plan.display_name.clone(), is_deleted: false, is_binary: false })
	buffer := host.build_buffer(revision.content.clone(), file, plan.languages[0].clone())!
	complete_open(&plan, buffer, revision.blame.clone(), mut host)!
}

pub fn complete_open(plan &OpenPlan, buffer arc.Arc[Identity], blame string, mut host Host) ! {
	workspace := plan.request.workspace.upgrade() or { return error('workspace is no longer available') }
	id := workspace.get().id
	if activate_existing_blame_editor(id, &plan.request.repository, &plan.request.path, &plan.request.revision, mut host) {
		return
	}
	project := host.workspace_project(id)
	multibuffer := host.singleton_multibuffer(buffer.clone())
	editor := host.editor_for_multibuffer(multibuffer.clone(), project.clone())
	host.set_read_only(editor.get().id, true)
	host.set_should_serialize(editor.get().id, false)
	git_blame := host.new_static_blame(multibuffer, project, plan.request.repository.clone(), buffer, blame, plan.request.revision.clone())
	host.set_blame(editor.get().id, git_blame)
	host.add_item_to_active_pane(id, editor, true)
}

pub fn activate_existing_blame_editor(workspace u64, repository &arc.Arc[Identity], path &string, revision &string, mut host Host) bool {
	existing := existing_blame_editor(workspace, repository, path, revision, &host) or { return false }
	host.activate_item(workspace, &existing, true, true)
	return true
}

pub fn existing_blame_editor(workspace u64, repository &arc.Arc[Identity], path &string, revision &string, host &Host) ?arc.Arc[Identity] {
	for editor in host.editors(workspace) {
		highlighted := editor.highlighted_sha or { continue }
		if highlighted != *revision || !editor.singleton { continue }
		repo := editor.repository_id or { continue }
		if repo != repository.get().id || !editor.git_blob || editor.blob_path != *path { continue }
		return editor.editor.clone()
	}
	return none
}
