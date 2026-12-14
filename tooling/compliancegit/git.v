// SPDX-License-Identifier: GPL-3.0-or-later
// Port of tooling/compliance/src/git.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module compliancegit

import encoding.utf8
import strconv

pub const zed_zippy_login = 'zed-zippy[bot]'
pub const zed_zippy_email = '234243425+zed-zippy[bot]@users.noreply.github.com'
pub const body_delimiter = '|body-delimiter|'
pub const commit_delimiter = '|commit-delimiter|'
pub const field_delimiter = '|field-delimiter|'
pub const format_string = '%H|field-delimiter|%an|field-delimiter|%ae|field-delimiter|%s|body-delimiter|%b|commit-delimiter|'

pub enum AutomatedChangeKind { version_bump release_channel_update }

pub fn (kind AutomatedChangeKind) expected_files() []string {
	return match kind {
		.version_bump { ['Cargo.lock', 'crates/zed/Cargo.toml'] }
		.release_channel_update { ['crates/zed/RELEASE_CHANNEL'] }
	}
}

pub fn (kind AutomatedChangeKind) expected_loc() u64 {
	return if kind == .version_bump { u64(2) } else { u64(1) }
}

pub fn (kind AutomatedChangeKind) str() string {
	return if kind == .version_bump { 'version bump' } else { 'release channel update' }
}

pub enum ResultKind { versions commit commits no_output }

// Associated Rust output types are represented by an exhaustive sum. External
// process creation remains injected; the command, decoding and parsing run here.
pub interface Subcommand {
	args() []string
	result_kind() ResultKind
}
pub fn subcommand_args(command &Subcommand) []string { return command.args() }

pub struct CommandOutput {
pub:
	exit_code ?int
	success bool
	stdout string
	stderr string
}

pub interface CommandHost {
	output(program &string, arguments &[]string) !CommandOutput
}

pub struct UnavailableCommandHost {}
pub fn (host &UnavailableCommandHost) output(program &string, arguments &[]string) !CommandOutput {
	return error('process adapter unavailable')
}

pub type ParsedOutput = CommitDetails | CommitList | NoOutput | VersionTagList

pub struct GitCommand {
	subcommand Subcommand
}

pub fn run(subcommand Subcommand, host &CommandHost) !ParsedOutput {
	command := GitCommand{subcommand: subcommand}
	return command.run_impl(host)
}

pub fn (command GitCommand) run_impl(host &CommandHost) !ParsedOutput {
	argv := subcommand_args(&command.subcommand)
	program := 'git'
	output := host.output(&program, &argv) or {
		return error('Failed to spawn command: ${err.msg()}')
	}
	if !output.success {
		code := output.exit_code or { 0 }
		stderr := if utf8.validate_str(output.stderr) { output.stderr.clone() } else { '' }
		return error('Command failed with exit code ${code}, stderr: ${stderr}')
	}
	if !utf8.validate_str(output.stdout) { return error('Invalid UTF8') }
	input := rust_trim(&output.stdout)
	match command.subcommand.result_kind() {
		.versions {
			value := parse_version_tags(&input) or { return error('Failed to parse from string: ${err.msg()}') }
			return ParsedOutput(value)
		}
		.commit {
			value := parse_commit_details(&input) or { return error('Failed to parse from string: ${err.msg()}') }
			return ParsedOutput(value)
		}
		.commits {
			value := parse_commit_list(&input)!
			return ParsedOutput(value)
		}
		.no_output { return ParsedOutput(parse_no_output(&input)) }
	}
}

pub enum ReleaseChannel { stable preview }
pub fn (channel ReleaseChannel) tag_suffix() string {
	return if channel == .preview { '-pre' } else { '' }
}

// Rust semver::Version uses u64 components, including values larger than V's int.
pub struct SemanticVersion implements IClone {
pub:
	major u64
	minor u64
	patch u64
	prerelease string
	build string
}

fn digits(text &string) bool {
	if text.len == 0 { return false }
	for ch in text { if ch < `0` || ch > `9` { return false } }
	return true
}

fn valid_identifiers(text &string, prerelease bool) bool {
	if text.len == 0 { return false }
	for item in text.split('.') {
		if item.len == 0 { return false }
		for ch in item { if !((ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) || ch == `-`) { return false } }
		if prerelease && item.len > 1 && item[0] == `0` && digits(&item) { return false }
	}
	return true
}

fn parse_semver(input &string) !SemanticVersion {
	mut core := input.clone()
	mut build := ''
	mut pre := ''
	if index := core.index('+') {
		build = core[index + 1..]
		core = core[..index]
		if !valid_identifiers(&build, false) { return error('invalid build metadata') }
	}
	if index := core.index('-') {
		pre = core[index + 1..]
		core = core[..index]
		if !valid_identifiers(&pre, true) { return error('invalid prerelease') }
	}
	parts := core.split('.')
	if parts.len != 3 { return error('invalid version components') }
	mut numbers := []u64{cap: 3}
	for part in parts {
		if !digits(&part) || (part.len > 1 && part[0] == `0`) { return error('invalid numeric component') }
		numbers << strconv.parse_uint(part, 10, 64)!
	}
	return SemanticVersion{major: numbers[0], minor: numbers[1], patch: numbers[2], prerelease: pre, build: build}
}

pub fn (version &SemanticVersion) str() string {
	mut result := '${version.major}.${version.minor}.${version.patch}'
	if version.prerelease.len > 0 { result += '-${version.prerelease}' }
	if version.build.len > 0 { result += '+${version.build}' }
	return result
}

fn version_cmp(left &SemanticVersion, right &SemanticVersion) int {
	if left.major != right.major { return if left.major < right.major { -1 } else { 1 } }
	if left.minor != right.minor { return if left.minor < right.minor { -1 } else { 1 } }
	if left.patch != right.patch { return if left.patch < right.patch { -1 } else { 1 } }
	if left.prerelease != right.prerelease {
		if left.prerelease.len == 0 { return 1 }
		if right.prerelease.len == 0 { return -1 }
		a := left.prerelease.split('.')
		b := right.prerelease.split('.')
		for i in 0 .. if a.len < b.len { a.len } else { b.len } {
			if a[i] == b[i] { continue }
			x := &a[i]
			y := &b[i]
			if digits(x) && digits(y) {
				if x.len != y.len { return if x.len < y.len { -1 } else { 1 } }
			} else if digits(x) != digits(y) { return if digits(x) { -1 } else { 1 } }
			return if *x < *y { -1 } else { 1 }
		}
		if a.len != b.len { return if a.len < b.len { -1 } else { 1 } }
	}
	// semver::Version's Ord includes build metadata after precedence fields.
	return build_cmp(&left.build, &right.build)
}

fn build_cmp(left &string, right &string) int {
	if left.len == 0 { return if right.len == 0 { 0 } else { -1 } }
	if right.len == 0 { return 1 }
	a := left.split('.')
	b := right.split('.')
	for i in 0 .. if a.len < b.len { a.len } else { b.len } {
		if a[i] == b[i] { continue }
		x := &a[i]
		y := &b[i]
		if digits(x) && digits(y) {
			x_trim := x.trim_left('0')
			y_trim := y.trim_left('0')
			if x_trim.len != y_trim.len { return if x_trim.len < y_trim.len { -1 } else { 1 } }
			if x_trim != y_trim { return if x_trim < y_trim { -1 } else { 1 } }
			return if x.len < y.len { -1 } else { 1 }
		}
		if digits(x) != digits(y) { return if digits(x) { -1 } else { 1 } }
		return if *x < *y { -1 } else { 1 }
	}
	if a.len == b.len { return 0 }
	return if a.len < b.len { -1 } else { 1 }
}

pub struct VersionTag implements IClone {
pub:
	value SemanticVersion
	channel ReleaseChannel
}

pub fn parse_version_tag(input &string) !VersionTag {
	// Being a bit more lenient for human inputs
	mut version := if input.starts_with('v') { input[1..] } else { input.clone() }
	mut channel := ReleaseChannel.stable
	if version.ends_with('-pre') { version = version[..version.len - 4]; channel = .preview }
	parsed := parse_semver(&version) or { return error('Failed to parse version from tag!') }
	return VersionTag{value: parsed, channel: channel}
}

pub fn (tag &'a VersionTag) version['a]() &'a SemanticVersion { return &tag.value }
pub fn (tag &VersionTag) to_string() string { return 'v${tag.value.str()}${tag.channel.tag_suffix()}' }

pub struct CommitSha {
pub:
	value string
}

pub fn new_commit_sha(sha string) CommitSha { return CommitSha{value: sha} }
pub fn (sha &'a CommitSha) short['a]() &'a string {
	assert sha.value.len >= 8
	assert sha.value.len == 8 || sha.value[8] & 0xc0 != 0x80
	return &sha.value[..8]
}

pub struct Committer implements IClone {
pub:
	name string
	email string
}

pub fn new_committer(name &string, email &string) Committer {
	return Committer{name: name.clone(), email: email.clone()}
}
pub fn (person &Committer) is_zed_zippy() bool { return person.email == zed_zippy_email }
pub fn (person &Committer) str() string { return '${person.name} (${person.email})' }

pub struct CommitDetails {
pub:
	commit_sha CommitSha
	committer Committer
	commit_title string
	body string
}

pub fn new_commit_details(sha CommitSha, author Committer, title string, body string) CommitDetails {
	return CommitDetails{commit_sha: sha, committer: author, commit_title: title, body: body}
}

pub fn parse_commit(line &string, body &string) !CommitDetails {
	fields := line.split_nth(field_delimiter, 4)
	if fields.len != 4 { return error('Failed to parse commit fields from input ${line}') }
	return new_commit_details(new_commit_sha(fields[0].clone()), new_committer(&fields[1], &fields[2]), fields[3].clone(), body.clone())
}

pub fn parse_commit_details(input &string) !CommitDetails {
	mut list := parse_commit_list(input)!
	if list.commits.len == 0 { return error('No commit found') }
	return list.commits.pop_left()
}

pub fn (commit &CommitDetails) pr_number() ?u64 {
	// Since we use squash merge, all commit titles end with the '(#12345)' pattern.
	// While we could strictly speaking index into this directly, go for a slightly
	// less prone approach to errors
	pattern := ' (#'
	start := commit.commit_title.last_index(pattern) or { return none }
	remainder := commit.commit_title[start..]
	end := remainder.index(')') or { return none }
	value := remainder[pattern.len..end]
	if value.len == 0 { return none }
	number := if value.starts_with('+') { value[1..] } else { value.clone() }
	if !digits(&number) { return none }
	return strconv.parse_uint(value, 10, 64) or { return none }
}

pub fn (commit &CommitDetails) co_authors() ?[]Committer {
	mut authors := []Committer{}
	for line in commit.body.split('\n') {
		start := line.index('Co-authored-by: ') or { continue }
		value := line[start + 16..]
		end := value.last_index('>') or { continue }
		prefix := value[..end]
		separator := prefix.last_index(' <') or { continue }
		if separator == 0 || separator + 2 == end { continue }
		name := value[..separator]
		email := value[separator + 2..end]
		authors << new_committer(&name, &email)
	}
	if authors.len == 0 { return none }
	return authors
}

pub fn (commit &'a CommitDetails) author['a]() &'a Committer { return &commit.committer }
pub fn (commit &'a CommitDetails) title['a]() &'a string { return &commit.commit_title }
pub fn (commit &'a CommitDetails) sha['a]() &'a CommitSha { return &commit.commit_sha }

pub struct AutomatedChange['a] {
pub:
	kind AutomatedChangeKind
	actor &'a string
}

fn ascii_alnum(ch u8) bool { return (ch >= `0` && ch <= `9`) || (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) }
fn valid_actor(value &string) bool {
	if value.len == 0 || !ascii_alnum((*value)[0]) { return false }
	for ch in value { if !ascii_alnum(ch) && ch != `-` { return false } }
	return true
}

pub fn (commit &'a CommitDetails) detect_automated_change['a]() ?AutomatedChange['a] {
	separator := commit.commit_title.index(' for @') or { return none }
	prefix := commit.commit_title[..separator]
	actor := &commit.commit_title[separator + 6..]
	if !valid_actor(actor) { return none }
	mut kind := AutomatedChangeKind.version_bump
	if prefix.starts_with('Bump to ') {
		parts := prefix[8..].split('.')
		if parts.len != 3 { return none }
		for part in parts { if !digits(&part) { return none } }
	} else if prefix.starts_with('v') && (prefix.ends_with('.x stable') || prefix.ends_with('.x preview')) {
		end := prefix.index('.x ') or { return none }
		parts := prefix[1..end].split('.')
		if parts.len != 2 { return none }
		for part in parts { if !digits(&part) { return none } }
		kind = .release_channel_update
	} else { return none }
	return AutomatedChange['a]{kind: kind, actor: actor}
}

pub struct CommitList {
pub mut:
	commits []CommitDetails
}

pub fn (list &CommitList) range() ?string {
	if list.commits.len == 0 { return none }
	return '${list.commits.last().commit_sha.value}..${list.commits[0].commit_sha.value}'
}
pub fn (list CommitList) into_iter() []CommitDetails { return list.commits }

pub fn parse_commit_list(input &string) !CommitList {
	mut commits := []CommitDetails{}
	for item in input.split(commit_delimiter) {
		if item.len == 0 { continue }
		value := rust_trim(&item)
		index := value.index(body_delimiter) or { panic('Missing body delimiter') }
		line := value[..index]
		body := value[index + body_delimiter.len..]
		commits << parse_commit(&line, &body) or { panic('Parsing from the output should succeed') }
	}
	return CommitList{commits: commits}
}

pub struct GetVersionTags {}
pub fn (command &GetVersionTags) args() []string { return ['tag', '-l', 'v*'] }
pub fn (command &GetVersionTags) result_kind() ResultKind { return .versions }

pub struct VersionTagList {
pub mut:
	tags []VersionTag
}

pub fn (mut list VersionTagList) sort() { list.tags.sort_with_compare(fn (a &VersionTag, b &VersionTag) int { return version_cmp(&a.value, &b.value) }) }
pub fn (list VersionTagList) sorted() VersionTagList {
	mut owned := list
	owned.sort()
	return owned
}

pub fn (list &'a VersionTagList) find_previous_minor_version['a](target &VersionTag) ?&'a VersionTag {
	mut end := 0
	for tag in list.tags { if version_cmp(&tag.value, &target.value) >= 0 { break }; end++ }
	for index := end - 1; index >= 0; index-- {
		tag := &list.tags[index]
		if (tag.value.major < target.value.major || (tag.value.major == target.value.major && tag.value.minor < target.value.minor)) && tag.value.patch == 0 { return &list.tags[index] }
	}
	return none
}

pub fn parse_version_tags(input &string) !VersionTagList {
	mut tags := []VersionTag{}
	for line in rust_lines(input) { if tag := parse_version_tag(&line) { tags << tag } }
	if tags.len == 0 { return error('No version tags found') }
	return VersionTagList{tags: tags}
}

pub struct InfoForCommit { pub: sha string }
pub fn new_info_for_commit(sha string) InfoForCommit { return InfoForCommit{sha: sha} }
pub fn (command &InfoForCommit) args() []string { return ['log', '--pretty=format:${format_string}', '${command.sha}~1..${command.sha}'] }
pub fn (command &InfoForCommit) result_kind() ResultKind { return .commit }

pub struct CommitsFromVersionToVersion {
pub:
	version_tag VersionTag
	branch string
}
pub fn new_commits_from_version(version_tag VersionTag, branch string) CommitsFromVersionToVersion { return CommitsFromVersionToVersion{version_tag: version_tag, branch: branch} }
pub fn (command &CommitsFromVersionToVersion) args() []string { return ['log', '--pretty=format:${format_string}', '${command.version_tag.to_string()}..${command.branch}'] }
pub fn (command &CommitsFromVersionToVersion) result_kind() ResultKind { return .commits }

pub struct NoOutput {}
pub fn parse_no_output(input &string) NoOutput { return NoOutput{} }

fn rust_whitespace(ch rune) bool {
	return ch in [rune(9), 10, 11, 12, 13, 32, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (ch >= 0x2000 && ch <= 0x200a)
}
fn rust_trim(input &string) string {
	characters := input.runes()
	mut start := 0
	mut end := characters.len
	for start < end && rust_whitespace(characters[start]) { start++ }
	for end > start && rust_whitespace(characters[end - 1]) { end-- }
	return characters[start..end].string()
}
fn rust_lines(input &string) []string {
	mut lines := []string{}
	parts := input.split('\n')
	for index, part in parts {
		if index == parts.len - 1 && part.len == 0 { break }
		if index < parts.len - 1 && part.ends_with('\r') { lines << part[..part.len - 1] }
		else { lines << part.clone() }
	}
	return lines
}
