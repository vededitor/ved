// SPDX-License-Identifier: GPL-3.0-or-later
module gitcommit

import sync.arc
import modules.foundation.utilpaths

pub type Oid = string
pub struct PullRequest implements IClone {
pub:
	number u64
	url string
}
pub struct HostingProvider {
pub:
	extract_pull_request fn (owner &string, repo &string, message &string) ?PullRequest = missing_pull_request
	build_commit_permalink fn (owner &string, repo &string, sha &string) string = missing_permalink
}
fn missing_pull_request(owner &string, repo &string, message &string) ?PullRequest { panic('hosting-provider pull-request adapter is not installed') }
fn missing_permalink(owner &string, repo &string, sha &string) string { panic('hosting-provider permalink adapter is not installed') }
pub struct GitRemote implements IClone {
pub:
	host arc.Arc[HostingProvider]
	owner string
	repo string
}
pub struct GitHostingProviderRegistry {
pub:
	parse_remote fn (url &string) ?GitRemote = missing_parse_remote
}
fn missing_parse_remote(url &string) ?GitRemote { panic('parse_git_remote_url adapter is not installed') }
pub struct ParsedCommitMessage implements IClone {
	permalink_value ?string
	pull_request_value ?PullRequest
	remote_value ?GitRemote
pub:
	message arc.Arc[string] = arc.new(''.to_owned())
}
// Return independent owners when exposing optional payloads. Keeping the
// storage private prevents shallow projection of an owning optional field.
pub fn (parsed &ParsedCommitMessage) permalink() ?string { return parsed.permalink_value?.clone() }
pub fn (parsed &ParsedCommitMessage) pull_request() ?PullRequest { return parsed.pull_request_value?.clone() }
pub fn (parsed &ParsedCommitMessage) remote() ?GitRemote { return parsed.remote_value?.clone() }

pub fn parse_message(sha string, message string, remote_url ?&string, registry ?arc.Arc[GitHostingProviderRegistry]) ParsedCommitMessage {
	shared_message := arc.new(message)
	providers := registry or { return ParsedCommitMessage{message:shared_message} }
	url := remote_url or { return ParsedCommitMessage{message:shared_message} }
	remote := providers.get().parse_remote(url) or { return ParsedCommitMessage{message:shared_message} }
	provider := remote.host.get()
	pull_request := provider.extract_pull_request(&remote.owner,&remote.repo,shared_message.get())
	permalink := provider.build_commit_permalink(&remote.owner,&remote.repo,&sha)
	return ParsedCommitMessage{
		message:shared_message,permalink_value:permalink,pull_request_value:pull_request,remote_value:remote.clone()
	}
}

pub struct CommandOutput {
pub:
	stdout []u8
	stderr []u8
	success bool
}
pub struct GitBinary {
pub:
	windows bool = host_windows()
	run fn (arguments &[]string) !CommandOutput = missing_git_command
}
fn host_windows() bool {
	$if windows { return true }
	return false
}
fn missing_git_command(arguments &[]string) !CommandOutput { return error('GitBinary process adapter is not installed') }

pub fn parse_oid(text &string) !Oid {
	if !(text.len >= 1 && text.len <= 40) && text.len != 64 {
		return error('invalid git oid hex length: expected 1..=40 for SHA-1 or 64 for SHA-256, got ${text.len}')
	}
	for index,byte in text.bytes() {
		if !(byte >= `0` && byte <= `9`) && !(byte >= `a` && byte <= `f`) && !(byte >= `A` && byte <= `F`) {
			return error('invalid hex digit at byte ${index} for git oid')
		}
	}
	if text.len < 40 { return Oid(text.to_lower() + '0'.repeat(40-text.len)) }
	return Oid(text.to_lower())
}

pub fn get_messages(git &GitBinary, shas &[]Oid) !map[string]string {
	if shas.len == 0 { return map[string]string{} }
	mut output := []string{}
	if git.windows {
		// Windows has a maximum invocable command length, so we chunk the input.
		// Actual max is 32767, but we leave some room for the rest of the command as we aren't in precise control of what std might do here
		max_cmd_length := 30000
		// 40 bytes of hash, 2 quotes and a separating space
		sha_length := 40 + 2 + 1
		max_entries_per_invocation := max_cmd_length / sha_length
		for start := 0; start < shas.len; start += max_entries_per_invocation {
			end := if start + max_entries_per_invocation < shas.len { start + max_entries_per_invocation } else { shas.len }
			chunk := shas[start..end]
			partial := get_messages_impl(git,&chunk)!
			for message in partial { output << message.clone() }
		}
	} else { output = get_messages_impl(git,shas)! }
	mut result := map[string]string{}
	for index,sha in shas {
		if index >= output.len { break }
		result[string(*sha).clone()] = output[index].clone()
	}
	return result
}

pub fn get_tag_names(git &GitBinary, shas &[]Oid) !map[string][]string {
	if shas.len == 0 { return map[string][]string{} }
	arguments := ['for-each-ref','refs/tags','--sort=-creatordate','--format=%(objectname)%00%(*objectname)%00%(refname:short)']
	output := git.run(&arguments) or { return error('starting git for-each-ref process: ${err.msg()}') }
	if !output.success {
		stderr := lossy_utf8(&output.stderr)
		return error("'git for-each-ref' failed with error ${rust_debug_string(&stderr)}")
	}
	text := lossy_utf8(&output.stdout)
	return parse_tag_names(&text,shas)
}

pub fn parse_tag_names(output &string, shas &[]Oid) map[string][]string {
	mut requested := map[string]bool{}
	for sha in shas { requested[string(*sha).clone()] = true }
	mut result := map[string][]string{}
	for line in output.split_into_lines() {
		fields := line.split('\x00')
		if fields.len < 3 { continue }
		candidate := if fields[1].len > 0 { &fields[1] } else { &fields[0] }
		sha := parse_oid(candidate) or { continue }
		if fields[2].len == 0 || !requested[string(sha)] { continue }
		result[string(sha).clone()] << fields[2].clone()
	}
	return result
}

pub fn get_messages_impl(git &GitBinary, shas &[]Oid) ![]string {
	mut arguments := ['show','-s','--format=%B<MARKER>']
	for sha in shas { arguments << string(*sha).clone() }
	output := git.run(&arguments) or { return error('starting git show process: ${err.msg()}') }
	if !output.success {
		stderr := lossy_utf8(&output.stderr)
		return error("'git show' failed with error ${rust_debug_string(&stderr)}")
	}
	decoded := lossy_utf8(&output.stdout)
	text := utilpaths.trim_unicode(&decoded)
	if text.len == 0 { return []string{} }
	parts := text.split('<MARKER>')
	mut messages := []string{}
	for index,part in parts {
		if index == parts.len - 1 && part.len == 0 { break }
		messages << utilpaths.trim_unicode(&part).replace('<','&lt;').replace('>','&gt;')
	}
	return messages
}

pub const gitlink_mode = '160000'
pub enum CommitDiffObjectKind { blob gitlink }
pub enum StatusCode { modified type_changed added deleted }
// Entries retain one shared immutable input snapshot. Public string accessors
// borrow stable owned fields so repeated reads allocate no temporary headers.
struct DiffInput { text string }
struct Span { start int end int }
struct ObjectMetadata { span Span kind CommitDiffObjectKind }
pub struct CommitDiffObject implements Drop {
	oid_text string
mut:
	backing arc.Arc[DiffInput]
	dropped bool
pub:
	kind CommitDiffObjectKind
	span Span
}
fn (mut object CommitDiffObject) drop() {
	if object.dropped { return }
	object.dropped = true
	object.backing.drop()
	unsafe { object.oid_text.free() }
}
pub fn (object &CommitDiffObject) clone() CommitDiffObject { return CommitDiffObject{backing:object.backing.clone(),kind:object.kind,span:object.span,oid_text:object.oid_text.clone()} }
pub fn (object &'a CommitDiffObject) oid['a]() &'a string { return &object.oid_text }
pub struct CommitDiffEntry implements Drop {
	path_span Span
	path_text string
	old_metadata ?ObjectMetadata
	new_metadata ?ObjectMetadata
mut:
	backing arc.Arc[DiffInput]
	dropped bool
pub:
	status StatusCode
}
fn (mut entry CommitDiffEntry) drop() {
	if entry.dropped { return }
	entry.dropped = true
	entry.backing.drop()
	unsafe { entry.path_text.free() }
}
pub fn (entry &'a CommitDiffEntry) path['a]() &'a string { return &entry.path_text }
pub fn (entry &CommitDiffEntry) old_object() ?CommitDiffObject {
	if metadata := entry.old_metadata { return CommitDiffObject{backing:entry.backing.clone(),span:metadata.span,kind:metadata.kind,oid_text:entry.backing.get().text[metadata.span.start..metadata.span.end]} }
	return none
}
pub fn (entry &CommitDiffEntry) new_object() ?CommitDiffObject {
	if metadata := entry.new_metadata { return CommitDiffObject{backing:entry.backing.clone(),span:metadata.span,kind:metadata.kind,oid_text:entry.backing.get().text[metadata.span.start..metadata.span.end]} }
	return none
}
pub struct RawDiffItem {
mut:
	entries []CommitDiffEntry
pub:
	error_message ?string
}
pub fn (mut item RawDiffItem) take_entry() !CommitDiffEntry {
	if item.entries.len == 0 { return error(item.error_message or { 'raw diff item has already been consumed' }) }
	return item.entries.pop()
}
pub struct RawDiffIterator {
	content arc.Arc[DiffInput]
mut:
	position int
	finished bool
}

/// Parses the output of `git diff --raw --no-abbrev -z`.
pub fn parse_git_diff_raw(content &string) RawDiffIterator {
	return RawDiffIterator{content:arc.new(DiffInput{text:content.clone()})}
}

fn (mut iter RawDiffIterator) take_span() ?Span {
	if iter.finished { return none }
	text := &iter.content.get().text
	start := iter.position
	mut end := start
	for end < text.len && (*text)[end] != 0 { end++ }
	iter.position = end+1
	if end == text.len { iter.finished = true }
	return Span{start,end}
}

pub fn (mut iter RawDiffIterator) next() ?RawDiffItem {
	metadata_span := iter.take_span() or { return none }
	if metadata_span.start == metadata_span.end { return none }
	path_span := iter.take_span() or { return RawDiffItem{error_message:'raw diff is missing the path'.to_owned()} }
	entry := parse_git_diff_raw_entry(&iter.content,metadata_span,path_span) or { return RawDiffItem{error_message:err.msg()} }
	return RawDiffItem{entries:[entry]}
}

fn parse_git_diff_raw_entry(backing &arc.Arc[DiffInput], metadata_span Span, path_span Span) !CommitDiffEntry {
	metadata := backing.get().text[metadata_span.start..metadata_span.end]
	if metadata.len == 0 || metadata[0] != `:` { return error("raw diff metadata is missing its ':' prefix") }
	mut fields := []Span{}
	mut index := 1
	for index < metadata.len {
		for index < metadata.len && ascii_whitespace(metadata[index]) { index++ }
		if index == metadata.len { break }
		start := index
		for index < metadata.len && !ascii_whitespace(metadata[index]) { index++ }
		fields << Span{start,index}
	}
	if fields.len < 1 { return error('raw diff is missing the old mode') }
	if fields.len < 2 { return error('raw diff is missing the new mode') }
	if fields.len < 3 { return error('raw diff is missing the old object ID') }
	if fields.len < 4 { return error('raw diff is missing the new object ID') }
	if fields.len < 5 { return error('raw diff is missing the status') }
	old_mode := metadata[fields[0].start..fields[0].end]
	new_mode := metadata[fields[1].start..fields[1].end]
	old_oid := metadata[fields[2].start..fields[2].end]
	new_oid := metadata[fields[3].start..fields[3].end]
	status_text := metadata[fields[4].start..fields[4].end]
	status := match status_text {
		'M' { StatusCode.modified }
		'T' { StatusCode.type_changed }
		'A' { StatusCode.added }
		'D' { StatusCode.deleted }
		else { return error('unsupported raw diff status ${status_text}') }
	}
	old_object := if all_zero(&old_oid) { ?ObjectMetadata(none) } else { ?ObjectMetadata(ObjectMetadata{span:Span{metadata_span.start+fields[2].start,metadata_span.start+fields[2].end},kind:if old_mode == gitlink_mode { .gitlink } else { .blob }}) }
	new_object := if all_zero(&new_oid) { ?ObjectMetadata(none) } else { ?ObjectMetadata(ObjectMetadata{span:Span{metadata_span.start+fields[3].start,metadata_span.start+fields[3].end},kind:if new_mode == gitlink_mode { .gitlink } else { .blob }}) }
	return CommitDiffEntry{backing:backing.clone(),path_span:path_span,path_text:backing.get().text[path_span.start..path_span.end],status:status,old_metadata:old_object,new_metadata:new_object}
}
fn ascii_whitespace(byte u8) bool { return byte in [u8(9),10,12,13,32] }
fn all_zero(text &string) bool {
	for byte in text.bytes() { if byte != `0` { return false } }
	return true
}

// Rust String::from_utf8_lossy replacement boundaries, including truncated
// multibyte prefixes and invalid continuation bytes.
fn lossy_utf8(bytes &[]u8) string {
	mut out := []u8{cap:bytes.len}
	mut index := 0
	for index < bytes.len {
		first := (*bytes)[index]
		if first < 0x80 { out << first; index++; continue }
		length := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		if length == 0 { out << [u8(0xef),0xbf,0xbd]; index++; continue }
		mut consumed := 1
		for consumed < length && index+consumed < bytes.len {
			byte := (*bytes)[index+consumed]
			if byte < 0x80 || byte > 0xbf || (consumed == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte > 0x9f) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f))) { break }
			consumed++
		}
		if consumed == length { out << bytes[index..index+length]; index += length } else { out << [u8(0xef),0xbf,0xbd]; index += consumed }
	}
	return out.bytestr()
}
