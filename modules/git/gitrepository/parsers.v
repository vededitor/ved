// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

import sync.arc
import strconv
import encoding.utf8

pub struct RelPath implements IClone {
pub:
	value string
}

pub struct RepoPath implements IClone, Drop {
	core arc.Arc[RelPath]
}

pub fn RepoPath.new(value &string) !RepoPath {
 if !utf8.validate_str(*value) { return error('non utf-8 path') }
 // RelPath::from_unix_str accepts only normalization that can borrow a slice:
 // repeated leading ./ and trailing / are allowed, interior rewrites are not.
 mut path := value.clone()
 for path.starts_with('./') { path = path[2..].clone() }
 for path.len > 1 && path.ends_with('/') { path = path[..path.len - 1].clone() }
 if path.starts_with('/') { return error('absolute path not allowed: ${path}') }
 if path.len > 0 {
  for part in path.split('/') {
   if part == '' || part == '.' || part == '..' { return error('invalid relative path ${*value}') }
  }
 }
 return RepoPath.from_rel_path(&RelPath{value: path})
}

pub fn RepoPath.from_std_path(value &string, style PathStyle) !RepoPath {
 if !utf8.validate_str(*value) { return error('non utf-8 path') }
 mut path := value.clone()
 for path.starts_with('./') || (style == .windows && path.starts_with('.\\')) { path = path[2..].clone() }
 for path.len > 1 && (path.ends_with('/') || (style == .windows && path.ends_with('\\'))) { path = path[..path.len - 1].clone() }
 if path_components(&path, style).rooted {
  return error('absolute path not allowed: ${path}')
 }
 normalized := if style == .windows { path.replace('\\', '/') } else { path.clone() }
 mut components := []string{}
 for component in normalized.split('/') {
  if component == '' || component == '.' { continue }
  if component == '..' {
   if components.len == 0 { return error('path is not relative: ${normalized}') }
   components.delete_last()
  } else { components << component.clone() }
 }
 return RepoPath.from_rel_path(&RelPath{value: components.join('/')})
}

pub fn RepoPath.from_proto(value &string) !RepoPath { return RepoPath.new(value) }
pub fn RepoPath.from_rel_path(path &RelPath) RepoPath { return RepoPath{core: arc.new(RelPath{value: path.value.clone()})} }
pub fn (path &RepoPath) clone() RepoPath { return RepoPath{core: path.core.clone()} }
@[markused]
pub fn (mut path RepoPath) drop() { path.core.drop() }
pub fn (path &RepoPath) str() string { return path.core.get().value.clone() }
pub fn (path &RepoPath) as_unix_str() string { return path.core.get().value.clone() }
pub fn (path &RepoPath) is_empty() bool { return path.core.get().value.len == 0 }
pub fn (path &RepoPath) as_std_path() string {
	if path.is_empty() { return '.'.to_owned() }
	return path.as_unix_str()
}
// The ownership compiler currently misses loans returned through this method.
// Retain a real Arc lease, or copy the immutable path, instead of exposing it.
pub fn (path &RepoPath) as_ref() arc.Arc[RelPath] { return path.core.clone() }
pub fn (path &RepoPath) deref() RelPath { return RelPath{value: path.core.get().value.clone()} }
pub fn path_count(path &RepoPath) u64 { return path.core.strong_count() }

pub struct RepoPathDescendants['a] {
pub:
	path &'a RepoPath
}

pub fn (target &RepoPathDescendants['a]) cmp_cursor['a](key &RepoPath) int {
	prefix := target.path.as_unix_str()
	value := key.as_unix_str()
	if prefix == '' || value == prefix || value.starts_with(prefix + '/') { return 1 }
	if prefix < value { return -1 }
	if prefix > value { return 1 }
	return 0
}

// repository.rs adapted L49-L53
// Format string used in graph log to get initial data for the git graph
// %H - Full commit hash
// %P - Parent hashes
// %D - Ref names
// %x00 - Null byte separator, used to split up commit data
// end repository.rs adapted L49-L53
// repository.rs adapted L56-L57
// Used to get commits that match with a search
// %H - Full commit hash
// end repository.rs adapted L56-L57
// repository.rs adapted L60-L60
// Number of commits to load per chunk for the git graph.
// end repository.rs adapted L60-L60
// repository.rs adapted L63-L63
// Default value for the `git.worktree_directory` setting.
// end repository.rs adapted L63-L63
// repository.rs adapted L66-L74
// Given the git common directory (from `commondir()`), derive the original
// repository's working directory.
//
// For a standard checkout, `common_dir` is `<work_dir>/.git`, so the parent
// is the working directory. For a git worktree, `common_dir` is the **main**
// repo's `.git` directory, so the parent is the original repo's working directory.
//
// Returns `an absent value` if `common_dir` doesn't end with `.git` (e.g. bare repos),
// because there is no working-tree root to resolve to in that case.
// end repository.rs adapted L66-L74
pub fn original_repo_path_from_common_dir(common_dir &string) Text {
	style := native_path_style()
	if path_file_name(common_dir, style) != '.git' { return Text{} }
	parent := path_parent(common_dir, style)
	return some_text(parent)
}

fn native_path_style() PathStyle {
	$if windows { return .windows }
	return .unix
}

struct PathPart implements Copy {
 start int
 end int
 kind int // 0 normal, 1 parent, 2 leading current-directory
}
struct PathParts {
 prefix int
 root_end int
 rooted bool
 verbatim bool
 parts []PathPart
}

fn separator(c u8, style PathStyle, verbatim bool) bool {
 return if style == .unix { c == `/` } else if verbatim { c == `\\` } else { c == `/` || c == `\\` }
}

fn ascii_letter(c u8) bool { return (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) }

fn component_end(path &string, begin int, style PathStyle, verbatim bool) int {
 mut end := begin
 for end < path.len && !separator((*path)[end], style, verbatim) { end++ }
 return end
}

fn path_components(path &string, style PathStyle) PathParts {
 mut prefix := 0
 mut implicit_root := false
 mut verbatim := false
 if style == .windows {
  if path.starts_with('\\\\?\\') {
   verbatim = true
   implicit_root = true
   if path[4..].starts_with('UNC\\') {
    server_end := component_end(path, 8, style, true)
    share_start := if server_end < path.len { server_end + 1 } else { server_end }
    prefix = component_end(path, share_start, style, true)
   } else if path.len >= 6 && ascii_letter((*path)[4]) && (*path)[5] == `:` && (path.len == 6 || (*path)[6] == `\\`) {
    prefix = 6
   } else { prefix = component_end(path, 4, style, true) }
  } else if path.len >= 4 && separator((*path)[0], style, false) && separator((*path)[1], style, false) && (*path)[2] == `.` && separator((*path)[3], style, false) {
   prefix = component_end(path, 4, style, false)
   implicit_root = true
  } else if path.len >= 2 && separator((*path)[0], style, false) && separator((*path)[1], style, false) {
   server_end := component_end(path, 2, style, false)
   share_start := if server_end < path.len { server_end + 1 } else { server_end }
   share_end := component_end(path, share_start, style, false)
   if server_end > 2 && share_end > share_start { prefix = share_end; implicit_root = true }
  } else if path.len >= 2 && ascii_letter((*path)[0]) && (*path)[1] == `:` { prefix = 2 }
 }
 physical_root := prefix < path.len && separator((*path)[prefix], style, verbatim)
 rooted := physical_root || implicit_root
 mut position := prefix
 if physical_root { position++ }
 root_end := position
 mut parts := []PathPart{}
 for position < path.len {
  if separator((*path)[position], style, verbatim) { position++; continue }
  end := component_end(path, position, style, verbatim)
  part := path[position..end]
  if part == '.' {
   if verbatim || (position == prefix && !rooted) { parts << PathPart{start: position, end: end, kind: 2} }
  } else {
   parts << PathPart{start: position, end: end, kind: if part == '..' { 1 } else { 0 }}
  }
  position = end
 }
 return PathParts{prefix: prefix, root_end: root_end, rooted: rooted, verbatim: verbatim, parts: parts}
}

fn path_file_name(path &string, style PathStyle) string {
 parsed := path_components(path, style)
 if parsed.parts.len == 0 { return ''.to_owned() }
 last := parsed.parts[parsed.parts.len - 1]
 if last.kind != 0 { return ''.to_owned() }
 return path[last.start..last.end].clone()
}

fn path_parent(path &string, style PathStyle) string {
 parsed := path_components(path, style)
 if parsed.parts.len == 0 { return ''.to_owned() }
 if parsed.parts.len == 1 { return path[..parsed.root_end].clone() }
 last := parsed.parts[parsed.parts.len - 2]
 return path[..last.end].clone()
}

fn path_absolute(path &string) bool {
 parsed := path_components(path, native_path_style())
 $if windows { return parsed.rooted && parsed.prefix != 0 }
 return parsed.rooted
}

fn render_path(prefix string, rooted bool, components &[]string, style PathStyle) string {
 sep := if style == .windows { '\\' } else { '/' }
 mut result := prefix.clone()
 if rooted { result += sep }
 for component in components {
  needs_separator := result != '' && !result.ends_with(sep) && !(style == .windows && result.len == 2 && result[1] == `:`)
  if needs_separator { result += sep }
  result += component.clone()
 }
 return result
}

fn join_path(base &string, tail string) string {
 style := native_path_style()
 right := path_components(&tail, style)
 if path_absolute(&tail) || right.prefix != 0 { return tail.clone() }
 left := path_components(base, style)
 if style == .windows && left.verbatim && tail != '' {
  mut components := []string{}
  mut kinds := []int{}
  mut rooted := left.root_end > left.prefix
  for part in left.parts { components << base[part.start..part.end].clone(); kinds << part.kind }
  if right.rooted { components.clear(); kinds.clear(); rooted = true }
  for part in right.parts {
   if part.kind == 2 { continue }
   if part.kind == 1 {
    if kinds.len > 0 && kinds.last() == 0 { components.delete_last(); kinds.delete_last() }
   } else { components << tail[part.start..part.end].clone(); kinds << part.kind }
  }
  return render_path(base[..left.prefix].clone(), rooted, &components, style)
 }
 if right.rooted { return base[..left.prefix] + tail }
 needs_separator := base.len > 0 && !separator((*base)[base.len - 1], style, false) && !(style == .windows && left.prefix == base.len && left.prefix == 2)
 if needs_separator {
  sep := if style == .windows { '\\' } else { '/' }
  return *base + sep + tail
 }
 return *base + tail
}

pub fn normalize_git_metadata_path(path string) !string {
 style := native_path_style()
 parsed := path_components(&path, style)
 mut prefix := path[..parsed.prefix].clone()
 rooted := parsed.root_end > parsed.prefix || (parsed.rooted && !parsed.verbatim)
 mut components := []string{}
 if parsed.prefix == 0 && !rooted && parsed.parts.len > 0 && parsed.parts[0].kind == 2 { prefix = '.'.to_owned() }
 for part in parsed.parts {
  if part.kind == 2 { continue }
  if part.kind == 1 {
   if components.len == 0 { return error('git metadata path escapes its filesystem root: ${path}') }
   components.delete_last()
  } else { components << path[part.start..part.end].clone() }
 }
 return render_path(prefix, rooted, &components, style)
}

pub fn linked_worktree_git_dir(host &Host, worktree_path &string) !string {
	dot_git_path := join_path(worktree_path, '.git')
	metadata := host.metadata(&dot_git_path, true)!
	if !metadata.is_file { return error('${dot_git_path} is not a file') }
	content := host.read_text(&dot_git_path) or { return error('failed to read ${dot_git_path}: ${err.msg()}') }
	if !content.present || !content.value.starts_with('gitdir:') { return error('worktree .git file missing gitdir pointer') }
	git_dir := content.value[7..].trim(rust_whitespace)
	return join_path(worktree_path, git_dir.clone())
}

pub fn parse_cat_file_commit(sha Oid, content &string) CommitData {
	mut parents := []Oid{}
	mut author_name := ''.to_owned()
	mut author_email := ''.to_owned()
	mut timestamp := i64(0)
	mut in_headers := true
	mut subject := Text{}
	mut message_lines := []string{}
	for line in content.split_into_lines() {
		if in_headers {
			if line == '' { in_headers = false; continue }
			if line.starts_with('parent ') {
				parent := line[7..].trim(rust_whitespace)
				if oid := Oid.from_str(&parent) { parents << oid }
			} else if line.starts_with('author ') {
				author_line := line[7..]
				if zone_index := author_line.last_index(' ') {
					name_and_timestamp := author_line[..zone_index]
					if time_index := name_and_timestamp.last_index(' ') {
						time_text := name_and_timestamp[time_index + 1..]
						timestamp = strconv.parse_int(time_text, 10, 64) or { timestamp }
						name_email := name_and_timestamp[..time_index]
						if email_index := name_email.last_index(' <') {
							author_name = name_email[..email_index].clone()
							author_email = name_email[email_index + 2..].trim_right('>').clone()
						}
					}
				}
			}
		} else {
			if !subject.present { subject = some_text(line.clone()) }
			message_lines << line.clone()
		}
	}
	return CommitData{sha: sha, parents: parents, author_name: author_name, author_email: author_email,
		commit_timestamp: timestamp, subject: subject.value.clone(), message: message_lines.join('\n')}
}

// repository.rs adapted L389-L389
// Ignore other lines: detached, locked, prunable, etc.
// end repository.rs adapted L389-L389
pub fn parse_worktrees_from_str(raw &string, main_path &Text) []Worktree {
	mut worktrees := []Worktree{}
	normalized := raw.replace('\r\n', '\n')
	for entry in normalized.split('\n\n') {
		mut path := Text{}
		mut sha := Text{}
		mut ref_name := Text{}
		mut is_bare := false
		for raw_line in entry.split_into_lines() {
			line := raw_line.trim(rust_whitespace)
			if line.starts_with('worktree ') { path = some_text(line[9..].clone()) }
			else if line.starts_with('HEAD ') { sha = some_text(line[5..].clone()) }
			else if line.starts_with('branch ') { ref_name = some_text(line[7..].clone()) }
			else if line == 'bare' { is_bare = true }
			// Detached, locked and prunable lines do not change these fields.
		}
		if path.present && sha.present {
			worktrees << Worktree{path: path.value.clone(), sha: sha.value.clone(), ref_name: ref_name,
				is_main: main_path.present && main_path.value == path.value, is_bare: is_bare}
		}
	}
	return worktrees
}

pub fn main_worktree_index(raw &string, trees &[]Worktree) ?int {
	normalized := raw.replace('\r\n', '\n')
	entry := normalized.all_before('\n\n')
	mut path := Text{}
	for raw_line in entry.split_into_lines() {
		line := raw_line.trim(rust_whitespace)
		if line == 'bare' { return none }
		if line.starts_with('worktree ') { path = some_text(line[9..].clone()) }
	}
	if !path.present { return none }
	for index, tree in trees { if tree.path == path.value { return index } }
	return none
}

pub fn parse_remote_urls(stdout &string) map[string]string {
	mut urls := map[string]string{}
	for line in stdout.split_into_lines() {
		index := line.last_index(' (fetch)') or { continue }
		suffix := line[index + 8..]
		if suffix != '' && !(suffix.starts_with(' [') && suffix.ends_with(']')) { continue }
		prefix := line[..index]
		mut split := -1
		mut byte_offset := 0
  for c in prefix.runes() {
   if utf8.is_space(c) { split = byte_offset; break }
   byte_offset += c.str().len
  }
		if split < 0 { continue }
		urls[prefix[..split].clone()] = prefix[split..].trim_left(rust_whitespace).clone()
	}
	return urls
}

pub fn parse_upstream_track(track &string) !UpstreamTracking {
	if track.len == 0 { return UpstreamTracking{} }
	if !track.starts_with('[') { return error('missing [') }
	if !track.ends_with(']') { return error('missing [') }
	mut ahead := u32(0)
	mut behind := u32(0)
	for component in track[1..track.len - 1].split(', ') {
		if component == 'gone' { return UpstreamTracking{gone: true} }
		if component.starts_with('ahead ') { ahead = u32(strconv.parse_uint(component[6..], 10, 32)!) }
		if component.starts_with('behind ') { behind = u32(strconv.parse_uint(component[7..], 10, 32)!) }
	}
	return UpstreamTracking{counts: UpstreamTrackingStatus{ahead: ahead, behind: behind}}
}

pub fn parse_branch_input(input &string) ![]Branch {
	mut branches := []Branch{}
	for line in input.split('\n') {
		if line.len == 0 { continue }
		fields := line.split('\x00')
		if fields.len < 9 { continue }
		tracking := parse_upstream_track(&fields[5]) or { continue }
		timestamp := strconv.parse_int(fields[6], 10, 64) or { continue }
		mut upstream := ?Upstream(none)
		if fields[4] != '' { upstream = Upstream{ref_name: fields[4].clone(), tracking: tracking} }
		branches << Branch{is_head: fields[0] == '*', ref_name: fields[3].clone(), upstream: upstream,
			most_recent_commit: CommitSummary{sha: fields[1].clone(), subject: fields[8].clone(),
				commit_timestamp: timestamp, author_name: fields[7].clone(), has_parent: fields[2] != ''}}
	}
	return branches
}

pub fn parse_remote_default_branch(input &string) Text {
	mut refs := map[string]string{}
	for line in input.split('\n') {
		fields := line.split('\x00')
		if fields.len >= 10 && fields[9] != '' { refs[fields[3].clone()] = fields[9].clone() }
	}
	return remote_head_branch(&refs, true)
}

pub fn remote_head_branch(refs &map[string]string, include_remote_name bool) Text {
	for remote in ['upstream', 'origin'] {
		key := 'refs/remotes/${remote}/HEAD'
		if key !in refs { continue }
		target := refs[key]
		prefix := if include_remote_name { 'refs/remotes/' } else { 'refs/remotes/${remote}/' }
		if target.starts_with(prefix) { return some_text(target[prefix.len..].clone()) }
	}
	return Text{}
}

pub fn format_branch_scan_error(output &Output) string {
	stderr := lossy_utf8(&output.stderr).trim(rust_whitespace).replace('\n', ' ')
	if stderr == '' { return 'git for-each-ref exited with ${output.status}' }
	return stderr
}

// repository.rs adapted L3645-L3645
// Format: "SHA\x00PARENT1 PARENT2...\x00REF1, REF2, ..."
// end repository.rs adapted L3645-L3645
pub fn parse_initial_graph_output(lines &[]string) []GraphCommit {
	mut commits := []GraphCommit{}
	for line in lines {
		if line.len == 0 { continue }
		fields := line.split('\x00')
		if fields.len < 2 { continue }
		sha := Oid.from_str(&fields[0]) or { continue }
		mut parents := []Oid{}
		for part in split_whitespace(&fields[1], true) { if parent := Oid.from_str(&part) { parents << parent } }
		mut names := []string{}
		if fields.len >= 3 && fields[2] != '' {
			for name in fields[2].split(', ') { if name != 'grafted' && name != 'replaced' { names << name.clone() } }
		}
		commits << GraphCommit{core: arc.new(InitialGraphCommitData{sha: sha, parents: parents, ref_names: names})}
	}
	return commits
}

pub fn parse_file_history_changed_files_output(output &string, queried &[]RepoPath, shallow &map[string]bool) []FileHistoryChangedFileSets {
 mut histories := []FileHistoryChangedFileSets{}
 for query in queried {
  mut sets := [][]RepoPath{}
  query_name := query.as_unix_str()
  for record in output.split('\x1e') {
   fields := record.split('\x00')
   if fields.len == 0 { continue }
   sha := fields[0].trim(rust_whitespace)
   if sha in shallow { continue }
   mut unique := map[string]bool{}
   for field in fields[1..] {
    path_text := field.trim_left('\n')
    if path_text == '' { continue }
    path := RepoPath.new(&path_text) or { continue }
    unique[path.as_unix_str()] = true
   }
   if query_name !in unique { continue }
   mut names := unique.keys()
   names.sort()
   mut paths := []RepoPath{}
   for name in names { paths << RepoPath.new(&name) or { continue } }
   sets << paths
  }
  histories << FileHistoryChangedFileSets{file_sets: sets}
 }
 return histories
}

pub fn git_status_args(prefixes &[]RepoPath) []string {
	mut args := ['status', '--porcelain=v1', '--untracked-files=all', '--no-renames', '-z', '--']
	for path in prefixes { args << path.as_std_path() }
	return args
}

// repository.rs adapted L3989-L3996
// Composes batch mode onto the ssh command git would otherwise pick, or returns
// `an absent value` when the only thing configured is the deprecated `GIT_SSH`.
//
// git resolves its ssh command as `GIT_SSH_COMMAND`, then `core.sshCommand`,
// then `GIT_SSH`, then plain `ssh`. Setting `GIT_SSH_COMMAND` therefore silently
// replaces a `GIT_SSH` program (e.g. plink on Windows), and since `GIT_SSH` names
// a bare program rather than a shell command there is nothing to compose onto.
// Those setups are left alone and keep whatever prompting behavior they have.
// end repository.rs adapted L3989-L3996
pub fn compose_batch_mode_ssh_command(ssh_env &Text, core_ssh &Text, git_ssh &Text) Text {
	configured := if ssh_env.present { ssh_env.value.trim(rust_whitespace) } else { core_ssh.value.trim(rust_whitespace) }
	if configured != '' { return some_text(configured + ' -o BatchMode=yes') }
	if git_ssh.present && git_ssh.value.trim(rust_whitespace) != '' { return Text{} }
	return some_text('ssh -o BatchMode=yes'.to_owned())
}

pub fn checkpoint_author_envs() map[string]string {
	return {'GIT_AUTHOR_NAME': 'Zed', 'GIT_AUTHOR_EMAIL': 'hi@zed.dev',
		'GIT_COMMITTER_NAME': 'Zed', 'GIT_COMMITTER_EMAIL': 'hi@zed.dev'}
}

pub fn paths_share_allocation(a &RepoPath, b &RepoPath) bool { return arc.ptr_eq(&a.core, &b.core) }

fn split_whitespace(value &string, unicode bool) []string {
 mut result := []string{}
 mut offset := 0
 mut start := -1
 for r in value.runes() {
  whitespace := if unicode { utf8.is_space(r) } else { r in [rune(9), 10, 11, 12, 13, 32] }
  if whitespace {
   if start >= 0 { result << value[start..offset].clone(); start = -1 }
  } else if start < 0 { start = offset }
  offset += r.str().len
 }
 if start >= 0 { result << value[start..offset].clone() }
 return result
}
