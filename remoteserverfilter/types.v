module remoteserverfilter

import sync.arc

pub enum EntryKind { project ssh_config }

pub struct ProjectEntry implements IClone {
pub:
	paths []string
}

// The sibling RemoteEntry supplies its displayed host and optional search alias.
pub struct RemoteEntry implements IClone {
pub:
	kind EntryKind
	display_host string
	host_alias ?string
	projects []ProjectEntry
}

pub struct StringMatchCandidate implements IClone {
pub:
	id int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score f64
	positions []int
	text string
}

pub struct CandidateMeta {
pub:
	server_index int
	project_index ?int
	display_host_byte_len int
	match_host_byte_len int
}

pub struct FilterData implements IClone {
pub:
	candidates []StringMatchCandidate
	meta []CandidateMeta
	server_count int
}

pub struct FilteredServer implements IClone {
pub:
	server_index int
	host_positions []int
	project_matches []FilteredProject
	score f64
}

pub struct FilteredProject implements IClone {
pub:
	project_index int
	path_positions []int
}

pub enum Case { smart }
pub enum LengthPenalty { off on }

pub struct MatchOptions {
pub:
	max_results_all bool = true
	case_mode Case = .smart
	length_penalty LengthPenalty = .on
}

// Concrete executors own their native captures and implement Drop when needed.
pub interface BackgroundExecutor {
	identity() u64
}

pub struct MatchRequest {
pub:
	candidates []StringMatchCandidate
	query string
	options MatchOptions
	cancel arc.Atomic[bool] @[required]
	executor BackgroundExecutor
}

pub interface MatchOperation {
mut:
	await_matches() []StringMatch
}

pub struct MatchTask implements Owned, Drop {
mut:
	operations []MatchOperation
}

pub fn match_task(operation MatchOperation) MatchTask {
	return MatchTask{operations: [operation]}
}

fn (mut task MatchTask) drop() { task.operations = []MatchOperation{} }

fn await_matches(task MatchTask) []StringMatch {
	mut owner := task
	if owner.operations.len != 1 { panic('match task was already consumed') }
	mut operation := owner.operations.pop()
	matches := operation.await_matches()
	drop_owned(operation)
	return matches
}

pub interface Matcher {
	match_strings(candidates &[]StringMatchCandidate, query &string, options &MatchOptions) []StringMatch
	match_strings_async(request MatchRequest) MatchTask
}

pub struct MissingMatcher {}
pub fn (_ &MissingMatcher) match_strings(_ &[]StringMatchCandidate, _ &string, _ &MatchOptions) []StringMatch {
	panic('fuzzy_nucleo synchronous matcher is not connected')
}
pub fn (_ &MissingMatcher) match_strings_async(_ MatchRequest) MatchTask {
	panic('fuzzy_nucleo asynchronous matcher is not connected')
}

// The source future holds immutable borrows. This owning continuation takes
// immutable snapshots instead, keeping asynchronous native work independent of
// caller stack storage. Its matcher and cancellation retain shared identity.
pub struct FilterTask implements Owned {
	data FilterData
	query string
	cancel arc.Atomic[bool] @[required]
	matcher arc.Arc[Matcher] @[required]
mut:
	executors []BackgroundExecutor
}

pub fn (task &FilterTask) candidate_count() int { return task.data.candidates.len }
