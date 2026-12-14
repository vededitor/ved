// vtest vflags: -ownership -gc none -no-skip-unused
module skillcreatorpage

import modules.extensions.wasmhostv080 as api
import sync.arc
import encoding.utf8

struct ImportCounts implements IClone {
	created arc.Atomic[int] = arc.new_atomic(0)
	released arc.Atomic[int] = arc.new_atomic(0)
	cancelled arc.Atomic[int] = arc.new_atomic(0)
}
struct ImportScript implements IClone {
	status u16 = 200
	bytes []u8
	text string
	pending int
	send_failure bool
	read_failure bool
	present bool
	is_directory bool
}
struct ImportNative {
mut:
	counts ImportCounts
	owners []api.Handle
	script ImportScript
	remaining int
	future bool
	complete bool
}
fn import_native(kind api.NativeKind, counts &ImportCounts, owners []api.Handle, script ImportScript) api.Handle {
	counts.created.add(1)
	ptr := unsafe { vcalloc(int(sizeof(ImportNative))) }
	unsafe { *(&ImportNative(ptr)) = ImportNative{counts: counts.clone(), owners: owners, remaining: script.pending, script: script, future: kind == .future} }
	return api.handle(u64(ptr), kind, import_release)
}
fn import_release(id u64) {
	mut native := unsafe { &ImportNative(voidptr(id)) }
	native.counts.released.add(1)
	if native.future && !native.complete { native.counts.cancelled.add(1) }
	native.owners = []api.Handle{}
	native.script = ImportScript{}
	native.counts.created.drop()
	native.counts.released.drop()
	native.counts.cancelled.drop()
	unsafe { free(native) }
}
fn import_poll[T](owner &api.Handle, produce fn (&ImportNative) T) api.NativePoll[T] {
	mut native := unsafe { &ImportNative(voidptr(owner.id())) }
	assert native.future && !native.complete
	if native.remaining > 0 { native.remaining--; return api.native_pending[T]() }
	native.complete = true
	if native.script.send_failure { return api.native_failed[T](api.failure('native failure')) }
	return api.native_ready[T](produce(native))
}
fn import_response(native &ImportNative) SkillHttpResponse {
	return SkillHttpResponse{status: native.script.status, native: import_native(.response, &native.counts, native.owners.clone(), native.script.clone())}
}
fn import_bytes(native &ImportNative) []u8 { return native.script.bytes.clone() }
fn import_existence(native &ImportNative) SkillPathExistence { return SkillPathExistence{present: native.script.present, is_directory: native.script.is_directory} }
fn import_unit(_ &ImportNative) api.Unit { return api.Unit{} }
fn poll_import_response(owner &api.Handle) api.NativePoll[SkillHttpResponse] { return import_poll[SkillHttpResponse](owner, import_response) }
fn poll_import_bytes(owner &api.Handle) api.NativePoll[[]u8] { return import_poll[[]u8](owner, import_bytes) }
fn poll_import_existence(owner &api.Handle) api.NativePoll[SkillPathExistence] { return import_poll[SkillPathExistence](owner, import_existence) }
fn poll_import_unit(owner &api.Handle) api.NativePoll[api.Unit] { return import_poll[api.Unit](owner, import_unit) }

struct ImportFixture {
	counts ImportCounts
mut:
	environment ?string
	responses []ImportScript
	headers []string
	policies []SkillRedirectPolicy
	requested_urls []string
	read_limits []u64
	maximum int = 4096
	maximum_description int = 12
	metadata_calls int
	metadata_failure bool
}
fn (fixture &ImportFixture) http() api.Handle { return import_native(.state, &fixture.counts, []api.Handle{}, ImportScript{}) }
fn (mut fixture ImportFixture) env_var(name &string) ?string { assert *name == 'GITHUB_TOKEN'; if value:=fixture.environment {return value.clone()};return none }
// The fixture implements only the URLs in these tests; the production interface
// requires the actual Rust url::Url parser and canonical URL owner.
fn (mut fixture ImportFixture) parse_url(input &string) !SkillUrl {
	separator := input.index('://') or { return api.failure('invalid URL') }
	scheme := (*input)[..separator]
	rest := (*input)[separator + 3..]
	slash := rest.index('/') or { return api.failure('missing path') }
	host := rest[..slash].to_lower_ascii()
	path_with_query := rest[slash + 1..]
	mut path := path_with_query.clone()
	if query := path.index('?') { path = path[..query] }
	if fragment := path.index('#') { path = path[..fragment] }
	return SkillUrl{canonical: input.clone(), scheme: scheme, host: host, hierarchical: true, path_segments: path.split('/'), native: import_native(.url, &fixture.counts, []api.Handle{}, ImportScript{})}
}
fn (mut fixture ImportFixture) max_skill_file_size() int { return fixture.maximum }
fn (mut fixture ImportFixture) max_skill_description_len() int { return fixture.maximum_description }
fn (mut fixture ImportFixture) build_get(url &string, redirects SkillRedirectPolicy, authorization ?string) !api.Handle {
	fixture.requested_urls << url.clone()
	fixture.policies << redirects
	fixture.headers << (authorization or { ''.to_owned() })
	return import_native(.request, &fixture.counts, []api.Handle{}, ImportScript{})
}
fn (mut fixture ImportFixture) send_skill_request(http api.Handle, request api.Handle) api.Job[SkillHttpResponse] {
	assert fixture.responses.len > 0
	script := fixture.responses.pop_left()
	return api.job[SkillHttpResponse](import_native(.future, &fixture.counts, [http, request], script), poll_import_response)
}
fn (mut fixture ImportFixture) read_skill_body(response SkillHttpResponse, maximum u64) api.Job[[]u8] {
	fixture.read_limits << maximum
	native := unsafe { &ImportNative(voidptr(response.native.id())) }
	count := if u64(native.script.bytes.len) > maximum { int(maximum) } else { native.script.bytes.len }
	script := ImportScript{bytes: native.script.bytes[..count], pending: native.script.pending, send_failure: native.script.read_failure}
	return api.job[[]u8](import_native(.future, &fixture.counts, [response.native], script), poll_import_bytes)
}
fn (mut fixture ImportFixture) decode_skill_utf8(bytes []u8) !string {
	if !utf8.validate(bytes.data, bytes.len) { return api.failure('invalid UTF-8 sequence') }
	return bytes.bytestr()
}
fn (mut fixture ImportFixture) skill_utf8_lossy(bytes &[]u8) string {
	// Test bodies are valid UTF-8, except the explicit invalid-UTF8 success test.
	return bytes.bytestr()
}
fn (mut fixture ImportFixture) parse_skill_file(content &string) !ImportedSkill {
	fixture.metadata_calls++
	if fixture.metadata_failure { return api.failure('invalid imported metadata') }
	assert content.contains('---')
	return ImportedSkill{name: 'frontmatter-name'.to_owned(), description: 'Metadata description'.to_owned(), body: '\u2003# Body\n\u2003'.to_owned(), disable_model_invocation: true}
}
fn (mut fixture ImportFixture) slugify_skill_name(stem &string) ?string {
	if stem.len == 0 { return none }
	return stem.to_lower_ascii().replace(' ', '-')
}
fn (mut fixture ImportFixture) truncate_skill_description(description &string, maximum int) string {
	runes := description.runes()
	if runes.len <= maximum { return description.clone() }
	return runes[..maximum].string()
}

fn settle_import(mut task FetchSkillTask, mut host ImportHost) api.NativePoll[ImportedSkill] {
	for _ in 0 .. 20 {
		result := task.poll(mut host)
		if result.state != .pending { return result }
	}
	panic('scripted import did not settle')
}

fn test_import_url_validation_rewrite_and_raw_canonical_identity() {
	mut fixture := ImportFixture{}
	mut host := fixture
	blob := '\u2003https://github.com/owner/repo/blob/main/directory/README.MD\u2003'
	assert github_raw_url(&blob, mut host) or { panic(err) } == 'https://raw.githubusercontent.com/owner/repo/main/directory/README.MD'
	raw := 'https://raw.githubusercontent.com/owner/repo/main/a.md?token=value#section'
	raw_result := github_raw_url(&raw, mut host) or { panic(err) }
	assert raw_result == raw
	for invalid in ['https://example.com/a.md', 'http://github.com/owner/repo/blob/main/a.md', 'https://github.com/owner/repo/tree/main/a.md', 'https://github.com/owner/repo/blob/main/a.txt', 'invalid'] {
		assert !is_supported_skill_url(&invalid, mut host)
	}
}

fn test_import_frontmatter_validation_and_unicode_markdown_description() {
	mut fixture := ImportFixture{}
	url := 'https://raw.githubusercontent.com/owner/repo/main/README.MD'
	content := '\u2003---\nmetadata\n---\nBody'
	mut host := fixture
	imported := parse_imported_skill(&content, &url, mut host) or { panic(err) }
	assert imported.name == 'frontmatter-name' && imported.body == '# Body'
	assert imported.disable_model_invocation
	plain := '\u2003\n---\n###\n## 中中中中中中中中中中中中中\nBody\u2003'
	assert derived_description_from_markdown(&plain, mut host) or { panic('description') } == '中'.repeat(12)
	markdown := '# Read Me\n\nBody'
	parsed := parse_imported_skill(&markdown, &url, mut host) or { panic(err) }
	assert parsed.name == 'readme' && parsed.description == 'Read Me' && !parsed.disable_model_invocation
	cr := '# Keep\rInside\nNext'
	assert derived_description_from_markdown(&cr, mut host) or { panic('description') } == 'Keep\rInside'
}

fn test_import_frontmatter_error_is_not_replaced_by_plain_markdown() {
	mut host := ImportFixture{metadata_failure: true}
	content := '---\nbad metadata'
	url := 'https://raw.githubusercontent.com/owner/repo/main/a.md'
	if _ := parse_imported_skill(&content, &url, mut host) { assert false }
	else { assert err.msg() == 'invalid imported metadata' }
}

fn test_import_404_retry_retains_token_only_for_no_follow_request() {
	counts := ImportCounts{}
	mut host := ImportFixture{counts: counts.clone(), environment: '\u2003secret-token\u2003', responses: [ImportScript{status: 404, bytes: 'Not Found'.bytes(), pending: 1}, ImportScript{status: 200, bytes: '# Imported\nBody'.bytes(), pending: 1}]}
	http := import_native(.state, &counts, []api.Handle{}, ImportScript{})
	mut task := fetch_imported_skill_from_url(http, 'https://github.com/owner/repo/blob/main/skill.md', mut host)
	mut result := settle_import(mut task, mut host)
	assert result.state == .ready
	value := result.take()
	assert value.name == 'skill' && value.description == 'Imported'
	{
		assert host.headers == ['', 'Bearer secret-token']
		assert host.policies == [SkillRedirectPolicy.follow_all, .no_follow]
		assert host.read_limits == [u64(4097), 4097]
	}
}

fn test_import_authenticated_redirect_does_not_read_body_or_retry_again() {
	mut host := ImportFixture{responses: [ImportScript{status: 404, bytes: 'Not Found'.bytes()}, ImportScript{status: 302, bytes: 'redirect body'.bytes()}]}
	counts := ImportCounts{}
	mut task := fetch_imported_skill_from_url_with_github_token(import_native(.state, &counts, []api.Handle{}, ImportScript{}), 'https://github.com/owner/repo/blob/main/a.md', 'secret', mut host)
	mut result := settle_import(mut task, mut host)
	assert result.state == .failed
	assert result.take_error().display.contains('unexpected redirect (302)')
	{ assert host.read_limits.len == 1; assert host.headers.len == 2 }
}

fn test_import_missing_token_and_non_404_errors_do_not_retry() {
	for status in [u16(404), 500] {
		counts := ImportCounts{}
		mut host := ImportFixture{environment: '\u2003', responses: [ImportScript{status: status, bytes: 'body'.bytes()}]}
		mut task := fetch_imported_skill_from_url(import_native(.state, &counts, []api.Handle{}, ImportScript{}), 'https://github.com/owner/repo/blob/main/a.md', mut host)
		mut result := settle_import(mut task, mut host)
		assert result.state == .failed
		message := result.take_error().display.clone()
		assert message.contains('GitHub returned ${status}')
		if status == 404 { assert message.contains('or it is private') }
		{ assert host.headers == [''] }
	}
}

fn test_import_read_limit_and_utf8_failure_have_distinct_context() {
	for invalid_utf8 in [false, true] {
		counts := ImportCounts{}
		bytes := if invalid_utf8 { [u8(0xff)] } else { 'x'.repeat(64).bytes() }
		mut host := ImportFixture{maximum: 32, responses: [ImportScript{bytes: bytes}]}
		mut task := fetch_imported_skill_from_url(import_native(.state, &counts, []api.Handle{}, ImportScript{}), 'https://github.com/owner/repo/blob/main/a.md', mut host)
		mut result := settle_import(mut task, mut host)
		assert result.state == .failed
		message := result.take_error().display.clone()
		assert message.contains(if invalid_utf8 { 'not valid UTF-8' } else { 'exceeds maximum size' })
		{ assert host.read_limits == [u64(33)] }
	}
}

fn test_import_error_body_truncation_respects_utf8_boundary_and_whitespace() {
	mut host := ImportFixture{}
	text := '\u2003' + 'x'.repeat(2047) + '中tail'
	body := text.bytes()
	truncated := truncated_response_body_for_error(&body, mut host)
	assert truncated == 'x'.repeat(2047) + '…'
	assert utf8.validate_str(truncated)
	empty := '\u2003\n'.bytes()
	assert github_fetch_error(500, &empty, mut host).display == 'GitHub returned 500 while fetching the skill'
}

fn test_import_pending_cancellation_releases_http_and_native_future() {
	counts := ImportCounts{}
	{
		mut host := ImportFixture{counts: counts.clone(), responses: [ImportScript{pending: 20}]}
		mut task := fetch_imported_skill_from_url(import_native(.state, &counts, []api.Handle{}, ImportScript{}), 'https://github.com/owner/repo/blob/main/a.md', mut host)
		assert task.poll(mut host).state == .pending
		drop_owned(task)
	}
	assert counts.created.load() == counts.released.load()
	assert counts.cancelled.load() == 1
}

struct WorktreeFixture {
	counts ImportCounts
mut:
	shared bool
	check ImportScript
	write ImportScript
	formatted int
	writes int
	written_path string
	written_content string
}
fn (mut fixture WorktreeFixture) project_skills_relative_path() string { return '.agents/skills'.to_owned() }
fn (mut fixture WorktreeFixture) skill_file_name() string { return 'SKILL.md'.to_owned() }
fn (mut fixture WorktreeFixture) skill_relative_path(value &string) !api.Handle {
	if value.contains('..') { return api.failure('invalid relative path') }
	return import_native(.state, &fixture.counts, []api.Handle{}, ImportScript{text: value.clone()})
}
fn (mut fixture WorktreeFixture) join_skill_relative_path(parent &api.Handle, child &api.Handle) api.Handle {
	a := unsafe { &ImportNative(voidptr(parent.id())) }
	b := unsafe { &ImportNative(voidptr(child.id())) }
	return import_native(.state, &fixture.counts, []api.Handle{}, ImportScript{text: '${a.script.text}/${b.script.text}'})
}
fn (mut fixture WorktreeFixture) absolutize_skill_path(worktree &api.Handle, relative &api.Handle) ImportedSkillPath {
	native := unsafe { &ImportNative(voidptr(relative.id())) }
	path := '/project/${native.script.text}'
	return ImportedSkillPath{display: path.clone(), native: import_native(.state, &fixture.counts, [worktree.clone()], ImportScript{text: path})}
}
fn (mut fixture WorktreeFixture) host_skill_path_is_dir(project api.Handle, absolute ImportedSkillPath) ?api.Job[SkillPathExistence] {
	if fixture.shared { drop_owned(project); drop_owned(absolute); return none }
	return api.job[SkillPathExistence](import_native(.future, &fixture.counts, [project, absolute.native], fixture.check.clone()), poll_import_existence)
}
fn (mut fixture WorktreeFixture) existing_skill_path_error(name &string, absolute &ImportedSkillPath, is_directory bool) api.Failure {
	return api.failure(if is_directory { 'skill ${*name} already exists at ${absolute.display}' } else { '${absolute.display} is not a skill directory' })
}
fn (mut fixture WorktreeFixture) format_skill_file(name &string, description &string, body &string, disable_model_invocation bool) !string {
	fixture.formatted++
	return '---\nname: ${*name}\ndescription: ${*description}\ndisable-model-invocation: ${disable_model_invocation}\n---\n${*body}'
}
fn (mut fixture WorktreeFixture) create_skill_entry(worktree api.Handle, relative api.Handle, is_directory bool, content []u8) api.Job[api.Unit] {
	assert !is_directory
	fixture.writes++
	native := unsafe { &ImportNative(voidptr(relative.id())) }
	fixture.written_path = native.script.text.clone()
	fixture.written_content = content.bytestr()
	return api.job[api.Unit](import_native(.future, &fixture.counts, [worktree, relative], fixture.write.clone()), poll_import_unit)
}
fn fixture_write_task(counts &ImportCounts, mut host WorktreeHost) WorktreeWriteTask {
	return write_skill_to_worktree(import_native(.project, counts, []api.Handle{}, ImportScript{}), import_native(.worktree, counts, []api.Handle{}, ImportScript{}), 'draft-pr', 'Push a draft PR', 'Body', true, mut host)
}
fn settle_write(mut task WorktreeWriteTask, mut host WorktreeHost) api.NativePoll[ImportedSkillPath] {
	for _ in 0 .. 20 {
		result := task.poll(mut host)
		if result.state != .pending { return result }
	}
	panic('scripted write did not settle')
}

fn test_import_worktree_write_creates_expected_file_and_preserves_native_path() {
	counts := ImportCounts{}
	mut host := WorktreeFixture{counts: counts.clone(), check: ImportScript{pending: 1}, write: ImportScript{pending: 1}}
	mut task := fixture_write_task(&counts, mut host)
	mut result := settle_write(mut task, mut host)
	assert result.state == .ready
	path := result.take()
	assert path.display == '/project/.agents/skills/draft-pr/SKILL.md'
	clone := path.clone()
	assert clone.native.id() == path.native.id()
	{
		assert host.writes == 1 && host.formatted == 1
		assert host.written_path == '.agents/skills/draft-pr/SKILL.md'
		assert host.written_content.contains('disable-model-invocation: true')
	}
}

fn test_import_worktree_existing_path_and_shared_project_prevent_write() {
	for scenario in 0 .. 3 {
		counts := ImportCounts{}
		mut host := WorktreeFixture{counts: counts.clone(), shared: scenario == 2, check: ImportScript{present: true, is_directory: scenario == 0}}
		mut task := fixture_write_task(&counts, mut host)
		mut result := settle_write(mut task, mut host)
		assert result.state == .failed
		message := result.take_error().display.clone()
		assert message.contains(match scenario { 0 { 'already exists' } 1 { 'not a skill directory' } else { 'shared with you' } })
		{ assert host.formatted == 0 && host.writes == 0 }
	}
}

fn test_import_worktree_check_and_write_failures_keep_distinct_native_context() {
	for check_failure in [true, false] {
		counts := ImportCounts{}
		mut host := WorktreeFixture{counts: counts.clone(), check: ImportScript{send_failure: check_failure}, write: ImportScript{send_failure: !check_failure}}
		mut task := fixture_write_task(&counts, mut host)
		mut result := settle_write(mut task, mut host)
		assert result.state == .failed
		failure := result.take_error()
		assert failure.display.starts_with(if check_failure { 'failed to check whether' } else { 'failed to write' })
		assert failure.debug.contains('native failure')
	}
}

fn test_import_completed_fetch_releases_every_native_owner() {
 counts:=ImportCounts{}
 {
  mut host:=ImportFixture{counts:counts.clone(),responses:[ImportScript{bytes:'# Completed\nBody'.bytes(),pending:1}]}
  mut task:=fetch_imported_skill_from_url(import_native(.state,&counts,[]api.Handle{},ImportScript{}),'https://github.com/owner/repo/blob/main/a.md',mut host)
  mut result:=settle_import(mut task,mut host)
  assert result.state==.ready
  imported:=result.take()
  assert imported.description=='Completed'
  drop_owned(task)
 }
 assert counts.created.load()==counts.released.load()
 assert counts.cancelled.load()==0
}
fn test_import_send_and_read_failures_keep_native_context() {
 for reading in [false,true] {
  counts:=ImportCounts{}
  mut host:=ImportFixture{counts:counts.clone(),responses:[ImportScript{send_failure:!reading,read_failure:reading}]}
  mut task:=fetch_imported_skill_from_url(import_native(.state,&counts,[]api.Handle{},ImportScript{}),'https://github.com/owner/repo/blob/main/a.md',mut host)
  mut result:=settle_import(mut task,mut host)
  assert result.state==.failed
  failure:=result.take_error()
  assert failure.display.starts_with(if reading {'failed to read response body'}else{'failed to fetch https://raw.githubusercontent.com/'})
  assert failure.debug.contains('native failure')
 }
}
fn test_import_second_404_stops_after_one_authenticated_retry() {
 counts:=ImportCounts{}
 mut host:=ImportFixture{counts:counts.clone(),responses:[ImportScript{status:404,bytes:'missing'.bytes()},ImportScript{status:404,bytes:'still missing'.bytes()}]}
 mut task:=fetch_imported_skill_from_url_with_github_token(import_native(.state,&counts,[]api.Handle{},ImportScript{}),'https://github.com/owner/repo/blob/main/a.md','token',mut host)
 mut result:=settle_import(mut task,mut host)
 assert result.state==.failed
 assert result.take_error().display.ends_with('still missing')
 assert host.headers==['','Bearer token']
}

fn test_import_worktree_native_owners_balance_on_success_and_early_errors() {
 for scenario in 0..3 {
  counts:=ImportCounts{}
  {
   mut host:=WorktreeFixture{counts:counts.clone(),shared:scenario==2}
   project:=import_native(.project,&counts,[]api.Handle{},ImportScript{})
   worktree:=import_native(.worktree,&counts,[]api.Handle{},ImportScript{})
   name:=if scenario==1 {'../invalid'.to_owned()}else{'draft-pr'.to_owned()}
   mut task:=write_skill_to_worktree(project,worktree,name,'Description','Body',false,mut host)
   mut result:=settle_write(mut task,mut host)
   if scenario==0 {
    assert result.state==.ready
    path:=result.take()
    assert path.display=='/project/.agents/skills/draft-pr/SKILL.md'
    drop_owned(path)
   } else {assert result.state==.failed}
   drop_owned(result)
   drop_owned(task)
  }
  assert counts.created.load()==counts.released.load()
 }
}
