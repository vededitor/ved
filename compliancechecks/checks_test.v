// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module compliancechecks

import sync.arc

struct FakeClient {
	pr PullRequestData = PullRequestData{number: 1, user: User{login: 'author'}}
	reviews []PullRequestReview
	comments []PullRequestComment
	metadata map[string]CommitMetadata
	files []CommitFileChange
	allowed []string
	fail_at string
	calls arc.Atomic[int]
}
fn (client &FakeClient) get_pull_request(_ u64) !PullRequestData {
	client.calls.add(1)
	if client.fail_at == 'pr' { return error('pr unavailable') }
	return client.pr.clone()
}
fn (client &FakeClient) get_pull_request_reviews(_ u64) ![]PullRequestReview {
	client.calls.add(10)
	if client.fail_at == 'reviews' { return error('reviews unavailable') }
	mut result := []PullRequestReview{}
	for item in client.reviews { result << item.clone() }
	return result
}
fn (client &FakeClient) get_pull_request_comments(_ u64) ![]PullRequestComment {
	client.calls.add(100)
	if client.fail_at == 'comments' { return error('comments unavailable') }
	mut result := []PullRequestComment{}
	for item in client.comments { result << item.clone() }
	return result
}
fn (client &FakeClient) get_commit_metadata(_ &string) !map[string]CommitMetadata {
	client.calls.add(1000)
	if client.fail_at == 'metadata' { return error('metadata unavailable') }
	mut result := map[string]CommitMetadata{}
	for key, value in client.metadata { result[key] = value.clone() }
	return result
}
fn (client &FakeClient) get_commit_files(_ &string) ![]CommitFileChange {
	client.calls.add(10000)
	if client.fail_at == 'files' { return error('files unavailable') }
	mut result := []CommitFileChange{}
	for item in client.files { result << item.clone() }
	return result
}
fn (client &FakeClient) check_repo_write_permission(login &string) !bool {
	client.calls.add(100000)
	if client.fail_at == 'permission' { return error('permission unavailable') }
	return *login in client.allowed
}
fn approval(login string, association AuthorAssociation, state ?ReviewState, body ?string) PullRequestReview {
	return PullRequestReview{user: User{login: login}, author_association: association, state: state, body: body}
}
fn assert_failure(outcome ReviewOutcome, kind FailureKind) {
	if outcome is ReviewFailure { assert outcome.kind == kind } else { assert false }
}
fn assert_success(outcome ReviewOutcome, kind SuccessKind) {
	if outcome is ReviewSuccess { assert outcome.kind == kind } else { assert false }
}
fn test_approval_patterns_author_and_permission() {
	pr := PullRequestData{user: User{login: 'alice'}}
	good := approval('bob', .member, .approved, none)
	assert is_qualifying_review(&good, &pr)
	self := approval('alice', .member, .approved, none)
	assert !is_qualifying_review(&self, &pr)
	external := approval('bob', .contributor, .approved, none)
	assert !is_qualifying_review(&external, &pr)
	body := approval('bob', .collaborator, .commented, 'prefix @zed-zippy approve suffix')
	assert is_qualifying_review(&body, &pr)
	group := approval('bob', .owner, none, '@zed-industries/approved')
	assert is_qualifying_review(&group, &pr)
	no_user := PullRequestReview{state: .approved, author_association: .member}
	assert !is_qualifying_review(&no_user, &pr)
	unknown_pr := PullRequestData{}
	assert is_qualifying_review(&good, &unknown_pr)
	wrong_case := ' @ZED-ZIPPY approve'
	assert !contains_approving_pattern(&wrong_case)
}
fn test_review_precedes_comment_and_coauthors() {
	calls := arc.new_atomic(0)
	client := shared_client(FakeClient{calls: calls.clone(), reviews: [approval('bob', .member, .approved, none)], fail_at: 'comments'})
	result := result_for_commit(CommitDetails{sha:'abc', pr_number: 1, has_co_authors:true}, client)
	assert_success(result, .pull_request_reviewed)
	assert calls.load() == 11
}
fn test_comment_precedes_coauthors() {
	calls := arc.new_atomic(0)
	client := shared_client(FakeClient{calls: calls.clone(), comments: [PullRequestComment{user:User{login:'bob'}, body:'@zed-zippy approve',author_association:.member}], fail_at:'metadata'})
	assert_success(result_for_commit(CommitDetails{sha:'abc',pr_number:1,has_co_authors:true},client),.approving_comment)
	assert calls.load() == 111
}
fn test_author_filter_and_missing_metadata() {
	calls := arc.new_atomic(0)
	client := shared_client(FakeClient{calls:calls.clone(), metadata:{'abc':CommitMetadata{co_authors:[CommitAuthor{login:'bob',display:'Bob <b@x>'},CommitAuthor{login:'carol',display:'Carol'},CommitAuthor{display:'Unknown'}]}},allowed:['bob']})
	result := result_for_commit(CommitDetails{sha:'abc',pr_number:1,has_co_authors:true},client)
	if result is ReviewSuccess { assert result.kind == .co_authored; assert result.reviewers() or { panic(err) } == 'Bob <b@x>' } else { assert false }
	assert calls.load() == 201111
	other := shared_client(FakeClient{calls:arc.new_atomic(0)})
	assert_failure(result_for_commit(CommitDetails{sha:'missing',pr_number:1,has_co_authors:true},other),.unreviewed)
}
fn test_missing_pr_and_service_errors() {
	calls := arc.new_atomic(0)
	client := shared_client(FakeClient{calls:calls.clone(),fail_at:'pr'})
	assert_failure(result_for_commit(CommitDetails{},client.clone()),.no_pull_request_found)
	assert calls.load() == 0
	result := result_for_commit(CommitDetails{pr_number:1},client)
	if result is ReviewFailure { assert result.kind == .other; assert result.description() == 'Failed to inspect review state: pr unavailable' } else { assert false }
}
fn test_unique_reviewers_and_empty_error() {
	success := ReviewSuccess{kind:.pull_request_reviewed,reviews:[approval('bob',.member,.approved,none),approval('bob',.member,.approved,none),approval('carol',.member,.approved,none)]}
	assert success.reviewers() or { panic(err) } == '@bob, @carol'
	empty := ReviewSuccess{}
	empty.reviewers() or { assert err.msg() == 'Expected at least one reviewer'; return }
	assert false
}
fn make_metadata(signature ?Signature, coauthors ?[]CommitAuthor, login ?string, additions u64, deletions u64) CommitMetadata {
	return CommitMetadata{signature:signature,co_authors:coauthors,primary_author:CommitAuthor{login:login},additions:additions,deletions:deletions}
}
fn automated_commit() CommitDetails { return CommitDetails{sha:'bot',author_is_zed_zippy:true,automated_change:DetectedAutomatedChange{kind:.version_bump,actor:'bob'}} }
fn automated_result(value ?CommitMetadata, files []CommitFileChange) ReviewOutcome {
	mut values := map[string]CommitMetadata{}
	if v := value { values['bot'] = v }
	client := shared_client(FakeClient{calls:arc.new_atomic(0),metadata:values,files:files})
	return result_for_commit(automated_commit(),client)
}
fn assert_automated_failure(outcome ReviewOutcome, kind AutomatedFailureKind) {
	if outcome is ReviewFailure { assert outcome.kind == .unexpected_zippy_action; assert outcome.automated.kind == kind } else { assert false }
}
fn test_every_automated_validation_failure() {
	assert_automated_failure(result_for_commit(CommitDetails{author_is_zed_zippy:true},shared_client(FakeClient{calls:arc.new_atomic(0)})),.no_mention_in_title)
	assert_automated_failure(automated_result(none,[]CommitFileChange{}),.missing_commit_data)
	assert_automated_failure(automated_result(make_metadata(Signature{valid:true},none,'other',2,2),[]CommitFileChange{}),.author_mismatch)
	assert_automated_failure(automated_result(make_metadata(Signature{valid:true},[]CommitAuthor{},zed_zippy_login,2,2),[]CommitFileChange{}),.unexpected_co_authors)
	assert_automated_failure(automated_result(make_metadata(none,none,zed_zippy_login,2,2),[]CommitFileChange{}),.not_signed)
	assert_automated_failure(automated_result(make_metadata(Signature{valid:false},none,zed_zippy_login,2,2),[]CommitFileChange{}),.invalid_signature)
	assert_automated_failure(automated_result(make_metadata(Signature{valid:true},none,zed_zippy_login,2,1),[]CommitFileChange{}),.unexpected_line_changes)
	assert_automated_failure(automated_result(make_metadata(Signature{valid:true},none,zed_zippy_login,2,2),[CommitFileChange{filename:'wrong'}]),.unexpected_files)
}
fn test_automated_success_and_descriptions() {
	result := automated_result(make_metadata(Signature{valid:true},none,zed_zippy_login,2,2),[CommitFileChange{filename:'crates/zed/Cargo.toml'},CommitFileChange{filename:'Cargo.lock'}])
	if result is ReviewSuccess { assert result.reviewers() or { panic(err) } == '@bob'; assert result.description() == 'Fully untampered automated version bump' } else { assert false }
	failure := AutomatedChangeFailure{kind:.unexpected_line_changes,change_kind:.release_channel_update,additions:3,deletions:0}
	assert failure.description() == 'Unexpected line changes for release channel update (3 additions, 0 deletions, expected 1 each)'
}
fn test_report_preserves_order_and_shared_owner() {
	client := shared_client(FakeClient{calls:arc.new_atomic(0)})
	weak := client.downgrade()
	reporter := new_reporter([CommitDetails{sha:'aaaaaaaaa'},CommitDetails{sha:'bbbbbbbbb'},CommitDetails{sha:'ccccccccc'}],client)
	report := reporter.generate_report(2)
	assert report.entries.len == 3
	assert report.entries[0].commit.sha == 'aaaaaaaaa'
	assert report.entries[1].commit.sha == 'bbbbbbbbb'
	assert report.entries[2].commit.sha == 'ccccccccc'
	assert weak.upgrade() == none
}
