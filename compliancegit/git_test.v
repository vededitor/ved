// vtest vflags: -ownership
module compliancegit

struct FixtureHost { output_text string exit_code int }
fn (host &FixtureHost) output(program &string, arguments &[]string) !CommandOutput {
	assert *program == 'git'
	assert arguments.len == 3
	return CommandOutput{success: host.exit_code == 0, exit_code: host.exit_code, stdout: host.output_text.clone(), stderr: 'failure'}
}
fn test_tags_and_semver_boundaries() {
	input := 'v0.172.1-pre'
	tag := parse_version_tag(&input) or { panic(err) }
	assert tag.channel == .preview
	assert tag.version().patch == 1
	assert tag.to_string() == input
	maximal := 'v18446744073709551615.2.3-alpha.1+build'
	max_tag := parse_version_tag(&maximal) or { panic(err) }
	assert max_tag.version().major == u64(18446744073709551615)
	assert max_tag.to_string() == maximal
	for bad in ['v01.2.3', 'v1.2', 'v1.2.3-01', 'v1.2.3+?', 'v18446744073709551616.1.1'] { if _ := parse_version_tag(&bad) { assert false } }
}
fn test_tag_sorting_and_previous_minor() {
	input := 'junk\nv0.172.9\nv0.170.0\nv0.172.0\nv0.173.1\nv0.171.4'
	list := (parse_version_tags(&input) or { panic(err) }).sorted()
	assert list.tags[0].to_string() == 'v0.170.0'
	target_text := 'v0.173.0'
	target := parse_version_tag(&target_text) or { panic(err) }
	previous := list.find_previous_minor_version(&target) or { panic('previous minor missing') }
	assert previous.to_string() == 'v0.172.0'
	assert list.tags.len == 5
}
fn test_build_metadata_order_and_rust_whitespace() {
	order := ['', '0', '00', '1', '01', '001', '2', '02', '002', '10', 'a', 'a.1', 'a.2']
	for index in 1 .. order.len { assert build_cmp(&order[index - 1], &order[index]) < 0 }
	text := '\u0085\u3000commit\u00a0'
	assert rust_trim(&text) == 'commit'
	lines := 'one\r\ntwo\rthree\n'
	assert rust_lines(&lines) == ['one', 'two\rthree']
	line := 'abcdef123456|field-delimiter|A|field-delimiter|e|field-delimiter|title'
	body := 'Co-authored-by: Alice\rSurname <a@example.com>'
	commit := parse_commit(&line, &body) or { panic(err) }
	assert (commit.co_authors() or { panic('missing coauthor') })[0].name == 'Alice\rSurname'
}
fn test_commit_fields_pr_and_coauthors() {
	line := 'abcdef123456|field-delimiter|Alice|field-delimiter|alice@example.com|field-delimiter|Fix (#12), then (#34)'
	body := 'Description\nCo-authored-by: Bob Smith <bob@example.com>\nCo-authored-by: Eve <eve@example.com>'
	commit := parse_commit(&line, &body) or { panic(err) }
	assert commit.pr_number() or { 0 } == 34
	assert *commit.sha().short() == 'abcdef12'
	assert commit.author().name == 'Alice'
	authors := commit.co_authors() or { panic('missing authors') }
	assert authors.len == 2
	assert authors[0].name == 'Bob Smith'
	assert authors[1].email == 'eve@example.com'
	assert *commit.title() == 'Fix (#12), then (#34)'
}
fn test_automated_changes_and_borrowed_actor() {
	for title in ['Bump to 0.230.2 for @cole-miller', 'v0.233.x stable for @cole-miller', 'v0.234.x preview for @cole-miller'] {
		line := 'abc|field-delimiter|Bot|field-delimiter|bot@example.com|field-delimiter|${title}'
		empty := ''
		commit := parse_commit(&line, &empty) or { panic(err) }
		change := commit.detect_automated_change() or { panic('missing automated change') }
		assert *change.actor == 'cole-miller'
		assert change.kind.expected_loc() == if title.starts_with('Bump') { u64(2) } else { u64(1) }
	}
	for title in ['Bump to 0.230.2 for @x extra', 'Fix for @bob', 'v0.233.x stable for @-bad'] {
		line := 'abc|field-delimiter|A|field-delimiter|e|field-delimiter|${title}'
		empty := ''
		commit := parse_commit(&line, &empty) or { panic(err) }
		assert commit.detect_automated_change() == none
	}
}
fn test_command_run_and_list_ownership() {
	host := FixtureHost{output_text: 'v0.1.0\nv0.2.0\n'}
	result := run(GetVersionTags{}, &host) or { panic(err) }
	match result { VersionTagList { assert result.tags.len == 2 } else { assert false } }
	failing := FixtureHost{exit_code: 17}
	if _ := run(GetVersionTags{}, &failing) { assert false } else { assert err.msg().contains('exit code 17') }
	input := 'abc|field-delimiter|Alice|field-delimiter|a@b|field-delimiter|Title|body-delimiter|Body|commit-delimiter|def|field-delimiter|Bob|field-delimiter|b@c|field-delimiter|Second|body-delimiter||commit-delimiter|'
	list := parse_commit_list(&input) or { panic(err) }
	assert list.range() or { '' } == 'def..abc'
	commits := list.into_iter()
	assert commits.len == 2
	assert commits[0].body == 'Body'
}
