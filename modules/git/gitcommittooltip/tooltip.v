// SPDX-License-Identifier: GPL-3.0-or-later
module gitcommittooltip

import sync.arc
import unicode

$if !ownership ? {
	$compile_error('gitcommittooltip requires V -ownership')
}

pub const max_commit_tooltip_tag_chips = 2
pub const commit_avatar_border_width = f32(1)
pub const short_sha_length = 7

pub struct GitRemote implements Owned, IClone {
pub:
	host_name        string
	supports_avatars bool
	repository_url   string
}

pub struct PullRequest implements Owned, IClone {
pub:
	number u64
	url    string
}

pub struct ParsedCommitMessage implements Owned, IClone {
pub:
	message      string
	remote       ?GitRemote
	pull_request ?PullRequest
}

pub struct CommitDetails implements Owned, IClone {
pub:
	sha          string
	author_name  string
	author_email string
	commit_time  i64
	message      ?ParsedCommitMessage
	tag_names    []string
	boundary     bool
}

pub struct BlameEntry implements Owned, IClone {
pub:
	sha             string
	author          ?string
	author_mail     ?string
	committer_time  ?i64
	author_time     ?i64
	author_timezone ?string
	filename        string
	boundary        bool
}

pub enum LengthUnit {
	pixels
	rems
}

pub struct AbsoluteLength implements Copy {
pub:
	value f32
	unit  LengthUnit
}

pub struct TagChips implements Owned {
pub:
	visible            []string
	hidden             []string
	overflow_label     string
	max_width_fraction f32      = 0.6
	styles             []string = ['h_flex', 'gap_1', 'inner:h_flex.gap_1.min_w_0', 'visible:truncate',
		'trailing:Divider.vertical']
	tooltip_styles     []string = ['v_flex', 'gap_1', 'label:Small', 'label:buffer_font',
		'between:Divider.horizontal']
}

pub fn commit_tag_chips(tags &[]string) ?TagChips {
	if tags.len == 0 { return none }
	count := if tags.len < max_commit_tooltip_tag_chips {
		tags.len
	} else {
		max_commit_tooltip_tag_chips
	}
	mut visible := []string{}
	mut hidden := []string{}
	for i in 0 .. tags.len {
		if i < count { visible << tags[i].clone() } else { hidden << tags[i].clone() }
	}
	return TagChips{
		visible:        visible
		hidden:         hidden
		overflow_label: if tags.len > count {
			'+' + (tags.len - count).str()
		} else {
			''
		}
	}
}

pub struct CommitAvatar['a] implements Owned {
	sha          &'a string
	author_email ?string
	remote       ?&'a GitRemote
	details      ?&'a CommitDetails
mut:
	size_value ?AbsoluteLength
}

pub fn new_avatar['a](sha &'a string, email ?string, remote ?&'a GitRemote) CommitAvatar['a] {
	return CommitAvatar['a]{ sha: sha, author_email: email, remote: remote }
}

pub fn avatar_from_details['a](details &'a CommitDetails) CommitAvatar['a] {
	return CommitAvatar['a]{ sha: &details.sha, author_email: details.author_email.clone(), details: details }
}

pub fn (avatar CommitAvatar['a]) size['a](value AbsoluteLength) CommitAvatar['a] {
	mut result := avatar
	result.size_value = value
	return result
}

pub fn rendered_size(size AbsoluteLength, rem_size f32) f32 {
	return (if size.unit == .rems { size.value * rem_size } else { size.value }) + commit_avatar_border_width * 2
}

pub struct AvatarView implements Owned {
pub:
	url                  ?string
	size                 ?AbsoluteLength
	fallback_size_pixels ?f32
	fallback             bool
	border_width         f32    = 1
	border_color         string = 'border_variant'
	styles               []string
	icon                 string
	icon_color           string
	icon_size            string
}

pub fn (avatar &CommitAvatar['a]) render['a](mut runtime Runtime) AvatarView {
	if url := avatar.avatar(mut runtime) {
		return AvatarView{ url: url, size: avatar.size_value, styles: ['Avatar', 'border_variant'] }
	}
	mut container_size := ?f32(none)
	if size := avatar.size_value { container_size = rendered_size(size, runtime.rem_size) }
	return AvatarView{
		fallback:             true
		size:                 avatar.size_value
		fallback_size_pixels: container_size
		styles:               ['h_flex', 'justify_center', 'rounded_full', 'border:1px',
			'border_variant', 'element_disabled']
		icon:                 'Person'
		icon_color:           'Muted'
		icon_size:            'XSmall'
	}
}

pub fn (avatar &CommitAvatar['a]) avatar['a](mut runtime Runtime) ?string {
	// Bail early if the email isn't available yet. Without it,
	// the GitHub provider skips the fast CDN path and falls back
	// to an unauthenticated per-commit API call that is slow and
	// rate-limited. Worse, a failed lookup gets permanently
	// cached under the key (sha, host) — so even when the email
	// arrives on a later render, the cached None shadows the
	// fast path forever.
	if avatar.author_email == none { return none }
	if remote := avatar.remote {
		return use_avatar(remote, avatar.sha, avatar.cloned_email(), mut runtime)
	}
	if details := avatar.details {
		return use_details_avatar(details, avatar.sha, avatar.cloned_email(), mut runtime)
	}
	return none
}

fn use_avatar(remote &GitRemote, sha &string, email ?string, mut runtime Runtime) ?string {
	if !remote.supports_avatars {
		drop_owned(email)
		return none
	}
	asset := new_avatar_asset(remote.clone(), sha.clone(), email)
	url := runtime.use_asset(&asset)
	drop_owned(asset)
	return url
}

pub struct CommitAvatarAsset implements Owned, IClone {
pub:
	sha          string
	author_email ?string
	remote       GitRemote
}

pub fn new_avatar_asset(remote GitRemote, sha string, email ?string) CommitAvatarAsset {
	return CommitAvatarAsset{ remote: remote, sha: sha, author_email: email }
}

pub fn (asset &CommitAvatarAsset) hash() []string {
	return [asset.sha.clone(), asset.remote.host_name.clone()]
}

pub struct HttpClient implements Owned, Drop {
pub:
	id         u64
	avatar_url fn (u64, &GitRemote, &string, ?string) ?string = unavailable_avatar
	release    fn (u64) = no_release
}

fn no_release(_ u64) {}

fn unavailable_avatar(_ u64, _ &GitRemote, _ &string, email ?string) ?string {
	drop_owned(email)
	return none
}

pub fn (mut client HttpClient) drop() { client.release(client.id) }

pub struct AvatarLoad implements Owned {
	source CommitAvatarAsset
	client arc.Arc[HttpClient]
}

pub fn load(source CommitAvatarAsset, client arc.Arc[HttpClient]) AvatarLoad {
	return AvatarLoad{ source: source, client: client }
}

pub fn (task AvatarLoad) run() ?string {
	result := load_avatar(&task)
	drop_owned(task)
	return result
}

fn load_avatar(task &AvatarLoad) ?string {
	return task.client.get().avatar_url(task.client.get().id, &task.source.remote, &task.source.sha, task.source.cloned_email())
}

pub struct AssetCacheEntry implements Owned {
pub:
	sha  string
	host string
pub mut:
	ready bool
	url   ?string
}

pub struct Repository {
pub:
	id u64
}

pub struct Workspace {
pub:
	id            u64
	is_via_collab bool
}

pub struct Markdown implements Owned {
pub:
	text string
}

pub enum UnshallowState {
	idle
	in_progress
	unshallowed
}

pub struct CommitSummary implements Owned {
pub:
	sha              string
	subject          string
	commit_timestamp i64
	author_name      string
	has_parent       bool
}

pub struct OpenCommit implements Owned {
pub:
	sha         string
	repository  arc.Weak[Repository]
	workspace   arc.Weak[Workspace]
	reveal_file ?string
}

pub struct Toast implements Owned {
pub:
	workspace_id u64
	message      string
	icon         string
	icon_size    string
	icon_color   string
	operation    string
	error        bool
}

pub struct PromptReply implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut reply PromptReply) drop() { reply.release(reply.id) }

pub struct Cancellation {
pub:
	id u64
}

pub struct AskPassRequest implements Owned {
pub:
	workspace_id u64
	title        string = 'git fetch --unshallow'
	prompt       string
	reply        arc.Arc[PromptReply]
	cancellation arc.Arc[Cancellation]
}

pub struct Runtime {
pub:
	rem_size          f32 = 16
	line_height       f32 = 20
	ui_font_size      f32 = 14
	now_utc           i64
	format_timestamp  fn (i64, &string) string = unavailable_format
	parse_author_time fn (&BlameEntry) !i64    = unavailable_author_time
	parse_repo_path   fn (&string) !string     = unavailable_repo_path
	valid_timestamp   fn (i64) bool            = timestamp_in_range
pub mut:
	assets            []AssetCacheEntry
	asset_requests    []CommitAvatarAsset
	repository_states map[u64]UnshallowState
	open_commits      []OpenCommit
	open_urls         []string
	clipboard         []string
	toasts            []Toast
	askpass_requests  []AskPassRequest
	fetch_started     []u64
	window_alive      bool = true
	window_refreshes  int
	propagation_stops int
	logs              []string
}

fn unavailable_format(_ i64, _ &string) string { return '<git timestamp formatter unavailable>' }

fn unavailable_author_time(_ &BlameEntry) !i64 { return error('git blame date parser unavailable') }

fn unavailable_repo_path(_ &string) !string { return error('git RepoPath constructor unavailable') }

fn timestamp_in_range(timestamp i64) bool {
	return timestamp >= i64(-377705116800) && timestamp <= i64(253402300799)
}

pub fn (mut runtime Runtime) use_asset(asset &CommitAvatarAsset) ?string {
	for i in 0 .. runtime.assets.len {
		if runtime.assets[i].sha == asset.sha && runtime.assets[i].host == asset.remote.host_name {
			if !runtime.assets[i].ready { return none }
			if runtime.assets[i].url != none { return runtime.assets[i].url.clone() }
			return none
		}
	}
	runtime.assets << AssetCacheEntry{ sha: asset.sha.clone(), host: asset.remote.host_name.clone() }
	runtime.asset_requests << asset.clone()
	return none
}

pub fn (mut runtime Runtime) complete_asset(asset &CommitAvatarAsset, url ?string) {
	for i in 0 .. runtime.assets.len {
		if runtime.assets[i].sha == asset.sha && runtime.assets[i].host == asset.remote.host_name {
			runtime.assets[i].ready = true
			runtime.assets[i].url = url
			return
		}
	}
	runtime.assets << AssetCacheEntry{ sha: asset.sha.clone(), host: asset.remote.host_name.clone(), ready: true, url: url }
}

pub struct ScrollHandle {
pub:
	native_id u64
}

pub struct CommitTooltip implements Owned {
pub:
	scroll_handle arc.Arc[ScrollHandle]
	commit        CommitDetails
	markdown      arc.Arc[Markdown]
	repository    arc.Arc[Repository]
	workspace     arc.Weak[Workspace]
pub mut:
	reveal_file ?string
}

pub fn new_tooltip(commit CommitDetails, repository arc.Arc[Repository], workspace arc.Weak[Workspace]) CommitTooltip {
	text := message_text(&commit)
	return CommitTooltip{ commit: commit, repository: repository, workspace: workspace, markdown: arc.new(Markdown{ text: text }), scroll_handle: arc.new(ScrollHandle{}) }
}

fn message_text(commit &CommitDetails) string {
	if commit.message != none { return commit.message.message.clone() }
	return ''
}

pub fn blame_entry(blame &BlameEntry, details ?ParsedCommitMessage, tags []string, repository arc.Arc[Repository], workspace arc.Weak[Workspace], runtime &Runtime) CommitTooltip {
	mut stamp := runtime.now_utc
	if timestamp := blame.committer_time {
		if runtime.valid_timestamp(timestamp) { stamp = timestamp }
	}
	name := if author := blame.author { author.clone() } else { '<no name>' }
	email := if author_email := blame.author_mail { author_email.clone() } else { '' }
	mut tooltip := new_tooltip(CommitDetails{ sha: blame.sha.clone(), author_name: name, author_email: email, commit_time: stamp, message: details, tag_names: tags, boundary: blame.boundary }, repository, workspace)
	tooltip.reveal_file = runtime.parse_repo_path(&blame.filename) or { return tooltip }
	return tooltip
}

pub fn blame_entry_timestamp(blame &BlameEntry, style &string, runtime &Runtime) string {
	timestamp := runtime.parse_author_time(blame) or { return 'Error parsing date' }
	return runtime.format_timestamp(timestamp, style)
}

struct BoundaryAction implements Owned {
	repository arc.Arc[Repository]
	workspace  arc.Weak[Workspace]
}

pub struct BoundaryNotice implements Owned {
	action ?BoundaryAction
pub:
	can_fetch       bool
	in_flight       bool
	avatar_width    f32
	message         string = 'Shallow clone boundary: earlier history is missing, so these lines may come from an older commit.'
	button_label    string
	button_id       string = 'fetch-unshallow'
	button_disabled bool
	button_tooltip  string
	styles          []string = ['v_flex', 'py_1', 'gap_2', 'border_b_1', 'border_variant',
		'message:h_flex.gap_2.items_start', 'warning:Small.Warning',
		'message:flex_1.min_w_0.Small.UiLabel', 'button:h_flex.gap_2', 'button:Outlined.Small',
		'button:leading-avatar-spacer']
}

pub fn shallow_boundary_notice(repository arc.Arc[Repository], workspace arc.Weak[Workspace], runtime &Runtime) ?BoundaryNotice {
	state := runtime.repository_states[repository.get().id] or { UnshallowState.idle }
	if state == .unshallowed { return none }
	in_flight := state == .in_progress
	mut can_fetch := false
	if owner := workspace.upgrade() { can_fetch = workspace_can_fetch(owner) }
	return BoundaryNotice{
		action:          boundary_action(repository, workspace, can_fetch)
		can_fetch:       can_fetch
		in_flight:       in_flight
		avatar_width:    rendered_size(AbsoluteLength{ value: 1, unit: .rems }, runtime.rem_size)
		button_label:    if in_flight { 'Fetching…' } else { 'Fetch Missing History' }
		button_disabled: in_flight
		button_tooltip:  'Run ' + u8(96).ascii_str() + 'git fetch --unshallow' + u8(96).ascii_str() + ' to download the full history'
	}
}

fn workspace_can_fetch(owner arc.Arc[Workspace]) bool { return !owner.get().is_via_collab }

fn boundary_action(repository arc.Arc[Repository], workspace arc.Weak[Workspace], can_fetch bool) ?BoundaryAction {
	if !can_fetch { return none }
	return BoundaryAction{ repository: repository, workspace: workspace }
}

pub struct RenderedTooltip implements Owned {
	repository arc.Arc[Repository]
	workspace  arc.Weak[Workspace]
pub:
	scroll_handle      arc.Arc[ScrollHandle]
	avatar             AvatarView
	author             string
	author_email       string
	short_sha          string
	full_sha           string
	absolute_timestamp string
	markdown           ?arc.Arc[Markdown]
	message_fallback   string
	message_max_height f32
	pull_request       ?PullRequest
	tags               ?TagChips
	boundary           ?BoundaryNotice
	reveal_file        ?string
	commit_summary     CommitSummary
	width_rems         f32      = 30
	message_id         string   = 'inline-blame-commit-message'
	copy_id            string   = 'copy-commit-sha'
	copy_tooltip       string   = 'Copy SHA'
	styles             []string = ['tooltip_container', 'occlude', 'v_flex',
		'header:h_flex.pb_1.gap_2.overflow_x_hidden.flex_wrap.border_b_1.border_variant',
		'email:text_muted', 'message:track_scroll.py_1p5.overflow_y_scroll',
		'footer:h_flex.text_muted.w_full.justify_between.pt_1.gap_1.flex_wrap.border_t_1.border_variant',
		'actions:h_flex.gap_1.min_w_0', 'pr:Muted.PullRequest.Small', 'sha:Muted.FileGit.Small',
		'between:Divider.vertical']
}

pub fn (tooltip &CommitTooltip) render(mut runtime Runtime) RenderedTooltip {
	avatar_source := avatar_from_details(&tooltip.commit)
	avatar := avatar_source.render(mut runtime)
	drop_owned(avatar_source)
	short := if tooltip.commit.sha.len >= short_sha_length && (tooltip.commit.sha.len == short_sha_length || (tooltip.commit.sha[short_sha_length] & 0xc0) != 0x80) {
		tooltip.commit.sha[..short_sha_length]
	} else {
		tooltip.commit.sha.clone()
	}
	format := 'MediumAbsolute'
	absolute := runtime.format_timestamp(tooltip.commit.commit_time, &format)
	mut markdown := ?arc.Arc[Markdown](none)
	mut fallback := '<no commit message>'
	mut pr := ?PullRequest(none)
	mut subject := ''
	if has_message(&tooltip.commit) {
		markdown = tooltip.markdown.clone()
		fallback = ''
		pr = message_pull_request(&tooltip.commit)
		subject = message_subject(&tooltip.commit)
	}

	mut boundary := ?BoundaryNotice(none)
	if tooltip.commit.boundary {
		boundary = shallow_boundary_notice(tooltip.repository.clone(), tooltip.workspace.clone(), &runtime)
	}
	return RenderedTooltip{
		repository:         tooltip.repository.clone()
		workspace:          tooltip.workspace.clone()
		scroll_handle:      tooltip.scroll_handle.clone()
		avatar:             avatar
		author:             tooltip.commit.author_name.clone()
		author_email:       tooltip.commit.author_email.clone()
		short_sha:          short
		full_sha:           tooltip.commit.sha.clone()
		absolute_timestamp: absolute
		markdown:           markdown
		message_fallback:   fallback
		message_max_height: runtime.line_height * 12 + runtime.ui_font_size / f32(0.4)
		pull_request:       pr
		tags:               commit_tag_chips(&tooltip.commit.tag_names)
		boundary:           boundary
		reveal_file:        tooltip.cloned_reveal_file()
		commit_summary:     CommitSummary{ sha: tooltip.commit.sha.clone(), subject: subject, commit_timestamp: tooltip.commit.commit_time, author_name: tooltip.commit.author_name.clone(), has_parent: false }
	}
}

fn trim_end_unicode(text &string) string {
	runes := text.runes()
	mut end := runes.len
	for end > 0 && unicode.is_space(runes[end - 1]) { end-- }
	result := runes[..end].string()
	drop_owned(runes)
	return result
}

pub enum TooltipAction {
	mouse_move
	left_mouse_down
	pull_request
	commit_sha
	copy_sha
}

pub fn (view &RenderedTooltip) dispatch(action TooltipAction, mut runtime Runtime) {
	match action {
		.mouse_move, .left_mouse_down { runtime.propagation_stops++ }
		.pull_request {
			if view.pull_request != none {
				pr := view.pull_request.clone()
				runtime.propagation_stops++
				runtime.open_urls << pr.url.clone()
			}
		}
		.commit_sha {
			runtime.open_commits << OpenCommit{ sha: view.commit_summary.sha.clone(), repository: view.repository.downgrade(), workspace: view.workspace.clone(), reveal_file: view.cloned_reveal_file() }
			runtime.propagation_stops++
		}
		.copy_sha { runtime.clipboard << view.full_sha.clone() }
	}
}

pub struct FetchTask implements Owned {
	pending    bool
	repository ?arc.Arc[Repository]
	workspace  ?arc.Weak[Workspace]
}

pub fn fetch_unshallow(repository arc.Arc[Repository], workspace arc.Weak[Workspace], mut runtime Runtime) FetchTask {
	state := runtime.repository_states[repository.get().id] or { UnshallowState.idle }
	if state != .idle { return FetchTask{} }
	runtime.fetch_started << repository.get().id
	runtime.repository_states[repository.get().id] = .in_progress
	runtime.window_refreshes++
	return FetchTask{ pending: true, repository: repository, workspace: workspace }
}

pub fn (notice &BoundaryNotice) click(mut runtime Runtime) ?FetchTask {
	if !notice.can_fetch || notice.button_disabled { return none }
	runtime.propagation_stops++
	if notice.action != none {
		return fetch_unshallow(notice.action.repository.clone(), notice.action.workspace.clone(), mut runtime)
	}
	return none
}

pub fn (task &FetchTask) askpass(prompt string, reply arc.Arc[PromptReply], cancellation arc.Arc[Cancellation], mut runtime Runtime) bool {
	if !task.pending || !runtime.window_alive { return false }
	owner := task_workspace(task) or { return false }
	return request_askpass(owner, prompt, reply, cancellation, mut runtime)
}

fn task_workspace(task &FetchTask) ?arc.Arc[Workspace] {
	if task.workspace != none { return task.workspace.upgrade() }
	return none
}

fn request_askpass(owner arc.Arc[Workspace], prompt string, reply arc.Arc[PromptReply], cancellation arc.Arc[Cancellation], mut runtime Runtime) bool {
	runtime.askpass_requests << AskPassRequest{ workspace_id: owner.get().id, prompt: prompt, reply: reply, cancellation: cancellation }
	return true
}

pub struct FetchResult implements Owned {
pub:
	error_message ?string
	canceled      bool
}

pub fn (task FetchTask) complete(result FetchResult, mut runtime Runtime) ! {
	finish_fetch(&task, &result, mut runtime) or {
		drop_owned(result)
		drop_owned(task)
		return err
	}
	drop_owned(result)
	drop_owned(task)
}

fn finish_fetch(task &FetchTask, result &FetchResult, mut runtime Runtime) ! {
	if !task.pending { return }
	if !runtime.window_alive { return error('window closed') }
	runtime.window_refreshes++
	owner := task_workspace(task) or { return }
	finish_live_workspace(owner, result, mut runtime)!
}

fn finish_live_workspace(owner arc.Arc[Workspace], result &FetchResult, mut runtime Runtime) ! {
	if message := result.error_message {
		runtime.toasts << Toast{ workspace_id: owner.get().id, message: message.clone(), operation: 'fetch --unshallow', error: true }
		return error('git fetch --unshallow failed')
	}
	if result.canceled {
		runtime.toasts << Toast{ workspace_id: owner.get().id, message: 'fetch canceled', operation: 'fetch --unshallow', error: true }
		return error('git fetch --unshallow failed')
	}
	runtime.toasts << Toast{ workspace_id: owner.get().id, message: 'Fetched the missing commit history', icon: 'GitBranch', icon_size: 'Small', icon_color: 'Muted' }
}

fn (avatar &CommitAvatar['a]) cloned_email['a]() ?string {
	if avatar.author_email != none { return avatar.author_email.clone() }
	return none
}

fn (asset &CommitAvatarAsset) cloned_email() ?string {
	if asset.author_email != none { return asset.author_email.clone() }
	return none
}

fn use_details_avatar(details &CommitDetails, sha &string, email ?string, mut runtime Runtime) ?string {
	if details.message != none {
		if details.message.remote != none {
			remote := details.message.remote.clone()
			url := use_avatar(&remote, sha, email, mut runtime)
			drop_owned(remote)
			return url
		}
	}
	drop_owned(email)
	return none
}

fn has_message(commit &CommitDetails) bool { return commit.message != none }

fn message_pull_request(commit &CommitDetails) ?PullRequest {
	if commit.message != none {
		if commit.message.pull_request != none { return commit.message.pull_request.clone() }
	}
	return none
}

fn message_subject(commit &CommitDetails) string {
	text := message_text(commit)
	parts := text.split('\n')
	first := parts[0].clone()
	result := trim_end_unicode(&first)
	drop_owned(first)
	drop_owned(parts)
	return result
}

fn (tooltip &CommitTooltip) cloned_reveal_file() ?string {
	if tooltip.reveal_file != none { return tooltip.reveal_file.clone() }
	return none
}

fn (view &RenderedTooltip) cloned_reveal_file() ?string {
	if view.reveal_file != none { return view.reveal_file.clone() }
	return none
}
