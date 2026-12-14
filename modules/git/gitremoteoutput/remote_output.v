// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/git_ui/src/remote_output.rs.
module gitremoteoutput

pub struct Remote implements IClone {
pub:
	name string
}

pub struct RemoteCommandOutput implements IClone {
pub:
	stdout string
	stderr string
}

pub struct Fetch implements IClone {
pub:
	remote ?Remote
}

pub struct Pull implements IClone {
pub:
	remote Remote
}

pub struct Push implements IClone {
pub:
	branch_name string
	remote      Remote
}

pub type RemoteAction = Fetch | Pull | Push

pub fn (action &RemoteAction) name() string {
	return match action {
		Fetch { 'fetch' }
		Pull { 'pull' }
		Push { 'push' }
	}
}

pub struct Toast {}

pub struct ToastWithLog {
pub:
	output RemoteCommandOutput
}

/// The push created a branch for which a new pull request can be opened.
/// The URL is built from the git hosting provider, the same way the
/// `git: create pull request` command does, and `fallback_url` (the link
/// printed by the remote) is only used if that fails.
pub struct CreatePullRequest {
pub:
	label        string
	fallback_url string
}

/// The push references an existing pull request, which can only be reached
/// via the link printed by the remote.
pub struct OpenPullRequest {
pub:
	label string
	url   string
}

pub type SuccessStyle = CreatePullRequest | OpenPullRequest | Toast | ToastWithLog

pub struct SuccessMessage {
pub:
	message string
	style   SuccessStyle
}

pub struct MessageLog {
pub mut:
	errors []string
}

/// Whether a pull request link printed by the remote points at a page for
/// creating a new pull request or at an already existing one.
pub enum PullRequestLinkKind {
	create
	view
}

struct PullRequestHint {
	needle string
	label  string
	kind   PullRequestLinkKind
}

pub struct PullRequestLink {
pub:
	label string
	url   string
	kind  PullRequestLinkKind
}

fn pull_request_hints() []PullRequestHint {
	return [
		// GitHub: "Create a pull request for 'branch' on GitHub by visiting:"
		PullRequestHint{'Create a pull request', 'Create Pull Request', .create},
		// Bitbucket: "Create pull request for branch:"
		PullRequestHint{'Create pull request', 'Create Pull Request', .create},
		// GitLab: "To create a merge request for branch, visit:"
		PullRequestHint{'create a merge request', 'Create Merge Request', .create},
		// GitLab: "View merge request for branch:"
		PullRequestHint{'View merge request', 'View Merge Request', .view},
	]
}

pub fn extract_pull_request_link(output &RemoteCommandOutput) ?PullRequestLink {
	mut pending := -1
	hints := pull_request_hints()
	for line in rust_lines(&output.stderr) {
		trimmed := trim_start(&line)
		if !trimmed.starts_with('remote:') {
			pending = -1
			continue
		}
		remote_line := trimmed['remote:'.len..]
		for index, hint in hints {
			if remote_line.contains(hint.needle) {
				pending = index
				break
			}
		}
		if url := extract_url(&remote_line) {
			if pending >= 0 {
				return PullRequestLink{ label: hints[pending].label.clone(), url: url, kind: hints[pending].kind }
			}
		}
	}
	return none
}

pub fn extract_url(line &string) ?string {
	http_index := line.index('https://') or { line.index('http://') or { return none } }
	rest := (*line)[http_index..]
	word := first_word(&rest) or { return none }
	return word.trim_right(',.)]>')
}

pub fn format_output(action &RemoteAction, output RemoteCommandOutput, mut log MessageLog) SuccessMessage {
	match action {
		Fetch {
			if output.stderr.len == 0 {
				return SuccessMessage{ message: 'Fetch: Already up to date', style: Toast{} }
			}
			message := if remote := action.remote {
				'Synchronized with ${remote.name}'
			} else {
				'Synchronized with remotes'
			}
			return SuccessMessage{ message: message, style: ToastWithLog{ output: output } }
		}
		Pull {
			if output.stdout.ends_with('Already up to date.\n') {
				return SuccessMessage{ message: 'Pull: Already up to date', style: Toast{} }
			}
			if output.stdout.starts_with('Updating') || output.stdout.starts_with('Merge') {
				updating := output.stdout.starts_with('Updating')
				message := if count := get_changes(&output) {
					verb := if updating { 'Received' } else { 'Merged' }
					plural := if count == 1 { '' } else { 's' }
					'${verb} ${count} file change${plural} from ${action.remote.name}'
				} else {
					log.errors << err.msg()
					verb := if updating { 'Fast forwarded' } else { 'Merged' }
					'${verb} from ${action.remote.name}'
				}
				return SuccessMessage{ message: message, style: ToastWithLog{ output: output } }
			}
			message := if output.stdout.contains('Successfully rebased') {
				'Successfully rebased from ${action.remote.name}'
			} else {
				'Successfully pulled from ${action.remote.name}'
			}
			return SuccessMessage{ message: message, style: ToastWithLog{ output: output } }
		}
		Push {
			if output.stderr.ends_with('Everything up-to-date\n') {
				return SuccessMessage{ message: 'Push: Everything is up-to-date', style: Toast{} }
			}
			message := 'Pushed ${action.branch_name} to ${action.remote.name}'
			if link := extract_pull_request_link(&output) {
				if link.kind == .create {
					return SuccessMessage{ message: message, style: CreatePullRequest{ label: link.label.clone(), fallback_url: link.url.clone() } }
				}
				return SuccessMessage{ message: message, style: OpenPullRequest{ label: link.label.clone(), url: link.url.clone() } }
			}
			return SuccessMessage{ message: message, style: ToastWithLog{ output: output } }
		}
	}
}

fn get_changes(output &RemoteCommandOutput) !u32 {
	lines := rust_lines(&output.stdout)
	if lines.len == 0 { return error('Failed to get last line of output') }
	last := trim_start(&lines[lines.len - 1])
	word := first_word(&last) or { return error('Failed to get first word of last line') }
	mut first := 0
	if word.starts_with('+') { first = 1 }
	if first == word.len { return error('invalid digit found in string') }
	mut count := u64(0)
	for digit in word[first..] {
		if digit < `0` || digit > `9` { return error('invalid digit found in string') }
		count = count * 10 + u64(digit - `0`)
		if count > 0xffffffff { return error('number too large to fit in target type') }
	}
	return u32(count)
}

// Match Rust str::lines and Unicode whitespace, including CRLF but not a lone CR.
fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	parts := text.split('\n')
	mut lines := []string{}
	for index, part in parts {
		if index + 1 == parts.len && part.len == 0 { break }
		if index + 1 < parts.len && part.ends_with('\r') {
			lines << part[..part.len - 1]
		} else {
			lines << part.clone()
		}
	}
	return lines
}

fn whitespace(c rune) bool {
	return c == 0x20 || (c >= 0x09 && c <= 0x0d) || c == 0x85 || c == 0xa0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c in [
		rune(0x2028),
		0x2029,
		0x202f,
		0x205f,
		0x3000,
	]
}

fn trim_start(text &string) string {
	mut start := 0
	for c in text.runes() {
		if !whitespace(c) { break }
		start += c.str().len
	}
	return (*text)[start..]
}

fn first_word(text &string) ?string {
	trimmed := trim_start(text)
	if trimmed.len == 0 { return none }
	mut end := 0
	for c in trimmed.runes() {
		if whitespace(c) { break }
		end += c.str().len
	}
	return trimmed[..end]
}
