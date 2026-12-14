module openpathprompt

import sync.arc
import modules.foundation.utilpaths

@[noinit]
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut resource Resource) drop() { resource.release(resource.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

pub struct OpenPathPrompt {}

pub enum PromptMode {
	select_path
	current_window
	new_window
}

pub enum SortMode {
	directories_first
	files_first
	mixed
}

pub struct Lister implements Drop {
pub mut:
	owner      arc.Arc[Resource]
	local      bool
	path_style utilpaths.PathStyle
}

@[markused]
pub fn (mut lister Lister) drop() { lister.owner.drop() }

pub struct StringMatchCandidate implements IClone {
pub:
	id       int
	string   string
	char_bag []u8
}

pub struct CandidateInfo implements IClone {
pub:
	path   StringMatchCandidate
	is_dir bool
}

pub struct UserInput implements IClone {
pub:
	file   StringMatchCandidate
	exists bool
	is_dir bool
}

pub struct StringMatch implements IClone {
pub mut:
	candidate_id int
	score        f64
	sort_key     int
	positions    []int
	string       string
}

pub struct DirectoryItem implements IClone {
pub:
	is_dir bool
	path   utilpaths.Path
}

pub struct EntrySet implements Drop {
pub mut:
	entries []CandidateInfo
}

@[markused]
pub fn (mut entries EntrySet) drop() { entries.entries = []CandidateInfo{} }

pub enum DirectoryKind {
	none
	list
	create
}

pub struct DirectoryState implements Drop {
pub mut:
	kind          DirectoryKind
	create        bool
	parent_path   string
	entries       arc.Arc[EntrySet]
	error_message []string
	user_input    []UserInput
}

@[markused]
pub fn (mut state DirectoryState) drop() {
	state.entries.drop()
	state.parent_path = ''.to_owned()
	state.error_message = []string{}
	state.user_input = []UserInput{}
}

pub struct PromptResult {
pub:
	paths              []utilpaths.Path
	open_in_new_window bool
}

pub struct PathSelection {
pub:
	has_result bool
	paths      []utilpaths.Path
}

pub enum ConfirmationKind {
	paths
	result
	custom
}

pub struct Confirmation implements Drop {
pub mut:
	owner arc.Arc[Resource]
	kind  ConfirmationKind
}

@[markused]
pub fn (mut confirmation Confirmation) drop() { confirmation.owner.drop() }

pub enum FooterKind {
	none
	buttons
	custom
}

pub struct Footer implements Drop {
pub mut:
	kind   FooterKind
	mode   PromptMode
	owners []arc.Arc[Resource]
}

@[markused]
pub fn (mut footer Footer) drop() { footer.owners = []arc.Arc[Resource]{} }

/// Watches a project root that `relative_to` was derived from before it was known whether
/// the root is a directory or a single file.
/// Directory that `./` and `../` queries resolve against, see [`OpenPathPrompt::relative_to`].
/// The project root `directory` was derived from, when it was not known yet whether that
/// root is a single file.
pub struct RelativeBase implements Drop {
pub mut:
	directories     []utilpaths.Path
	unresolved_root []arc.Arc[Resource]
}

@[markused]
pub fn (mut base RelativeBase) drop() {
	base.unresolved_root = []arc.Arc[Resource]{}
	base.directories = []utilpaths.Path{}
}

pub struct WorktreeInfo {
pub:
	absolute_path     utilpaths.Path
	root_is_file      ?bool
	local             bool
	completed_scan_id u64
}

pub struct ProjectInfo {
pub:
	local      bool
	path_style utilpaths.PathStyle
}

pub struct ChannelPair implements Drop {
pub mut:
	senders   []arc.Arc[Resource]
	receivers []arc.Arc[Resource]
}

@[markused]
pub fn (mut pair ChannelPair) drop() {
	pair.senders = []arc.Arc[Resource]{}
	pair.receivers = []arc.Arc[Resource]{}
}

pub struct OpenPathDelegate implements Drop {
pub mut:
	on_confirm      []Confirmation
	mode            PromptMode
	lister          Lister
	selected        int
	directory_state DirectoryState
	string_matches  []StringMatch
	cancel_flag     arc.Atomic[bool]
	dismiss         bool = true
	prompt_root     string
	path_style      utilpaths.PathStyle
	replace_prompt  []ReplaceTask
	footer          arc.Arc[Footer]
	hidden_entries  bool
	sort_mode       SortMode
	relative_to     utilpaths.Path
	unresolved_root []arc.Arc[Resource]
}

@[markused]
pub fn (mut delegate OpenPathDelegate) drop() {
	delegate.on_confirm = []Confirmation{}
	delegate.lister.drop()
	delegate.directory_state.drop()
	delegate.string_matches = []StringMatch{}
	delegate.cancel_flag.drop()
	delegate.replace_prompt = []ReplaceTask{}
	delegate.footer.drop()
	delegate.unresolved_root = []arc.Arc[Resource]{}
	delegate.prompt_root = ''.to_owned()
	delegate.relative_to = utilpaths.path('', .unix)
}

pub fn (delegate &'a OpenPathDelegate) lister_owner['a]() &'a arc.Arc[Resource] {
	return &delegate.lister.owner
}

pub struct Picker implements Drop {
pub mut:
	identity     arc.Arc[Resource]
	delegate     OpenPathDelegate
	query        string
	update_tasks []UpdateTask
}

@[markused]
pub fn (mut picker Picker) drop() {
	picker.update_tasks = []UpdateTask{}
	picker.delegate.drop()
	picker.identity.drop()
	picker.query = ''.to_owned()
}

pub struct ModalRequest implements Drop {
pub mut:
	delegates       []OpenPathDelegate
	unresolved_root []arc.Arc[Resource]
	suggested_name  []string
}

@[markused]
pub fn (mut request ModalRequest) drop() {
	request.delegates = []OpenPathDelegate{}
	request.unresolved_root = []arc.Arc[Resource]{}
	request.suggested_name = []string{}
}

pub struct ListPoll {
pub:
	ready         bool
	paths         []DirectoryItem
	error_message []string
}

pub struct FuzzyPoll {
pub:
	ready   bool
	matches []StringMatch
}

pub struct ReplacePoll {
pub:
	ready  bool
	answer ?int
}

pub enum UpdateStage {
	listing
	filtering
	fuzzy
	complete
}

pub struct UpdateTask implements Drop {
pub mut:
	picker         arc.Weak[Resource]
	cancel_flag    arc.Atomic[bool]
	operations     []arc.Arc[Resource]
	entries        []arc.Arc[EntrySet]
	stage          UpdateStage
	directory      string
	suffix         string
	input_is_empty bool
	hidden_entries bool
	parent_is_root bool
	current_dir    string
	sort_mode      SortMode
	path_style     utilpaths.PathStyle
}

@[markused]
pub fn (mut task UpdateTask) drop() {
	task.operations = []arc.Arc[Resource]{}
	task.entries = []arc.Arc[EntrySet]{}
	task.picker.drop()
	task.cancel_flag.drop()
	task.directory = ''.to_owned()
	task.suffix = ''.to_owned()
	task.current_dir = ''.to_owned()
	task.stage = .complete
}

pub struct FuzzyRequest implements Drop {
pub mut:
	entries           arc.Arc[EntrySet]
	candidate_indices []int
	query             string
	smart_case        bool
	threads           bool
	max_results       int
	cancel_flag       arc.Atomic[bool]
	executor          arc.Arc[Resource]
}

@[markused]
pub fn (mut request FuzzyRequest) drop() {
	request.entries.drop()
	request.executor.drop()
	request.cancel_flag.drop()
	request.candidate_indices = []int{}
	request.query = ''.to_owned()
}

pub struct ReplaceTask implements Drop {
pub mut:
	picker             arc.Weak[Resource]
	operation          arc.Arc[Resource]
	paths              []utilpaths.Path
	open_in_new_window bool
	done               bool
}

@[markused]
pub fn (mut task ReplaceTask) drop() {
	task.operation.drop()
	task.picker.drop()
	task.paths = []utilpaths.Path{}
	task.done = true
}

pub struct Highlight {
pub:
	start int
	end   int
	color string
}

pub struct Element implements Drop {
pub mut:
	kind       string
	id         string
	text       string
	attrs      []string
	children   []Element
	positions  []int
	highlights []Highlight
	owners     []arc.Arc[Resource]
	action     string
}

@[markused]
pub fn (mut element Element) drop() {
	element.children = []Element{}
	element.owners = []arc.Arc[Resource]{}
	element.kind = ''.to_owned()
	element.id = ''.to_owned()
	element.text = ''.to_owned()
	element.attrs = []string{}
	element.positions = []int{}
	element.highlights = []Highlight{}
	element.action = ''.to_owned()
}

pub type OpenHandler = fn (workspace &Resource, lister Lister, mode PromptMode, mut host Host) arc.Arc[Resource]
pub type NewHandler = fn (workspace &Resource, lister Lister, suggested_name ?string, mut host Host) arc.Arc[Resource]

// Native operation handles own their arguments and cancel outstanding work on final Drop.
// Their wakeups call Picker.poll_tasks; no pending operation is reported as completed here.
pub interface Host {
mut:
	sort_mode() ?SortMode
	char_bag(text &string) []u8
	begin_list_directory(lister &Resource, path string) arc.Arc[Resource]
	poll_list_directory(operation &Resource) ListPoll
	background_executor() arc.Arc[Resource]
	begin_fuzzy(request FuzzyRequest) arc.Arc[Resource]
	poll_fuzzy(operation &Resource) FuzzyPoll
	watch_operation(operation &Resource, picker arc.Weak[Resource])
	wake_picker(picker arc.Weak[Resource])
	begin_replace_prompt(level string, message string, detail string, buttons []string) arc.Arc[Resource]
	poll_replace_prompt(operation &Resource) ReplacePoll
	send_paths(sender &Resource, result PathSelection) !
	send_result(sender &Resource, result []PromptResult) !
	invoke_confirmation(callback &Resource, result []PromptResult)
	custom_footer(callback &Resource) []Element
	debug_path(path &utilpaths.Path) string
	resolve_tilde(lister &Resource, path &string) string
	notify(picker_id u64)
	emit_dismiss(picker_id u64)
	observe_root(root &Resource, picker arc.Weak[Resource]) arc.Arc[Resource]
	worktree_info(root &Resource) WorktreeInfo
	project_info(workspace &Resource) ProjectInfo
	active_file_absolute_path(workspace &Resource) []utilpaths.Path
	first_visible_root(workspace &Resource) []arc.Arc[Resource]
	current_directory() !utilpaths.Path
	new_channel(paths_only bool) ChannelPair
	register_open(workspace &Resource, handler OpenHandler)
	register_new(workspace &Resource, handler NewHandler)
	default_query(lister &Resource) string
	new_picker_identity() arc.Arc[Resource]
	toggle_modal(workspace &Resource, request ModalRequest)
	file_icons_enabled() bool
	folder_icon(expanded bool, path &string) ?string
	file_icon(path &string) ?string
	dispatch_action(action string)
}

pub fn (candidate &StringMatchCandidate) clone() StringMatchCandidate {
	return StringMatchCandidate{ id: candidate.id, string: candidate.string.clone(), char_bag: candidate.char_bag.clone() }
}

pub fn (candidate &CandidateInfo) clone() CandidateInfo {
	return CandidateInfo{ path: candidate.path.clone(), is_dir: candidate.is_dir }
}

pub fn (input &UserInput) clone() UserInput {
	return UserInput{ file: input.file.clone(), exists: input.exists, is_dir: input.is_dir }
}

pub fn (value &StringMatch) clone() StringMatch {
	return StringMatch{ candidate_id: value.candidate_id, score: value.score, sort_key: value.sort_key, positions: value.positions.clone(), string: value.string.clone() }
}
