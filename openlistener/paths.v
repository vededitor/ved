// SPDX-License-Identifier: GPL-3.0-or-later
module openlistener

pub fn derive_paths_with_position(host &Host, path_strings &[]string) ![]PathWithPosition {
	mut result := []PathWithPosition{cap: path_strings.len}
	for original in path_strings {
		reply := call(host, HostRequest{op: .parse_path_position, text: original.clone()})!
		mut parsed := reply.path.clone()
		// If the unparsed path string actually points to an existing file or directory, use it
		// instead of parsing out the line/col number. This matters for paths whose final
		// component looks like a position suffix, e.g. a folder named `Test (3)` would
		// otherwise be parsed as `Test ` at row 3.
		// Colon : is not valid in NTFS file names, so skip this logic if colon on windows.
		filename := call(host, HostRequest{op: .path_file_name, text: original.clone()})!
		has_colon := !filename.available || filename.text.contains(':')
		if (!has_colon || !host.windows) && parsed.row.present && parsed.path != *original {
			file := call(host, HostRequest{op: .is_file, text: original.clone()})!
			mut exists := file.boolean
			if !exists { directory := call(host, HostRequest{op: .is_directory, text: original.clone()})!; exists = directory.boolean }
			if exists { parsed = PathWithPosition{path: original.clone()} }
		}
		if canonicalized := call(host, HostRequest{op: .canonicalize, text: parsed.path.clone()}) { parsed.path = canonicalized.text.clone() }
		result << parsed
	}
	return result
}

struct Canonicalized implements Owned {
	ok bool
	path string
	error_text string
}
fn finish_canonicalize(host &Host, task &HostReply, path &string) Canonicalized {
	if task.code != 0 { return Canonicalized{error_text: 'opening --diff path ${debug_text(path)}: ${task.text}'} }
	result := call(host, HostRequest{op: .finish_canonicalize, handles: task.handles.clone()}) or { return Canonicalized{error_text: 'opening --diff path ${debug_text(path)}: ${err.msg()}'} }
	return Canonicalized{ok: true, path: result.text.clone()}
}
pub fn open_paths_with_positions(path_positions &[]PathWithPosition, diff_paths &[]DiffPair, diff_all bool, options OpenOptions, host &Host) !OpenResult {
	mut paths := []string{cap: path_positions.len}
	for position in path_positions { paths << position.path.clone() }
	opened := call(host, HostRequest{op: .workspace_open_paths, texts: paths.clone(), options: options})!
	window := one_handle(&opened)!
	mut items := opened.items.clone()
	if diff_all && diff_paths.len != 0 {
		mut pairs := []DiffPair{cap: diff_paths.len}
		for pair in diff_paths {
			pair_paths := [pair.old_path.clone(), pair.new_path.clone()]
			parsed := derive_paths_with_position(host, &pair_paths)!
			if parsed.len < 2 { continue }
			pairs << DiffPair{old_path: parsed[0].path.clone(), new_path: parsed[1].path.clone()}
		}
		if reply := call(host, HostRequest{op: .open_multi_diff, handles: [window.clone()], diff_pairs: pairs}) {
			if reply.available {
				if reply.code != 0 { log_error(host, reply.text.clone()) }
				else { owner := one_handle(&reply)!; items << ItemResult{present: true, items: [owner]} }
			}
		}
	} else {
		weak := borrow_workspace_weak(host, &window)!
		for pair in diff_paths {
			pair_paths := [pair.old_path.clone(), pair.new_path.clone()]
			parsed := derive_paths_with_position(host, &pair_paths)!
			if parsed.len < 2 { continue }
			// Both futures are started before either is awaited, as in futures::join!.
			old_task := call(host, HostRequest{op: .begin_canonicalize, text: parsed[0].path.clone()}) or { HostReply{code: 1, text: err.msg()} }
			new_task := call(host, HostRequest{op: .begin_canonicalize, text: parsed[1].path.clone()}) or { HostReply{code: 1, text: err.msg()} }
			old_path := finish_canonicalize(host, &old_task, &parsed[0].path)
			new_path := finish_canonicalize(host, &new_task, &parsed[1].path)
			if !old_path.ok || !new_path.ok {
				if !old_path.ok { items << ItemResult{present: true, failed: true, error_text: old_path.error_text.clone()} }
				if !new_path.ok { items << ItemResult{present: true, failed: true, error_text: new_path.error_text.clone()} }
				continue
			}
			row := parsed[1].row
			column := parsed[1].column
			position := Position{present: row.present, row: if row.value > 0 { row.value - 1 } else { 0 }, column: if column.present && column.value > 0 { column.value - 1 } else { 0 }}
			if reply := call(host, HostRequest{op: .open_file_diff, handles: [window.clone()], weak_handles: [weak.clone()], texts: [old_path.path.clone(), new_path.path.clone()], position: position}) {
				if reply.available {
					if reply.code != 0 { log_error(host, reply.text.clone()) }
					else { owner := one_handle(&reply)!; items << ItemResult{present: true, items: [owner]} }
				}
			}
		}
	}
	for index in 0 .. int_min(items.len, paths.len) {
		if items[index].present && items[index].failed {
			path := paths[index].clone()
			items[index].error_text = 'error opening ${debug_text(&path)}: ${items[index].error_text}'
		}
	}
	mut navigation := []ItemResult{cap: items.len}
	for item in items {
		if item.present && !item.failed { navigation << item.clone() }
		else { navigation << ItemResult{} }
	}
	call(host, HostRequest{op: .navigate_positions, handles: [window.clone()], items: navigation, paths: path_positions.clone()})!
	return OpenResult{window: window.clone(), items: items}
}
fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn borrow_workspace_weak(host &Host, window &Native) !WeakNative {
	reply := call(host, HostRequest{op: .workspace_weak, handles: [window.clone()]})!
	workspace := one_handle(&reply)!
	return workspace.downgrade()
}
