module openpathprompt

import sync.arc

pub fn (mut delegate OpenPathDelegate) update_matches(query string, picker &arc.Arc[Resource], mut host Host) UpdateTask {
	input_is_empty := query.len == 0
	parts := get_dir_and_suffix(query, delegate.path_style)
	resolved_dir := delegate.resolve_path(&parts.directory)
	state := &delegate.directory_state
	cached := match state.kind {
		.list { state.parent_path == parts.directory }
		.create {
			state.parent_path == parts.directory && state.user_input.len > 0 && state.user_input[0].file.string == parts.suffix
		}
		.none { false }
	}
	mut operations := []arc.Arc[Resource]{}
	if !cached {
		operations << host.begin_list_directory(delegate.lister.owner.get(), resolved_dir)
		host.watch_operation(operations[0].get(), picker.downgrade())
	}
	delegate.cancel_flag.store(true)
	delegate.cancel_flag = arc.new_atomic(false)
	return UpdateTask{
		picker:         picker.downgrade()
		cancel_flag:    delegate.cancel_flag.clone()
		operations:     operations
		stage:          if cached {
			.filtering
		} else {
			.listing
		}
		parent_is_root: delegate.prompt_root == parts.directory
		directory:      parts.directory
		suffix:         parts.suffix
		input_is_empty: input_is_empty
		hidden_entries: delegate.hidden_entries
		current_dir:    delegate.current_dir()
		sort_mode:      delegate.sort_mode
		path_style:     delegate.path_style
	}
}

fn picker_is_live(weak &arc.Weak[Resource], picker &Picker) bool {
	mut strong := weak.upgrade() or { return false }
	matches := strong.get().id == picker.identity.get().id
	strong.drop()
	return matches
}

fn (mut task UpdateTask) finish() bool {
	task.drop()
	return true
}

fn (mut task UpdateTask) apply_listing(result ListPoll, mut picker Picker, mut host Host) {
	create := picker.delegate.directory_state.kind == .create || (picker.delegate.directory_state.kind == .none && picker.delegate.directory_state.create)
	if !create {
		if result.error_message.len > 0 {
			picker.delegate.directory_state = DirectoryState{ kind: .list, parent_path: task.directory.clone(), entries: arc.new(EntrySet{}), error_message: [result.error_message[0].clone()] }
		} else {
			entries := path_candidates(task.parent_is_root, result.paths, task.sort_mode, task.path_style, mut host)
			picker.delegate.directory_state = DirectoryState{ kind: .list, parent_path: task.directory.clone(), entries: arc.new(EntrySet{ entries: entries }) }
		}
		return
	}
	if result.error_message.len > 0 {
		picker.delegate.directory_state = DirectoryState{ kind: .create, parent_path: task.directory.clone(), entries: arc.new(EntrySet{}), user_input: [UserInput{ file: make_candidate(0, task.suffix.clone(), mut host) }] }
		return
	}
	mut entries := path_candidates(task.parent_is_root, result.paths, task.sort_mode, task.path_style, mut host)
	entries.reverse_in_place()
	mut retained := []CandidateInfo{}
	mut exists := false
	mut is_dir := false
	mut max_id := -1
	for entries.len > 0 {
		entry := entries.pop()
		if entry.path.id > max_id { max_id = entry.path.id }
		if entry.path.string == task.suffix {
			exists = true
			is_dir = entry.is_dir
		}
		if !exists || is_dir { retained << entry }
	}
	input := if task.suffix.len == 0 {
		[]UserInput{}
	} else {
		[UserInput{ file: make_candidate(max_id + 1, task.suffix.clone(), mut host), exists: exists, is_dir: is_dir }]
	}
	picker.delegate.directory_state = DirectoryState{ kind: .create, parent_path: task.directory.clone(), entries: arc.new(EntrySet{ entries: retained }), user_input: input }
}

fn (mut task UpdateTask) filter_entries(mut picker Picker, mut host Host) bool {
	kind := picker.delegate.directory_state.kind
	create := kind == .create || (kind == .none && picker.delegate.directory_state.create)
	has_error := picker.delegate.directory_state.error_message.len > 0
	mut new_entries := clone_entries(&picker.delegate.directory_state)
	if !task.hidden_entries {
		for i := new_entries.len - 1; i >= 0; i-- {
			if new_entries[i].path.string.starts_with('.') { new_entries.delete(i) }
		}
	}
	mut max_id := 0
	for i in 0 .. new_entries.len {
		if new_entries[i].path.id > max_id { max_id = new_entries[i].path.id }
	}
	if task.suffix.len == 0 {
		prepend := !task.input_is_empty && kind == .list && !has_error
		mut has_current := false
		for i in 0 .. new_entries.len {
			if new_entries[i].path.string == task.current_dir {
				has_current = true
				break
			}
		}
		if prepend && !has_current {
			new_entries.insert(0, CandidateInfo{ path: make_candidate(max_id + 1, task.current_dir.clone(), mut host), is_dir: true })
		}
		mut matches := []StringMatch{}
		for i in 0 .. new_entries.len {
			matches << StringMatch{ candidate_id: new_entries[i].path.id, string: new_entries[i].path.string.clone() }
		}
		picker.delegate.selected = 0
		picker.delegate.string_matches = matches
		picker.delegate.directory_state = DirectoryState{ kind: if create { .create } else { .list }, parent_path: task.directory.clone(), entries: arc.new(EntrySet{ entries: new_entries }) }
		host.notify(picker.identity.get().id)
		return true
	}
	mut candidates := []int{}
	for i in 0 .. new_entries.len {
		if create && !new_entries[i].is_dir && new_entries[i].path.string == task.suffix {
			continue
		}
		if task.suffix.len > 0 && new_entries[i].path.string == task.current_dir { continue }
		candidates << i
	}
	task.entries = [arc.new(EntrySet{ entries: new_entries })]
	request := FuzzyRequest{ entries: task.entries[0].clone(), candidate_indices: candidates, query: task.suffix.clone(), smart_case: false, threads: true, max_results: 100, cancel_flag: task.cancel_flag.clone(), executor: host.background_executor() }
	task.operations = [host.begin_fuzzy(request)]
	host.watch_operation(task.operations[0].get(), task.picker.clone())
	task.stage = .fuzzy
	return false
}

fn match_prefix_rank(value &StringMatch, entries &EntrySet, suffix &string) int {
	for i in 0 .. entries.entries.len {
		if entries.entries[i].path.id == value.candidate_id {
			return if has_prefix(&entries.entries[i].path.string, suffix) { 1 } else { 2 }
		}
	}
	return 0
}

fn (mut task UpdateTask) finish_matches(result FuzzyPoll, mut picker Picker, mut host Host) {
	picker.delegate.selected = 0
	picker.delegate.string_matches = result.matches.clone()
	entries := task.entries[0].get()
	for i in 0 .. picker.delegate.string_matches.len {
		rank := match_prefix_rank(picker.delegate.string_matches[i], entries, &task.suffix)
		picker.delegate.string_matches[i].sort_key = rank
	}
	picker.delegate.string_matches.sort_with_compare(compare_matches)
	create := picker.delegate.directory_state.kind == .create || (picker.delegate.directory_state.kind == .none && picker.delegate.directory_state.create)
	mut input := []UserInput{}
	if create {
		id := if picker.delegate.directory_state.kind == .create && picker.delegate.directory_state.user_input.len > 0 {
			picker.delegate.directory_state.user_input[0].file.id
		} else {
			0
		}
		exists := picker.delegate.directory_state.kind == .create && picker.delegate.directory_state.user_input.len > 0 && picker.delegate.directory_state.user_input[0].exists
		is_dir := picker.delegate.directory_state.kind == .create && picker.delegate.directory_state.user_input.len > 0 && picker.delegate.directory_state.user_input[0].is_dir
		input = [UserInput{ file: make_candidate(id, task.suffix.clone(), mut host), exists: exists, is_dir: is_dir }]
	}
	picker.delegate.directory_state = DirectoryState{ kind: if create { .create } else { .list }, parent_path: task.directory.clone(), entries: task.entries.pop(), user_input: input }
	host.notify(picker.identity.get().id)
}

pub fn (mut task UpdateTask) poll(mut picker Picker, mut host Host) bool {
	if task.stage == .complete { return true }
	if !picker_is_live(&task.picker, &picker) { return task.finish() }
	if task.stage == .listing {
		result := host.poll_list_directory(task.operations[0].get())
		if !result.ready { return false }
		task.operations = []arc.Arc[Resource]{}
		if task.cancel_flag.load() { return task.finish() }
		task.apply_listing(result, mut picker, mut host)
		task.stage = .filtering
	}
	if task.stage == .filtering {
		if task.filter_entries(mut picker, mut host) { return task.finish() }
	}
	if task.stage == .fuzzy {
		result := host.poll_fuzzy(task.operations[0].get())
		if !result.ready { return false }
		task.operations = []arc.Arc[Resource]{}
		if task.cancel_flag.load() { return task.finish() }
		task.finish_matches(result, mut picker, mut host)
		return task.finish()
	}
	return false
}

fn clone_entries(state &DirectoryState) []CandidateInfo {
	if state.kind == .create || (state.kind == .list && state.error_message.len == 0) {
		return state.entries.get().entries.clone()
	}
	return []CandidateInfo{}
}

fn has_prefix(text &string, prefix &string) bool {
	if prefix.len > text.len { return false }
	for i in 0 .. prefix.len { if (*text)[i] != (*prefix)[i] { return false } }
	return true
}

fn compare_matches(a &StringMatch, b &StringMatch) int {
	if a.sort_key != b.sort_key { return if a.sort_key < b.sort_key { -1 } else { 1 } }
	return if a.candidate_id < b.candidate_id {
		-1
	} else if a.candidate_id > b.candidate_id {
		1
	} else {
		0
	}
}
