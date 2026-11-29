module lspstore

import json2

pub enum FileOperationPatternKind {
	file
	folder
}

pub struct RenameRegistrationFilter implements IClone {
pub mut:
	scheme      ?string
	pattern     string
	kind        ?FileOperationPatternKind
	ignore_case bool
}

pub struct RenameActionPredicate implements IClone {
pub mut:
	glob        WatcherGlob
	kind        ?FileOperationPatternKind
	ignore_case bool
}

pub fn RenameActionPredicate.try_from(filter &RenameRegistrationFilter) !RenameActionPredicate {
	return RenameActionPredicate{ glob: compile_lsp_watcher_glob(filter.pattern.clone(), filter.ignore_case)!, kind: filter.kind, ignore_case: filter.ignore_case }
}

pub fn (predicate &RenameActionPredicate) eval(path string, is_dir bool) bool {
	if kind := predicate.kind {
		if kind != (if is_dir {
			FileOperationPatternKind.folder
		} else {
			FileOperationPatternKind.file
		}) {
			return false
		}
	}
	return predicate.glob.is_match(path)
}

pub struct RenamePathsWatchedForServer implements IClone {
pub mut:
	did_rename  []RenameActionPredicate
	will_rename []RenameActionPredicate
}

pub fn (watcher &RenamePathsWatchedForServer) with_did_rename_patterns(filters ?[]RenameRegistrationFilter) RenamePathsWatchedForServer {
	mut predicates := watcher.did_rename.clone()
	if entries := filters {
		predicates.clear()
		for filter in entries {
			predicate := RenameActionPredicate.try_from(filter) or {
				eprintln(err.msg())
				continue
			}
			predicates << predicate
		}
	}
	return RenamePathsWatchedForServer{ did_rename: predicates, will_rename: watcher.will_rename.clone() }
}

pub fn (watcher &RenamePathsWatchedForServer) with_will_rename_patterns(filters ?[]RenameRegistrationFilter) RenamePathsWatchedForServer {
	mut predicates := watcher.will_rename.clone()
	if entries := filters {
		predicates.clear()
		for filter in entries {
			predicate := RenameActionPredicate.try_from(filter) or {
				eprintln(err.msg())
				continue
			}
			predicates << predicate
		}
	}
	return RenamePathsWatchedForServer{ did_rename: watcher.did_rename.clone(), will_rename: predicates }
}

pub fn (watcher &RenamePathsWatchedForServer) should_send_did_rename(path string, is_dir bool) bool {
	for predicate in watcher.did_rename { if predicate.eval(path, is_dir) { return true } }
	return false
}

pub fn (watcher &RenamePathsWatchedForServer) should_send_will_rename(path string, is_dir bool) bool {
	for predicate in watcher.will_rename { if predicate.eval(path, is_dir) { return true } }
	return false
}

pub struct LazyGlobSet implements IClone {
pub mut:
	globs    map[string][]WatcherGlob
	compiled ?[]WatcherGlob
}

pub fn (mut set LazyGlobSet) add(registration_id string, glob WatcherGlob) {
	set.globs[registration_id] << glob
	set.compiled = none
}

pub fn (mut set LazyGlobSet) remove(registration_id string) {
	if registration_id in set.globs {
		set.globs.delete(registration_id)
		set.compiled = none
	}
}

pub fn (set &LazyGlobSet) is_empty() bool { return set.globs.len == 0 }

pub fn (mut set LazyGlobSet) is_match(path string) bool {
	if set.compiled == none {
		mut compiled := []WatcherGlob{}
		for _, globs in set.globs { compiled << globs.clone() }
		set.compiled = compiled
	}
	compiled := set.compiled or { return false }
	for glob in compiled { if glob.is_match(path) { return true } }
	return false
}

pub struct AbsolutePathWatcher implements IClone {
pub mut:
	globs   LazyGlobSet
	task_id u64
}

pub struct LanguageServerWatchedPaths implements IClone {
pub mut:
	worktree_paths map[u64]LazyGlobSet
	abs_paths      map[string]AbsolutePathWatcher
}

pub fn LanguageServerWatchedPaths.spawn_abs_path_watcher(abs_path string, server_id u64, mut cx LspContext) u64 {
	return cx.begin_request(server_id, 'fs.watch', json2.encode({
		'path':       abs_path
		'observe_ms': '100'
	}))
}

pub fn (mut store LspStore) handle_abs_path_watcher_update(server_id u64, abs_path string, events []PathEvent, mut cx LspContext) bool {
	if store.mode != .local { return false }
	mut paths := store.local.language_server_watched_paths[server_id] or { return false }
	mut watcher := paths.abs_paths[abs_path] or { return false }
	mut matching := []PathEvent{}
	for event in events { if watcher.globs.is_match(event.path) { matching << event.clone() } }
	paths.abs_paths[abs_path] = watcher
	store.local.language_server_watched_paths[server_id] = paths
	store.lsp_notify_abs_paths_changed(server_id, matching, mut cx)
	return true
}

// Globset uses separator-crossing, byte-oriented wildcards by default. Document
// selectors deliberately have different matching rules, so they cannot share
// their compiled matcher with filesystem or file-operation registrations.
pub enum WatcherTokenKind {
	literal
	any
	star
	prefix
	middle
	character_class
}

pub struct WatcherToken implements IClone {
pub mut:
	kind    WatcherTokenKind
	literal u8
	members []u8
	negated bool
}

pub struct WatcherGlob implements IClone {
pub mut:
	alternatives [][]WatcherToken
	ignore_case  bool
}

fn watcher_ascii_fold(value string) string {
	mut bytes := value.bytes()
	for mut character in bytes { if character >= `A` && character <= `Z` { character += 32 } }
	return bytes.bytestr()
}

fn expand_watcher_alternatives(pattern string) ![]string {
	mut pending := [pattern.clone()]
	mut result := []string{}
	for pending.len > 0 {
		current := pending.pop()
		mut start := -1
		mut depth := 0
		mut branch_start := 0
		mut alternatives := []string{}
		mut expanded := false
		mut index := 0
		for index < current.len {
			if current[index] == `\\` {
				index += 2
				continue
			}
			if current[index] == `[` {
				index = glob_character_class_end(current.clone(), index + 1)!
				continue
			}
			if current[index] == `{` {
				if depth == 0 {
					start = index
					branch_start = index + 1
				}
				depth++
			} else if current[index] == `,` && depth == 1 {
				if index > branch_start { alternatives << current[branch_start..index].clone() }
				branch_start = index + 1
			} else if current[index] == `}` {
				if depth == 0 { return error('unopened alternation in glob') }
				depth--
				if depth == 0 {
					if index > branch_start { alternatives << current[branch_start..index].clone() }
					if alternatives.len == 0 { alternatives << '' }
					for alternative in alternatives {
						pending << current[..start] + alternative + current[index + 1..]
					}
					expanded = true
					break
				}
			}
			index++
		}
		if depth != 0 { return error('unclosed alternation in glob') }
		if !expanded { result << current }
	}
	return result
}

pub fn compile_lsp_watcher_glob(pattern string, ignore_case bool) !WatcherGlob {
	mut normalized := pattern.clone()
	$if windows {
		normalized = normalized.replace('\\', '/')
	}
	if ignore_case { normalized = watcher_ascii_fold(normalized) }
	mut alternatives := [][]WatcherToken{}
	for expanded in expand_watcher_alternatives(normalized)! {
		mut tokens := []WatcherToken{}
		mut at := 0
		for at < expanded.len {
			ch := expanded[at]
			if ch == `\\` {
				at++
				if at >= expanded.len { return error('dangling escape in glob') }
				tokens << WatcherToken{ kind: .literal, literal: expanded[at] }
				at++
				continue
			}
			if ch == `[` {
				end := glob_character_class_end(expanded.clone(), at + 1)!
				mut members := expanded[at + 1..end - 1].bytes()
				negated := members.len > 0 && members[0] in [`!`, `^`]
				if negated { members = members[1..].clone() }
				mut index := 0
				for index < members.len {
					if index + 2 < members.len && members[index + 1] == `-` {
						if members[index] > members[index + 2] {
							return error('invalid character class range')
						}
						index += 3
					} else {
						index++
					}
				}
				tokens << WatcherToken{ kind: .character_class, members: members, negated: negated }
				at = end
				continue
			}
			if ch == `*` && at + 1 < expanded.len && expanded[at + 1] == `*` {
				end := at + 2
				if tokens.len == 0 && (end == expanded.len || expanded[end] == `/`) {
					tokens << WatcherToken{ kind: if end == expanded.len { .star } else { .prefix } }
					at = end + if end < expanded.len { 1 } else { 0 }
					continue
				}
				if at > 0 && expanded[at - 1] == `/` && (end == expanded.len || expanded[end] == `/`) {
					if end == expanded.len {
						tokens << WatcherToken{ kind: .star }
						at = end
						continue
					}
					if tokens.len > 0 && tokens.last().kind == .literal && tokens.last().literal == `/` {
						tokens.delete(tokens.len - 1)
					}
					tokens << WatcherToken{ kind: .middle }
					at = end + 1
					continue
				}
			}
			tokens << WatcherToken{
				kind:    match ch {
					`*` { .star }
					`?` { .any }
					else { .literal }
				}
				literal: ch
			}
			at++
		}
		alternatives << tokens
	}
	return WatcherGlob{ alternatives: alternatives, ignore_case: ignore_case }
}

fn watcher_class_matches(token &WatcherToken, character u8) bool {
	mut member := false
	mut index := 0
	for index < token.members.len {
		if index + 2 < token.members.len && token.members[index + 1] == `-` {
			member = member || (character >= token.members[index] && character <= token.members[index + 2])
			index += 3
		} else {
			member = member || character == token.members[index]
			index++
		}
	}
	return if token.negated { !member } else { member }
}

pub fn (glob &WatcherGlob) is_match(path string) bool {
	mut candidate := path.clone()
	$if windows {
		candidate = candidate.replace('\\', '/')
	}
	if glob.ignore_case { candidate = watcher_ascii_fold(candidate) }
	for tokens in glob.alternatives {
		mut reachable := []bool{len: candidate.len + 1}
		reachable[0] = true
		for token in tokens {
			mut next := []bool{len: candidate.len + 1}
			match token.kind {
				.star {
					mut active := false
					for i in 0 .. reachable.len {
						active = active || reachable[i]
						next[i] = active
						if i < candidate.len && candidate[i] == `\n` { active = false }
					}
				}
				.prefix, .middle {
					for i in 0 .. reachable.len {
						if !reachable[i] { continue }
						if token.kind == .prefix {
							next[i] = true
						} else if i >= candidate.len || candidate[i] != `/` {
							continue
						}
						for j := i; j < candidate.len; j++ {
							if candidate[j] == `\n` { break }
							if candidate[j] == `/` { next[j + 1] = true }
						}
					}
				}
				else {
					for i in 0 .. candidate.len {
						if !reachable[i] { continue }
						matches := match token.kind {
							.literal { token.literal == candidate[i] }
							.any { candidate[i] != `\n` }
							.character_class { watcher_class_matches(&token, candidate[i]) }
							else { false }
						}
						if matches { next[i + 1] = true }
					}
				}
			}
			reachable = next.clone()
		}
		if reachable[candidate.len] { return true }
	}
	return false
}
