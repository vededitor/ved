// vtest vflags: -ownership
module gitcommit

import sync.arc

fn test_raw_diff_borrows_both_sides_and_reports_errors_lazily() {
	input := ':100644 160000 1111 2222 T\x00module\x00:000000 100644 0000 3333 A\x00new\x00'
	mut iter := parse_git_diff_raw(&input)
	mut first := iter.next() or { panic('missing first') }
	entry := first.take_entry() or { panic('entry failed') }
	assert *entry.path() == 'module' && entry.status == .type_changed
	mut old_object := entry.old_object() or { panic('missing old') }
	mut new_object := entry.new_object() or { panic('missing new') }
	assert old_object.kind == .blob && *old_object.oid() == '1111'
	assert new_object.kind == .gitlink && *new_object.oid() == '2222'
	old_object.drop()
	new_object.drop()
	mut second := iter.next() or { panic('missing second') }
	added := second.take_entry() or { panic('entry failed') }
	assert added.old_object() == none && added.status == .added
	assert iter.next() == none
	malformed := ':100644\x00file\x00:100644 100644 1 2 R\x00next\x00'
	mut errors := parse_git_diff_raw(&malformed)
	assert (errors.next() or { panic('missing error') }).error_message == ?string('raw diff is missing the new mode')
	assert (errors.next() or { panic('missing second error') }).error_message == ?string('unsupported raw diff status R')
	assert errors.next() == none
}

fn test_tag_names_peel_filter_and_preserve_order() {
	sha := Oid('1111111111111111111111111111111111111111')
	other := '2222222222222222222222222222222222222222'
	output := '${sha}\x00\x00v1\n${other}\x00${sha}\x00v2\n${other}\x00\x00ignored\ninvalid\x00\x00bad\n'
	wanted := [sha]
	tags := parse_tag_names(&output,&wanted)
	assert tags.len == 1
	assert tags[string(sha)] == ['v1','v2']
}

fn test_git_message_arguments_escaping_and_windows_chunks() {
	git := GitBinary{windows:true,run: fn (args &[]string) !CommandOutput {
		assert (*args)[0] == 'show' && (*args)[1] == '-s' && (*args)[2] == '--format=%B<MARKER>'
		assert args.len <= 700
		return CommandOutput{success:true,stdout:'  <first>\n<MARKER>\n'.repeat(args.len-3).bytes()}
	}}
	mut shas := []Oid{}
	for index in 0..698 { shas << Oid('${index:040x}') }
	messages := get_messages(&git,&shas) or { panic(err) }
	assert messages.len == 698
	assert messages[string(shas[0])] == '&lt;first&gt;'
	assert messages[string(shas[697])] == '&lt;first&gt;'
	empty := []Oid{}
	missing := GitBinary{}
	assert (get_messages(&missing,&empty) or { panic(err) }).len == 0
	assert (get_tag_names(&missing,&empty) or { panic(err) }).len == 0
}

fn test_lossy_utf8_and_plain_message_ownership() {
	bytes := [u8(0xe2),0x82,`x`,0xff]
	assert lossy_utf8(&bytes) == '�x�'
	message := parse_message('sha'.to_owned(),'hello'.to_owned(),none,none)
	assert *message.message.get() == 'hello'
	assert message.permalink() == none && message.remote() == none && message.pull_request() == none
}

fn test_git_message_unicode_trim_and_debug_errors() {
	git := GitBinary{run:fn (args &[]string) !CommandOutput {
		return CommandOutput{success:true,stdout:'\u00a0<first>\u2003<MARKER>\u3000'.bytes()}
	}}
	shas := [Oid('1111111111111111111111111111111111111111')]
	messages := get_messages(&git,&shas) or { panic(err) }
	assert messages[string(shas[0])] == '&lt;first&gt;'
	failing := GitBinary{run:fn (args &[]string) !CommandOutput {
		return CommandOutput{success:false,stderr:'bad\n"x"'.bytes()}
	}}
	expected_debug := '"bad\\n\\"x\\""'
	if _ := get_messages(&failing,&shas) {
		assert false
	} else {
		assert err.msg() == "'git show' failed with error ${expected_debug}"
	}
	if _ := get_tag_names(&failing,&shas) {
		assert false
	} else {
		assert err.msg() == "'git for-each-ref' failed with error ${expected_debug}"
	}
	control := '\x00\t\r\\\u0301\u00a0'
	assert rust_debug_string(&control) == '"\\0\\t\\r\\\\\\u{301}\\u{a0}"'
}

fn test_oid_matches_pinned_sibling_sha1_and_sha256_contract() {
	short := 'AbC'
	canonical := 'abc' + '0'.repeat(37)
	assert string(parse_oid(&short) or { panic(err) }) == canonical
	full := 'ABCDEF01'.repeat(8)
	assert string(parse_oid(&full) or { panic(err) }) == full.to_lower()
	for invalid in ['', '1'.repeat(41), '1'.repeat(63), 'x'] {
		if _ := parse_oid(&invalid) { assert false }
	}
	wanted := [Oid(canonical.clone())]
	output := 'AbC\x00\x00short-tag\n'
	tags := parse_tag_names(&output,&wanted)
	assert tags[canonical] == ['short-tag']
}

fn consume_diff_iterator(iter RawDiffIterator) {}

fn test_diff_snapshot_retention_and_final_release() {
	input := ':100644 100644 1111 2222 M\x00path\x00'
	mut iter := parse_git_diff_raw(&input)
	weak := iter.content.downgrade()
	assert iter.content.strong_count() == 1
	mut item := iter.next() or { panic('missing item') }
	mut entry := item.take_entry() or { panic('missing entry') }
	assert entry.backing.strong_count() == 2
	mut object := entry.old_object() or { panic('missing object') }
	mut copy := object.clone()
	assert copy.backing.strong_count() == 4
	for _ in 0..20 { assert *entry.path() == 'path' && *object.oid() == '1111' }
	consume_diff_iterator(iter)
	entry.drop()
	assert object.backing.strong_count() == 2
	object.drop()
	assert *copy.oid() == '1111' && copy.backing.strong_count() == 1
	copy.drop()
	assert weak.upgrade() == none
}

fn test_provider_enrichment_retains_shared_handles_and_clone() {
	registry := arc.new(GitHostingProviderRegistry{parse_remote:fn (url &string) ?GitRemote {
		if *url != 'remote' { return none }
		return GitRemote{
			owner:'owner'.to_owned(),repo:'repository'.to_owned()
			host:arc.new(HostingProvider{
				extract_pull_request:fn (owner &string,repo &string,message &string) ?PullRequest {
					assert *owner == 'owner' && *repo == 'repository' && *message == 'change #42'
					return PullRequest{number:42,url:'https://example/pull/42'.to_owned()}
				}
				build_commit_permalink:fn (owner &string,repo &string,sha &string) string { return 'https://example/${*owner}/${*repo}/commit/${*sha}' }
			})
		}
	}})
	url := 'remote'
	parsed := parse_message('abc'.to_owned(),'change #42'.to_owned(),&url,registry)
	permalink := parsed.permalink() or { panic('missing permalink') }
	pull_request := parsed.pull_request() or { panic('missing PR') }
	assert permalink == 'https://example/owner/repository/commit/abc'
	assert pull_request.number == 42
	copy := parsed.clone()
	assert *copy.message.get() == 'change #42'
	assert *parsed.message.get() == 'change #42'
	remote := copy.remote() or { panic('missing cloned remote') }
	assert remote.owner == 'owner' && remote.repo == 'repository'
}
