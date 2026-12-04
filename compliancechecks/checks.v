// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of tooling/compliance/src/checks.rs.
module compliancechecks

import sync.arc

pub const zed_zippy_comment_approval_pattern = '@zed-zippy approve'
pub const zed_zippy_group_approval = '@zed-industries/approved'
pub const zed_zippy_login = 'zed-zippy[bot]'

pub enum SuccessKind { approving_comment co_authored pull_request_reviewed zed_zippy_commit }
pub struct ReviewSuccess {
pub:
	kind SuccessKind
	comments []PullRequestComment
	authors []CommitAuthor
	reviews []PullRequestReview
	automated_kind AutomatedChangeKind
	actor string
}
pub fn (success &ReviewSuccess) reviewers() !string {
	mut names := []string{}
	match success.kind {
		.co_authored { for author in success.authors { names << author.display.clone() } }
		.pull_request_reviewed { for review in success.reviews { if review.user != none { names << '@${review.user.login}' } } }
		.approving_comment { for comment in success.comments { names << '@${comment.user.login}' } }
		.zed_zippy_commit { names << success.actor.clone() }
	}
	mut unique := []string{}
	for item in names { if item !in unique { unique << item.clone() } }
	if unique.len == 0 { return error('Expected at least one reviewer') }
	return unique.join(', ')
}
pub fn (success &ReviewSuccess) description() string {
	return match success.kind {
		.co_authored { 'Co-authored by an organization member' }
		.pull_request_reviewed { 'Approved by an organization review' }
		.approving_comment { 'Approved by an organization approval comment' }
		.zed_zippy_commit { 'Fully untampered automated ${success.automated_kind.description()}' }
	}
}
pub enum FailureKind {
	// todo: We could still query the GitHub API here to search for one
	no_pull_request_found
	unreviewed
	unexpected_zippy_action
	other
}
pub enum AutomatedFailureKind { no_mention_in_title missing_commit_data author_mismatch unexpected_co_authors not_signed invalid_signature unexpected_line_changes unexpected_files }
pub struct AutomatedChangeFailure {
pub:
	kind AutomatedFailureKind
	change_kind AutomatedChangeKind
	additions u64
	deletions u64
	found []string
}
pub fn (failure &AutomatedChangeFailure) description() string {
	return match failure.kind {
		.no_mention_in_title { 'No @-mention found in commit title' }
		.missing_commit_data { 'No commit data found on GitHub' }
		.author_mismatch { 'GitHub author does not match bot identity' }
		.unexpected_co_authors { 'Commit has unexpected co-authors' }
		.not_signed { 'Commit is not signed' }
		.invalid_signature { 'Commit signature is invalid' }
		.unexpected_line_changes { 'Unexpected line changes for ${failure.change_kind.description()} (${failure.additions} additions, ${failure.deletions} deletions, expected ${failure.change_kind.expected_loc()} each)' }
		.unexpected_files { 'Unexpected files changed for ${failure.change_kind.description()} (expected [${failure.change_kind.expected_files().join(', ')}], found [${failure.found.join(', ')}])' }
	}
}
pub struct ReviewFailure {
pub:
	kind FailureKind
	automated AutomatedChangeFailure
	other string
}
pub fn (failure &ReviewFailure) description() string {
	return match failure.kind {
		.no_pull_request_found { 'No pull request found' }
		.unreviewed { 'No qualifying organization approval found for the pull request' }
		.unexpected_zippy_action { 'Validating Zed Zippy change failed: ${failure.automated.description()}' }
		.other { 'Failed to inspect review state: ${failure.other}' }
	}
}
pub fn other_failure(err IError) ReviewFailure { return ReviewFailure{kind: .other, other: err.msg()} }
pub type ReviewOutcome = ReviewFailure | ReviewSuccess

pub fn (kind AutomatedChangeKind) validate_changes(metadata &CommitMetadata, files &[]CommitFileChange) ?AutomatedChangeFailure {
	expected := kind.expected_loc()
	if metadata.additions != expected || metadata.deletions != expected {
		return AutomatedChangeFailure{kind: .unexpected_line_changes, change_kind: kind, additions: metadata.additions, deletions: metadata.deletions}
	}
	expected_files := kind.expected_files()
	mut differs := files.len != expected_files.len
	for file in *files { if file.filename !in expected_files { differs = true } }
	if differs {
		mut found := []string{}
		for file in *files { found << file.filename.clone() }
		return AutomatedChangeFailure{kind: .unexpected_files, change_kind: kind, found: found}
	}
	return none
}

pub struct Reporter {
mut:
	commits []CommitDetails
	github_client arc.Arc[GithubService]
}
pub fn new_reporter(commits []CommitDetails, github_client arc.Arc[GithubService]) Reporter {
	return Reporter{commits: commits, github_client: github_client}
}
pub fn result_for_commit(commit CommitDetails, github_client arc.Arc[GithubService]) ReviewOutcome {
	reporter := new_reporter([]CommitDetails{}, github_client)
	return reporter.check_commit(&commit)
}

/// Method that checks every commit for compliance
pub fn (reporter &Reporter) check_commit(commit &CommitDetails) ReviewOutcome {
	if commit.pr_number == none {
		if commit.author_is_zed_zippy { return reporter.check_zippy_automated_change(commit) }
		return ReviewFailure{kind: .no_pull_request_found}
	}
	pull_request := reporter.github_client.get().client.get_pull_request(commit.pr_number) or { return other_failure(err) }
	mut reviews := reporter.check_approving_pull_request_review(&pull_request) or { return other_failure(err) }
	if reviews.len > 0 { return reviews.pop() }
	mut comments := reporter.check_approving_pull_request_comment(&pull_request) or { return other_failure(err) }
	if comments.len > 0 { return comments.pop() }
	mut authors := reporter.check_commit_co_authors(commit) or { return other_failure(err) }
	if authors.len > 0 { return authors.pop() }
	return ReviewFailure{kind: .unreviewed}
}

fn automated_failure(kind AutomatedFailureKind) ReviewFailure {
	return ReviewFailure{kind: .unexpected_zippy_action, automated: AutomatedChangeFailure{kind: kind}}
}
pub fn (reporter &Reporter) check_zippy_automated_change(commit &CommitDetails) ReviewOutcome {
	if commit.automated_change == none { return automated_failure(.no_mention_in_title) }
	change_kind := commit.automated_change.kind
	actor := commit.automated_change.actor.clone()
	metadata_map := reporter.github_client.get().client.get_commit_metadata(&commit.sha) or { return other_failure(err) }
	if commit.sha !in metadata_map { return automated_failure(.missing_commit_data) }
	metadata := metadata_map[commit.sha].clone()
	if metadata.primary_author.login == none { return automated_failure(.author_mismatch) }
	primary_login := metadata.primary_author.login.clone()
	if primary_login != zed_zippy_login { return automated_failure(.author_mismatch) }
	if metadata.co_authors != none { return automated_failure(.unexpected_co_authors) }
	if metadata.signature == none { return automated_failure(.not_signed) }
	if !metadata.signature.valid { return automated_failure(.invalid_signature) }
	files := reporter.github_client.get().client.get_commit_files(&commit.sha) or { return other_failure(err) }
	if failure := change_kind.validate_changes(&metadata, &files) {
		return ReviewFailure{kind: .unexpected_zippy_action, automated: failure}
	}
	return ReviewSuccess{kind: .zed_zippy_commit, automated_kind: change_kind, actor: '@${actor}'}
}
pub fn (reporter &Reporter) check_commit_co_authors(commit &CommitDetails) ![]ReviewSuccess {
	if !commit.has_co_authors { return []ReviewSuccess{} }
	metadata_map := reporter.github_client.get().client.get_commit_metadata(&commit.sha)!
	if commit.sha !in metadata_map { return []ReviewSuccess{} }
	metadata := metadata_map[commit.sha].clone()
	if metadata.co_authors == none { return []ReviewSuccess{} }
	mut authors := []CommitAuthor{}
	for author in metadata.co_authors {
		if author.login != none {
			login := author.login.clone()
			if reporter.github_client.get().client.check_repo_write_permission(&login)! { authors << author.clone() }
		}
	}
	if authors.len == 0 { return []ReviewSuccess{} }
	return [ReviewSuccess{kind: .co_authored, authors: authors}]
}
pub fn (reporter &Reporter) check_approving_pull_request_review(pull_request &PullRequestData) ![]ReviewSuccess {
	reviews := reporter.github_client.get().client.get_pull_request_reviews(pull_request.number)!
	mut qualifying := []PullRequestReview{}
	for review in reviews { if is_qualifying_review(&review, pull_request) { qualifying << review.clone() } }
	if qualifying.len == 0 { return []ReviewSuccess{} }
	return [ReviewSuccess{kind: .pull_request_reviewed, reviews: qualifying}]
}
pub fn (reporter &Reporter) check_approving_pull_request_comment(pull_request &PullRequestData) ![]ReviewSuccess {
	comments := reporter.github_client.get().client.get_pull_request_comments(pull_request.number)!
	mut qualifying := []PullRequestComment{}
	for comment in comments { if is_qualifying_comment(&comment, pull_request) { qualifying << comment.clone() } }
	if qualifying.len == 0 { return []ReviewSuccess{} }
	return [ReviewSuccess{kind: .approving_comment, comments: qualifying}]
}
pub fn is_qualifying_approval(author_login &string, has_author bool, state ?ReviewState, body &string, association ?AuthorAssociation, pull_request &PullRequestData) bool {
	if !has_author { return false }
	mut distinct_actor := true
	if pull_request.user != none { distinct_actor = pull_request.user.login != *author_login }
	approving_pattern := (state != none && state == ReviewState.approved) || contains_approving_pattern(body)
	actor_is_authorized := if association != none { association.has_write_access() } else { false }
	return distinct_actor && approving_pattern && actor_is_authorized
}
pub fn is_qualifying_review(review &PullRequestReview, pull_request &PullRequestData) bool {
	login := if review.user != none { review.user.login.clone() } else { '' }
	body := if review.body != none { review.body.clone() } else { '' }
	return is_qualifying_approval(&login, review.user != none, review.state, &body, review.author_association, pull_request)
}
pub fn is_qualifying_comment(comment &PullRequestComment, pull_request &PullRequestData) bool {
	body := if comment.body != none { comment.body.clone() } else { '' }
	return is_qualifying_approval(&comment.user.login, true, none, &body, comment.author_association, pull_request)
}
pub fn contains_approving_pattern(body &string) bool {
	return body.contains(zed_zippy_comment_approval_pattern) || body.contains(zed_zippy_group_approval)
}

fn check_report_entry(commit CommitDetails, client arc.Arc[GithubService], index int, total int) ReportEntry {
	short := if commit.sha.len > 8 { commit.sha[..8] } else { commit.sha.clone() }
	println('Checking commit "${short}" (${index + 1}/${total})')
	reporter := new_reporter([]CommitDetails{}, client)
	result := reporter.check_commit(&commit)
	if result is ReviewFailure { println('Commit "${short}" failed review: ${result.description()}') }
	return ReportEntry{commit: commit, result: result}
}
pub fn (reporter Reporter) generate_report(max_concurrent_checks int) Report {
	mut owned_client := reporter.github_client
	defer { owned_client.drop() }
	commits := reporter.commits
	mut tasks := []ReportTask{}
	mut entries := []ReportEntry{}
	// futures::buffered requires a nonzero concurrency; reject a stalled queue.
	if max_concurrent_checks <= 0 { panic('max_concurrent_checks must be positive') }
	mut next := 0
	total := commits.len
	for next < total && tasks.len < max_concurrent_checks {
		commit := commits[next].clone()
		worker := spawn check_report_entry(commit, owned_client.clone(), next, total)
		tasks << ReportTask{handle: worker}
		next++
	}
	for tasks.len > 0 {
		task := tasks.pop_left()
		entries << task.handle.wait()
		if next < total {
			commit := commits[next].clone()
			worker := spawn check_report_entry(commit, owned_client.clone(), next, total)
		tasks << ReportTask{handle: worker}
			next++
		}
	}
	return Report{entries: entries}
}

struct ReportTask implements Copy {
 handle thread ReportEntry
}
