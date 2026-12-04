// SPDX-License-Identifier: GPL-3.0-or-later
// Typed sibling contracts used by the checks.rs translation.
module compliancechecks

import sync.arc

pub enum AutomatedChangeKind { version_bump release_channel_update }
pub fn (kind AutomatedChangeKind) expected_loc() u64 { return if kind == .version_bump { 2 } else { 1 } }
pub fn (kind AutomatedChangeKind) expected_files() []string { return if kind == .version_bump { ['Cargo.lock', 'crates/zed/Cargo.toml'] } else { ['crates/zed/RELEASE_CHANNEL'] } }
pub fn (kind AutomatedChangeKind) description() string { return if kind == .version_bump { 'version bump' } else { 'release channel update' } }

pub struct CommitAuthor implements IClone {
pub:
	login ?string
	display string
}
pub struct DetectedAutomatedChange implements IClone {
pub:
	kind AutomatedChangeKind
	actor string
}
// Snapshots from git.rs. Automated detection and author parsing are the
// responsibility of that missing module, rather than guesses in the checker.
pub struct CommitDetails implements IClone {
pub:
	sha string
	pr_number ?u64
	author_is_zed_zippy bool
	has_co_authors bool
	automated_change ?DetectedAutomatedChange
}
pub struct User implements IClone {
pub:
	login string
}
pub enum ReviewState { approved changes_requested commented pending dismissed }
pub enum AuthorAssociation { owner member collaborator contributor first_time_contributor first_timer mannequin none }
pub fn (association AuthorAssociation) has_write_access() bool { return association in [.owner, .member, .collaborator] }
pub struct PullRequestData implements IClone {
pub:
	number u64
	user ?User
}
pub struct PullRequestReview implements IClone {
pub:
	user ?User
	state ?ReviewState
	body ?string
	author_association ?AuthorAssociation
}
pub struct PullRequestComment implements IClone {
pub:
	user User
	body ?string
	author_association ?AuthorAssociation
}
pub struct Signature implements Copy {
pub:
	valid bool
}
pub struct CommitMetadata implements IClone {
pub:
	primary_author CommitAuthor
	co_authors ?[]CommitAuthor
	signature ?Signature
	additions u64
	deletions u64
}
pub struct CommitFileChange implements IClone {
pub:
	filename string
}

// Implementations must be safe to share while multiple owned commit tasks run.
// The interface preserves the imported API's fallible boundary; it has no
// successful placeholders for absent GitHub access.
pub interface GithubApiClient {
	get_pull_request(number u64) !PullRequestData
	get_pull_request_reviews(number u64) ![]PullRequestReview
	get_pull_request_comments(number u64) ![]PullRequestComment
	get_commit_metadata(sha &string) !map[string]CommitMetadata
	get_commit_files(sha &string) ![]CommitFileChange
	check_repo_write_permission(login &string) !bool
}
pub struct GithubService {
pub:
	client GithubApiClient
}
pub fn shared_client(client GithubApiClient) arc.Arc[GithubService] { return arc.new(GithubService{client: client}) }
pub struct ReportEntry {
pub:
	commit CommitDetails
	result ReviewOutcome
}
pub struct Report {
pub:
	entries []ReportEntry
}
