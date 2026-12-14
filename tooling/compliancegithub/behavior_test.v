// SPDX-License-Identifier: Apache-2.0
module compliancegithub

import sync
import sync.arc

// Private mutable state lives inline in its owning Arc payload. The mutex is
// uniquely owned by this cell: the final payload destructor destroys its native
// synchronization resources and releases the allocation returned by new_mutex.
// A mutable reference to value is formed only while this mutex is held, remains
// inside that lexical scope, and is never returned or passed to native code.
struct StateCell[T] implements Owned, Drop {
mut:
	value    T
	gate     &sync.Mutex @[required]
	released bool
}

fn state_cell[T](value T) StateCell[T] {
	return StateCell[T]{ value: value, gate: sync.new_mutex() }
}

fn (cell &StateCell[T]) acquire() {
	mut gate := unsafe { cell.gate }
	gate.lock()
}

fn (cell &StateCell[T]) release() {
	mut gate := unsafe { cell.gate }
	gate.unlock()
}

fn (mut cell StateCell[T]) drop() {
	if cell.released { return }
	cell.released = true
	drop_owned(cell.value)
	cell.gate.destroy()
	unsafe { free(cell.gate) }
}

struct TestState {
mut:
	calls []string
	positions map[u64]int
	member string = 'member'
	permission string = 'read'
	failure string
	application_drops int
	client_drops int
	stream_drops int
	permission_calls int
	label_calls int
}
struct Harness implements Owned, Drop { mut: cell StateCell[TestState] }
fn (mut h Harness) drop() { h.cell.drop() }
fn harness() arc.Arc[Harness] {
	mut calls := []string{cap: 64}; calls.flags.set(.noslices)
	return arc.new(Harness{cell: state_cell(TestState{calls: calls})})
}
fn (h &Harness) record(call string) {
	h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }; data.calls << call
}
fn (h &Harness) configure(member string, permission string, failure string) {
	h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }
	data.member = member; data.permission = permission; data.failure = failure
}
fn (h &Harness) advance(page u64) int {
	h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }; position := data.positions[page]; data.positions[page] = position + 1; return position
}
struct FakeApi implements Owned, Drop { mut: h arc.Arc[Harness] drops arc.Atomic[int] released bool }
fn (mut api FakeApi) drop() {
	if api.released { return }
	api.released = true; api.drops.add(1); api.h.drop(); api.drops.drop()
}
fn fake_runtime(h &arc.Arc[Harness], drops &arc.Atomic[int]) Runtime { return unsafe { runtime(FakeApi{h: h.clone(), drops: drops.clone()}) } }
fn (api &FakeApi) install_tls_provider() { api.h.get().record('tls'.to_owned()) }
fn (api &FakeApi) build_application(id u64, key &string, cache bool) !u64 {
	assert id == 42 && *key == 'pem' && cache
	api.h.get().record('build'.to_owned())
	if api.h.get().cell.value.failure == 'build' { return error('invalid PEM') }
	return 1
}
fn (api &FakeApi) installations_await(id u64) ![]Installation {
	assert id == 1; api.h.get().record('installations'.to_owned())
	if api.h.get().cell.value.failure == 'installations' { return error('offline') }
	return [Installation{id: 7, account: GithubUser{login: 'elsewhere'.to_owned()}}, Installation{id: 8, account: GithubUser{login: 'org'.to_owned()}}, Installation{id: 9, account: GithubUser{login: 'org'.to_owned()}}]
}
fn (api &FakeApi) installation(application u64, id u64) !u64 {
	assert application == 1 && id == 8; api.h.get().record('installation8'.to_owned())
	if api.h.get().cell.value.failure == 'installation' { return error('denied') }
	return 2
}
fn (api &FakeApi) release_client(id u64) {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }
	if id == 1 { data.application_drops++ } else { assert id == 2; data.client_drops++ }
}
fn (api &FakeApi) pull_request_await(id u64, owner &string, repo &string, number u64) !NativePullRequest {
	assert id == 2 && *owner == 'org' && *repo == 'repo' && number == 13
	api.h.get().record('pull'.to_owned())
	return NativePullRequest{number: number, user: some(GithubUser{login: 'author'.to_owned()}), labels: some([NativeLabel{name: 'ready'.to_owned()}])}
}

fn (api &FakeApi) page_await(id u64, kind PageKind, owner &string, repo &string, number u64, size u8) !Page {
	assert id == 2 && *owner == 'org' && *repo == 'repo' && size == 100
	assert number == if kind == .members { u64(0) } else { u64(13) }
	api.h.get().record('page${int(kind)}')
	if api.h.get().cell.value.failure == 'page' { return error('page failed') }
	return Page{id: u64(int(kind) + 10)}
}
fn (api &FakeApi) stream_next_await(id u64, page u64) !Maybe[PageItem] {
	assert id == 2
	position := api.h.get().advance(page)
	if api.h.get().cell.value.failure == 'stream' && position == 1 { return error('stream failed') }
	if position > 1 { return absent[PageItem]() }
	if page == 10 {
		if position == 0 { return some(PageItem(NativeReview{user: some(GithubUser{login: 'reviewer'.to_owned()}), state: NativeReviewState.approved, body: some('LGTM'.to_owned()), association: NativeAssociation.member})) }
		return some(PageItem(NativeReview{state: NativeReviewState.unknown, association: NativeAssociation.unknown}))
	}
	if page == 11 { return some(PageItem(NativeComment{user: GithubUser{login: 'commenter'.to_owned()}, body: some('comment'.to_owned()), association: NativeAssociation.contributor})) }
	return some(PageItem(GithubUser{login: api.h.get().cell.value.member.clone()}))
}
fn (api &FakeApi) release_stream(_ u64) {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }; data.stream_drops++
}
fn (api &FakeApi) graphql_await(id u64, query &QueryBody) !string {
	assert id == 2 && query.query.contains('commitabc: object(oid: "abc")')
	api.h.get().record('graphql'.to_owned())
	if api.h.get().cell.value.failure == 'graphql' { return error('network failed') }
	return '{}'.to_owned()
}
fn (api &FakeApi) decode_metadata(text &string) !GraphQLResponse[CommitMetadataResponse] {
	assert *text == '{}'
	if api.h.get().cell.value.failure == 'decode' { return error('bad envelope') }
	return GraphQLResponse[CommitMetadataResponse]{data: some(CommitMetadataResponse{repository: CommitMetadataBySha{values: {'abc': CommitMetadata{added: 7, deleted: 2}}}})}
}
fn (_ &FakeApi) commit_files_await(id u64, owner &string, repo &string, sha &string) !Maybe[[]CommitFileChange] {
	assert id == 2 && *owner == 'org' && *repo == 'repo'
	if *sha == 'empty' { return absent[[]CommitFileChange]() }
	return some([CommitFileChange{filename: 'source.rs'.to_owned()}])
}
fn (api &FakeApi) permission_await(id u64, path &string) !string {
	assert id == 2 && *path == '/repos/org/repo/collaborators/target/permission'
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }; data.permission_calls++; return data.permission.clone()
}
fn (api &FakeApi) add_labels_await(id u64, owner &string, repo &string, number u64, labels &[]string) ! {
	assert id == 2 && *owner == 'org' && *repo == 'repo' && number == 13
	assert labels.len == 1 && labels[0] == pr_review_label
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut data := unsafe { &h.cell.value }; data.label_calls++
}

fn client_for(runtime &Runtime) Client { key := 'pem'; org := 'org'; return new_client(runtime, 42, &key, &org) or { panic(err) } }
fn repo_for() Repository { owner := 'org'; name := 'repo'; return repository(&owner, &name) }

fn test_author_identity_display_and_signature_borrows() {
	one := CommitAuthor{name: 'One'.to_owned(), email: 'one@x'.to_owned(), github_user: some(github_login('login'.to_owned()))}
	two := CommitAuthor{name: 'Two'.to_owned(), email: 'two@x'.to_owned(), github_user: some(github_login('login'.to_owned()))}
	three := CommitAuthor{name: 'One'.to_owned(), email: 'one@x'.to_owned(), github_user: some(github_login('other'.to_owned()))}
	fallback := CommitAuthor{name: 'One'.to_owned(), email: 'different@x'.to_owned()}
	assert one.equals(&two) && !one.equals(&three) && one.equals(&fallback)
	assert one.str() == 'One (@login)' && fallback.str() == 'One (different@x)'
	user := one.user() or { panic('missing user') }
	assert *user.as_str() == 'login'
	signature := CommitSignature{valid: true, signer_user: some(github_login('signer'.to_owned()))}
	assert signature.is_valid()
	assert (signature.signer() or { panic('missing signer') }).str() == '@signer'
}

fn test_approvable_optional_fields_and_consuming_body_update() {
	review := PullRequestReview{user: some(GithubUser{login: 'author'.to_owned()}), state: ReviewState.approved, association: AuthorAssociation.member}
	updated := with_body(review, 'body'.to_owned())
	assert *(updated.author_login() or { panic('missing login') }) == 'author'
	assert *(updated.body() or { panic('missing body') }) == 'body'
	assert (updated.review_state() or { panic('missing state') }) == ReviewState.approved
	assert (updated.author_association() or { panic('missing association') }).has_write_access()
	comment := PullRequestComment{user: GithubUser{login: 'commenter'.to_owned()}}
	assert *(comment.author_login() or { panic('missing login') }) == 'commenter'
	assert comment.body() == none && comment.review_state() == none && comment.author_association() == none
	for association in [AuthorAssociation.owner, .member, .collaborator] { assert association.has_write_access() }
	for association in [AuthorAssociation.contributor, .first_time_contributor, .first_timer, .mannequin, .none] { assert !association.has_write_access() }
}

fn test_coauthor_filter_nodes_defaults_and_sha_aliases() {
	primary := CommitAuthor{name: 'primary'.to_owned(), email: 'a@x'.to_owned()}
	wire := CommitMetadataWire{author: primary.clone(), authors: Nodes[CommitAuthor]{nodes: [primary.clone(), CommitAuthor{name: 'other'.to_owned(), email: 'b@x'.to_owned()}, primary.clone()]}}
	metadata := metadata_from_wire(wire)
	assert metadata.primary_author().equals(&primary)
	assert metadata.signature() == none && metadata.additions() == 0 && metadata.deletions() == 0
	mut authors := metadata.co_authors() or { panic('expected coauthor') }
	assert (authors.next() or { panic('expected next') }).name == 'other'
	assert authors.next() == none
	empty := CommitMetadata{author: primary.clone(), authors: [primary.clone()]}
	assert empty.co_authors() == none
	by_sha := deserialize_metadata_keys({'commitabc': metadata.clone(), 'commitcommitdef': empty.clone(), 'raw': empty.clone()})
	assert 'abc' in by_sha.values && 'commitdef' in by_sha.values && 'raw' in by_sha.values
	assert 'commitabc' !in by_sha.values
}

fn test_graphql_errors_dominate_data_and_exact_query_shape() {
	nodes := deserialize_nodes(Nodes[string]{nodes: ['node'.to_owned()]})
	assert nodes == ['node']
	value := into_data(GraphQLResponse[string]{data: some('value'.to_owned()), errors: some([]GraphQLError{})}) or { panic(err) }
	assert value == 'value'
	into_data(GraphQLResponse[string]{data: some('discard'.to_owned()), errors: some([GraphQLError{message: 'one'.to_owned()}, GraphQLError{message: 'two'.to_owned()}])}) or { assert err.msg() == 'GraphQL error: one; two' }
	into_data(GraphQLResponse[string]{}) or { assert err.msg() == 'GraphQL response contained no data' }
	org := 'org'; name := 'repo'
	shas := [commit_sha('abc'.to_owned()), commit_sha('def'.to_owned())]
	query := build_commit_metadata_query(&org, &name, &shas)
	assert !query.contains('\n')
	assert query.starts_with('{  repository(owner: "org", name: "repo") { commitabc: object(oid: "abc")')
	assert query.contains('commitdef: object(oid: "def")') && query.contains('authors(first: 10)') && query.contains('isValid')
	assert query.ends_with('  } }')
	no_shas := []CommitSha{}
	assert build_commit_metadata_query(&org, &name, &no_shas) == '{  repository(owner: "org", name: "repo") {   } }'
	zed := zed_repository()
	assert *zed.owner() == 'zed-industries' && *zed.name() == 'zed'
}

fn test_client_initialization_order_error_context_and_release() {
	for failure in ['', 'build', 'installations', 'installation', 'missing'] {
		drops := arc.new_atomic(0); h := harness(); h.get().configure('member'.to_owned(), 'read'.to_owned(), failure.clone())
		r := fake_runtime(&h, &drops)
		key := 'pem'; org := if failure == 'missing' { 'absent' } else { 'org' }
		job := request_new_client(&r, 42, &key, &org)
		assert h.get().cell.value.calls.len == 0
		if client := run_client(job) {
			assert failure == ''
			assert h.get().cell.value.calls == ['tls', 'build', 'installations', 'installation8']
			drop_owned(client)
			assert h.get().cell.value.client_drops == 1
		} else {
			if failure == 'installations' { assert err.msg() == 'Failed to fetch installations: offline' }
			if failure == 'missing' { assert err.msg() == 'Could not find Zed repository in installations' }
			assert h.get().cell.value.client_drops == 0
		}
		assert h.get().cell.value.application_drops == if failure == 'build' { 0 } else { 1 }
		drop_owned(r)
		assert drops.load() == 1
	}
}

fn retained_request(runtime &Runtime) Task[PullRequestData] {
	client := client_for(runtime); repo := repo_for()
	return client.request_pull_request(&repo, 13)
}
fn test_cold_request_owns_inputs_releases_client_and_cancellation() {
	drops := arc.new_atomic(0); h := harness(); r := fake_runtime(&h, &drops)
	task := retained_request(&r)
	assert 'pull' !in h.get().cell.value.calls && h.get().cell.value.client_drops == 0
	pr := run(task) or { panic(err) }
	assert pr.number == 13 && (pr.user.get() or { panic('missing user') }).login == 'author'
	labels := pr.labels.get() or { panic('missing labels') }
	assert (*labels)[0] == 'ready'
	assert h.get().cell.value.client_drops == 1
	{
		cancelled := retained_request(&r)
		drop_owned(cancelled)
	}
	assert h.get().cell.value.client_drops == 2
	drop_owned(r)
	assert drops.load() == 1
}
fn test_review_comment_conversions_unknowns_and_pagination() {
	drops := arc.new_atomic(0); h := harness(); r := fake_runtime(&h, &drops)
	c := client_for(&r); repo := repo_for()
	reviews := run(c.request_reviews(&repo, 13)) or { panic(err) }
	assert reviews.len == 2
	assert (reviews[0].review_state() or { panic('state') }) == .approved
	assert (reviews[1].review_state() or { panic('state') }) == .other
	assert (reviews[1].author_association() or { panic('association') }) == .none
	assert reviews[1].body() == none && reviews[1].author_login() == none
	comments := run(c.request_comments(&repo, 13)) or { panic(err) }
	assert comments.len == 2 && comments[0].review_state() == none
	assert *(comments[0].body() or { panic('body') }) == 'comment'
	assert h.get().cell.value.stream_drops == 2
}
struct RejectSecond { h arc.Arc[Harness] }
fn (predicate &RejectSecond) accepts(_ &PageItem) bool { return predicate.h.get().cell.value.positions[10] < 2 }
fn test_filtered_stream_stops_at_first_false_and_propagates_error() {
	for fail in [false, true] {
		drops := arc.new_atomic(0); h := harness(); r := fake_runtime(&h, &drops)
		c := client_for(&r)
		if fail {
			h.get().configure('member'.to_owned(), 'read'.to_owned(), 'stream'.to_owned())
			c.get_all(Page{id: 10}) or { assert err.msg() == 'stream failed' }
		} else {
			items := c.get_filtered(Page{id: 10}, RejectSecond{h: h.clone()}) or { panic(err) }
			assert items.len == 1
		}
		assert h.get().cell.value.positions[10] == 2 && h.get().cell.value.stream_drops == 1
	}
}

fn via_api(api &GithubApiClient, repo &Repository) !PullRequestData { return api.get_pull_request(repo, 13) }
fn test_metadata_files_label_request_bodies_and_api_dispatch() {
	drops := arc.new_atomic(0); h := harness(); r := fake_runtime(&h, &drops)
	c := client_for(&r); repo := repo_for()
	assert (via_api(&c, &repo) or { panic(err) }).number == 13
	shas := [commit_sha('abc'.to_owned())]
	metadata := run(c.request_metadata(&repo, &shas)) or { panic(err) }
	assert metadata.values['abc'].additions() == 7 && metadata.values['abc'].deletions() == 2
	sha := commit_sha('abc'.to_owned())
	files := run(c.request_files(&repo, &sha)) or { panic(err) }
	assert files.len == 1 && files[0].filename == 'source.rs'
	empty := commit_sha('empty'.to_owned())
	assert (run(c.request_files(&repo, &empty)) or { panic(err) }).len == 0
	label := pr_review_label
	run(c.request_label(&repo, &label, 13)) or { panic(err) }
	assert h.get().cell.value.label_calls == 1
	h.get().configure('member'.to_owned(), 'read'.to_owned(), 'decode'.to_owned())
	c.get_commit_metadata(&repo, &shas) or { assert err.msg() == 'Failed to parse GraphQL response envelope: bad envelope' }
	h.get().configure('member'.to_owned(), 'read'.to_owned(), 'graphql'.to_owned())
	c.get_commit_metadata(&repo, &shas) or { assert err.msg() == 'network failed' }
}

fn test_permission_org_short_circuit_and_lowercase_permission() {
	for permission in ['member', 'write', 'admin', 'read', 'WRITE', 'unknown'] {
		drops := arc.new_atomic(0); h := harness()
		member := if permission == 'member' { 'target'.to_owned() } else { 'elsewhere'.to_owned() }
		h.get().configure(member, permission.clone(), ''.to_owned())
		r := fake_runtime(&h, &drops); c := client_for(&r); repo := repo_for(); login := github_login('target'.to_owned())
		allowed := run(c.request_permission(&repo, &login)) or { panic(err) }
		assert allowed == (permission in ['member', 'write', 'admin'])
		assert h.get().cell.value.permission_calls == if permission == 'member' { 0 } else { 1 }
		assert h.get().cell.value.positions[12] == 3
	}
}

