// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import encoding.utf8
import json2
import net.urllib

pub struct ThreadFileLinkParts implements IClone {
pub mut:
	path     string
	fragment ?string
}

pub struct ThreadFileLinkCandidate implements IClone {
pub mut:
	path  string
	point ?acpthread.Point
}

pub struct ThreadLinkRoot implements IClone {
pub mut:
	path           string
	name           string
	visible        bool = true
	is_single_file bool
}

pub struct ThreadLinkWorkspace implements IClone {
pub mut:
	available         bool = true
	project_available bool = true
	project_id        string
	path_style        acpthread.PathStyle
	roots             []ThreadLinkRoot
	// Existing entries distinguish percent-decoded and literal mention paths.
	project_entries map[string]string
	existing_paths  map[string]bool
}

// Populate the project snapshot for an externally retained workspace. Hosts
// refresh this snapshot on worktree changes and supply real directory entry IDs.
pub fn (mut cx ViewContext) register_thread_link_workspace(workspace string, project_id string, path_style acpthread.PathStyle, resolver &AgentCodeSpanResolver, available bool, project_available bool) {
	mut links := ThreadLinkWorkspace{ available: available, project_available: project_available, project_id: project_id, path_style: path_style }
	if previous := cx.thread_runtime.link_workspaces[workspace] {
		links.project_entries = previous.project_entries.clone()
	}
	for root in resolver.inner.project.worktrees {
		name := if root.root_name != '' {
			root.root_name.clone()
		} else {
			root.abs_path.replace('\\', '/').trim_right('/').all_after_last('/')
		}
		links.roots << ThreadLinkRoot{ path: root.abs_path.clone(), name: name, visible: root.visible, is_single_file: root.is_single_file }
		for path, _ in root.entries {
			separator := if root.path_style == .windows { '\\' } else { '/' }
			absolute := root.abs_path.trim_right('/\\') + separator + path.replace('/', separator)
			links.existing_paths[absolute.clone()] = true
		}
	}
	cx.thread_runtime.link_workspaces[workspace] = links
}

pub enum ThreadLinkStage {
	project_path
	absolute_path
	open
	mention
	complete
}

pub struct ThreadResolvedPath implements IClone {
pub mut:
	kind        string
	path        string
	worktree_id string
	is_dir      bool
}

pub struct ThreadOpenedItem implements IClone {
pub mut:
	is_editor    bool
	is_singleton bool
	editor_id    string
	buffer_id    string
}

pub struct ThreadMention implements IClone {
pub mut:
	kind            string
	abs_path        ?string
	row             u32
	column          ?u32
	thread_id       string
	name            string
	url             string
	skill_file_path string
}

pub struct ThreadMentionResult implements IClone {
pub mut:
	decoded     ?ThreadMention
	literal     ?ThreadMention
	parse_error ?string
}

pub struct ThreadLinkOperation implements IClone {
pub mut:
	id              u64
	request_id      u64
	stage           ThreadLinkStage
	workspace       string
	project_id      string
	url             string
	path_style      acpthread.PathStyle
	roots           []ThreadLinkRoot
	candidates      []ThreadFileLinkCandidate
	candidate_index int
	paths           []string
	path_index      int
	point           ?acpthread.Point
	failures        []string
}

fn thread_path_has_root(path string, style acpthread.PathStyle) bool {
	if path.starts_with('/') { return true }
	if style == .posix { return false }
	return path.starts_with('\\') || (path.len > 2 && path[0].is_letter() && path[1] == `:` && path[2] in [
		`/`,
		`\\`,
	])
}

// thread_view.rs:14783
pub fn file_link_parts(input string, path_style acpthread.PathStyle) ?ThreadFileLinkParts {
	mut path := input.clone()
	mut fragment := ?string(none)
	if hash := input.index('#') {
		path = input[..hash].clone()
		fragment = input[hash + 1..].clone()
	}
	if !thread_path_has_root(path.clone(), path_style) {
		if parsed := urllib.parse(input) {
			if parsed.scheme != '' && (!parsed.scheme.contains('.') || parsed.path.trim(':') == '' || thread_parse_path_position(path.clone()).path.to_lower() != parsed.scheme.to_lower()) {
				return none
			}
		}
	}
	return ThreadFileLinkParts{ path: path, fragment: fragment }
}

fn thread_hex_digit(byte u8) ?u8 {
	return match byte {
		`0`...`9` { byte - `0` }
		`a`...`f` { byte - `a` + 10 }
		`A`...`F` { byte - `A` + 10 }
		else { return none }
	}
}

fn thread_decode_path_escapes(path string) string {
	mut decoded := []u8{cap: path.len}
	mut index := 0
	for index < path.len {
		if path[index] == `%` && index + 2 < path.len {
			if high := thread_hex_digit(path[index + 1]) {
				if low := thread_hex_digit(path[index + 2]) {
					byte := high * 16 + low
					if byte !in [`/`, `\\`] {
						decoded << byte
						index += 3
						continue
					}
				}
			}
		}
		decoded << path[index]
		index++
	}
	text := decoded.bytestr()
	if !utf8.validate_str(text) { return path.clone() }
	return text
}

fn thread_native_windows_path(path string) string {
	if path.len > 3 && path[0] == `/` && path[1].is_letter() && path[2] == `:` && path[3] in [
		`/`,
		`\\`,
	] {
		return path[1..2].to_upper() + ':\\' + path[4..].replace('/', '\\')
	}
	if path.len > 2 && path[0] == `/` && path[1] >= `a` && path[1] <= `z` && path[2] in [
		`/`,
		`\\`,
	] {
		return path[1..2].to_upper() + ':\\' + path[3..].replace('/', '\\')
	}
	if path.len > 1 && path[0].is_letter() && path[1] == `:` {
		return path[..1].to_upper() + ':' + path[2..].replace('/', '\\')
	}
	return path.replace('/', '\\')
}

fn thread_source_position_from_fragment(fragment string) ?acpthread.Point {
	mut remaining := if fragment.starts_with('L') {
		fragment[1..].clone()
	} else {
		fragment.clone()
	}
	remaining = remaining.all_before('-')
	mut separator := -1
	for index, byte in remaining {
		if byte in [`,`, `:`, `C`] {
			separator = index
			break
		}
	}
	line_text := if separator < 0 { remaining.clone() } else { remaining[..separator].clone() }
	row := thread_parse_fragment_number(line_text) or { return none }
	if row == 0 { return none }
	mut column := u32(0)
	if separator >= 0 {
		if parsed := thread_parse_fragment_number(remaining[separator + 1..]) {
			if parsed > 0 { column = parsed - 1 }
		}
	}
	return acpthread.Point{ row: row - 1, column: column }
}

// thread_view.rs:14801
pub fn file_link_candidates(path string, fragment_point ?acpthread.Point, path_style acpthread.PathStyle) []ThreadFileLinkCandidate {
	if path_style == .windows && thread_path_has_root(path.clone(), path_style) && !thread_windows_file_link_is_path(path.clone()) {
		return []ThreadFileLinkCandidate{}
	}
	decoded := thread_decode_path_escapes(path.clone())
	mut inputs := [decoded.clone()]
	if decoded != path { inputs << path.clone() }
	mut candidates := []ThreadFileLinkCandidate{}
	for input in inputs {
		if path_style == .windows && thread_path_has_root(path.clone(), path_style) {
			native := thread_native_windows_path(input)
			position := thread_parse_path_position(native)
			if row := position.row {
				if row == 0 { continue }
				column := position.column or { 1 }
				candidates << ThreadFileLinkCandidate{
					path:  position.path.clone()
					point: fragment_point or {
						acpthread.Point{
							row:    row - 1
							column: if column > 0 {
								column - 1
							} else {
								0
							}
						}
					}
				}
			} else {
				candidates << ThreadFileLinkCandidate{ path: position.path.clone(), point: fragment_point }
			}
			continue
		}
		normalized := if path_style == .windows { input.replace('\\', '/') } else { input.clone() }
		candidates << ThreadFileLinkCandidate{ path: normalized.clone(), point: fragment_point }
		position := thread_parse_path_position(normalized)
		if row := position.row {
			if row > 0 {
				column := position.column or { 1 }
				candidates << ThreadFileLinkCandidate{
					path:  position.path.clone()
					point: fragment_point or {
						acpthread.Point{
							row:    row - 1
							column: if column > 0 {
								column - 1
							} else {
								0
							}
						}
					}
				}
			}
		}
	}
	return candidates
}

// thread_view.rs:14520
pub fn open_link(url string, workspace string, mut window Window, mut cx ViewContext) u64 {
	state := cx.thread_runtime.link_workspaces[workspace] or { return 0 }
	if !state.available { return 0 }
	mut path_url := url.clone()
	if path_url.len >= 2 && path_url.starts_with('`') && path_url.ends_with('`') {
		path_url = path_url[1..path_url.len - 1].clone()
	}
	id := cx.allocate_task_id()
	mut operation := ThreadLinkOperation{ id: id, workspace: workspace.clone(), project_id: state.project_id.clone(), url: url.clone(), path_style: state.path_style }
	if parts := file_link_parts(path_url, state.path_style) {
		if parts.path != '' {
			if !state.project_available { return 0 }
			point := if fragment := parts.fragment {
				thread_source_position_from_fragment(fragment)
			} else {
				none
			}
			operation.candidates = file_link_candidates(parts.path.clone(), point, state.path_style)
			for root in state.roots {
				if root.visible && !root.is_single_file { operation.roots << root.clone() }
			}
			cx.thread_runtime.link_operations[id] = operation
			cx.start_thread_link_candidate(id)
			return id
		}
	}
	operation.stage = .mention
	operation.request_id = cx.begin_thread_request('mention.parse_hyperlink', {
		'url':             url
		'path_style':      state.path_style.str()
		'include_literal': 'true'
	})
	cx.thread_runtime.link_operations[id] = operation
	return id
}

fn (mut cx ViewContext) start_thread_link_candidate(id u64) {
	mut operation := cx.thread_runtime.link_operations[id] or { return }
	if operation.candidate_index >= operation.candidates.len {
		paths := operation.roots.map(it.path).join(', ')
		details := if operation.failures.len == 0 {
			'no candidate file paths'
		} else {
			operation.failures.join('; ')
		}
		cx.log_error('Could not resolve agent file link ${operation.url} against project roots [${paths}]: ${details}')
		operation.stage = .complete
	} else {
		candidate := operation.candidates[operation.candidate_index].clone()
		operation.point = candidate.point
		operation.stage = .project_path
		operation.request_id = cx.begin_thread_request('project.project_path_for_file_link', {
			'project':    operation.project_id.clone()
			'path':       candidate.path.clone()
			'path_style': operation.path_style.str()
		})
	}
	cx.thread_runtime.link_operations[id] = operation
}

fn thread_link_absolute_paths(candidate string, roots []ThreadLinkRoot, style acpthread.PathStyle) []string {
	if thread_path_has_root(candidate.clone(), style) || candidate.starts_with('~') {
		return [candidate.clone()]
	}
	mut paths := []string{}
	separator := if style == .windows { '\\' } else { '/' }
	for root in roots {
		mut relative := []string{}
		if candidate == root.name {
			relative << ''
		} else if candidate.starts_with(root.name + '/') || (style == .windows && candidate.starts_with(root.name + '\\')) {
			relative << candidate[root.name.len + 1..].clone()
		}
		relative << candidate.clone()
		for path in relative {
			if !thread_path_has_root(path.clone(), style) {
				paths << root.path.trim_right(if style == .windows { '/\\' } else { '/' }) + separator + path
			}
		}
	}
	return paths
}

fn (mut cx ViewContext) start_thread_absolute_candidate(id u64) {
	mut operation := cx.thread_runtime.link_operations[id] or { return }
	for operation.path_index < operation.paths.len {
		path := operation.paths[operation.path_index].clone()
		if !utf8.validate_str(path) {
			operation.failures << '${path}: path is not valid UTF-8'
			operation.path_index++
			continue
		}
		operation.stage = .absolute_path
		operation.request_id = cx.begin_thread_request('project.resolve_abs_file_link', {
			'project': operation.project_id.clone()
			'path':    path
		})
		cx.thread_runtime.link_operations[id] = operation
		return
	}
	operation.candidate_index++
	cx.thread_runtime.link_operations[id] = operation
	cx.start_thread_link_candidate(id)
}

fn (mut cx ViewContext) open_thread_resolved_link(id u64, target ThreadResolvedPath) {
	mut operation := cx.thread_runtime.link_operations[id] or { return }
	operation.stage = .open
	operation.request_id = cx.begin_thread_request('workspace.open_resolved_path', {
		'workspace': operation.workspace.clone()
		'target':    json2.encode(target)
	})
	cx.thread_runtime.link_operations[id] = operation
}

pub fn (mut cx ViewContext) poll_thread_link(id u64, mut window Window) {
	mut operation := cx.thread_runtime.link_operations[id] or { return }
	if operation.stage == .complete { return }
	state := cx.thread_runtime.link_workspaces[operation.workspace] or {
		cx.cancel_thread_request(operation.request_id)
		operation.stage = .complete
		cx.thread_runtime.link_operations[id] = operation
		return
	}
	if !state.available || (operation.stage != .mention && (!state.project_available || state.project_id != operation.project_id)) {
		cx.cancel_thread_request(operation.request_id)
		operation.stage = .complete
		cx.thread_runtime.link_operations[id] = operation
		return
	}
	response := cx.thread_request_result(operation.request_id) or {
		if operation.stage == .absolute_path {
			operation.failures << '${operation.paths[operation.path_index]}: ${err.msg()}'
			operation.path_index++
			cx.thread_runtime.link_operations[id] = operation
			cx.start_thread_absolute_candidate(id)
			return
		}
		cx.log_error(err.msg())
		if operation.stage == .mention {
			cx.effect(HostEffect{
				kind:    'workspace.open_url_or_file'
				payload: {
					'workspace': operation.workspace.clone()
					'url':       operation.url.clone()
				}
			})
		}
		operation.stage = .complete
		cx.thread_runtime.link_operations[id] = operation
		return
	}
	value := response.value or { return }
	match operation.stage {
		.project_path, .absolute_path {
			if value != 'null' {
				target := json2.decode[ThreadResolvedPath](value) or {
					cx.log_error(err.msg())
					operation.stage = .complete
					cx.thread_runtime.link_operations[id] = operation
					return
				}
				cx.open_thread_resolved_link(id, target)
				return
			}
			if operation.stage == .project_path {
				candidate := operation.candidates[operation.candidate_index].clone()
				operation.paths = thread_link_absolute_paths(candidate.path, operation.roots.clone(), operation.path_style)
				operation.path_index = 0
			} else {
				operation.failures << '${operation.paths[operation.path_index]}: no matching file'
				operation.path_index++
			}
			cx.thread_runtime.link_operations[id] = operation
			cx.start_thread_absolute_candidate(id)
			return
		}
		.open {
			if point := operation.point {
				item := json2.decode[ThreadOpenedItem](value) or {
					cx.log_error(err.msg())
					operation.stage = .complete
					cx.thread_runtime.link_operations[id] = operation
					return
				}
				if item.is_editor && item.is_singleton {
					cx.effect(HostEffect{
						kind:    'editor.go_to_singleton_buffer_point'
						payload: {
							'editor':                 item.editor_id.clone()
							'buffer':                 item.buffer_id.clone()
							'row':                    point.row.str()
							'column':                 point.column.str()
							'convert_external_input': 'true'
						}
					})
				}
			}
			operation.stage = .complete
		}
		.mention {
			mentions := json2.decode[ThreadMentionResult](value) or {
				cx.log_error(err.msg())
				operation.stage = .complete
				cx.thread_runtime.link_operations[id] = operation
				return
			}
			if failure := mentions.parse_error { cx.log_error(failure.clone()) }
			if decoded := mentions.decoded {
				mut mention := decoded.clone()
				if literal := mentions.literal {
					decoded_resolves := if path := decoded.abs_path {
						path in state.project_entries || state.existing_paths[path]
					} else {
						false
					}
					literal_resolves := if path := literal.abs_path {
						path in state.project_entries || state.existing_paths[path]
					} else {
						false
					}
					if !decoded_resolves && literal_resolves { mention = literal.clone() }
				}
				cx.dispatch_thread_mention(mention, &operation, &state, mut window)
			} else {
				cx.effect(HostEffect{
					kind:    'workspace.open_url_or_file'
					payload: {
						'workspace': operation.workspace.clone()
						'url':       operation.url.clone()
					}
				})
			}
			operation.stage = .complete
		}
		.complete {}
	}
	cx.thread_runtime.link_operations[id] = operation
}

fn (mut cx ViewContext) dispatch_thread_mention(mention ThreadMention, operation &ThreadLinkOperation, state &ThreadLinkWorkspace, mut window Window) {
	mut payload := {
		'workspace': operation.workspace.clone()
	}
	if path := mention.abs_path { payload['path'] = path.clone() }
	match mention.kind {
		'file', 'symbol', 'selection' {
			if mention.abs_path == none { return }
			if mention.kind != 'file' {
				payload['row'] = mention.row.str()
				payload['column'] = if mention.kind == 'symbol' {
					'0'
				} else {
					(mention.column or { 0 }).str()
				}
			}
			cx.effect(HostEffect{ kind: 'workspace.open_abs_path_at_point', payload: payload })
		}
		'directory' {
			path := mention.abs_path or { return }
			entry := state.project_entries[path] or { return }
			payload['entry_id'] = entry.clone()
			cx.effect(HostEffect{ kind: 'project.reveal_in_project_panel', payload: payload })
		}
		'thread' {
			payload['thread_id'] = mention.thread_id.clone()
			payload['name'] = mention.name.clone()
			cx.effect(HostEffect{ kind: 'agent_panel.open_thread', payload: payload })
		}
		'fetch' {
			cx.effect(HostEffect{
				kind:    'open_url'
				payload: {
					'url': mention.url.clone()
				}
			})
		}
		'rule' {
			payload['name'] = mention.name.clone()
			cx.effect(HostEffect{ kind: 'ui.open_migrated_rule', payload: payload })
		}
		'skill' {
			payload['path'] = mention.skill_file_path.clone()
			payload['focus'] = 'true'
			cx.effect(HostEffect{ kind: 'workspace.open_abs_path', payload: payload })
		}
		'pasted_image', 'diagnostics', 'terminal_selection', 'git_diff', 'merge_conflict' {}
		else { cx.log_error('Unknown mention variant: ${mention.kind}') }
	}
}
