module gitblame

fn mock_repo_path(value &string) !RepoPath {
	if value.starts_with('/') { return error('absolute path') }
	return RepoPath{value: value.clone()}
}
struct MockTime { mut: calls []string }
fn (mut host MockTime) parse_offset_hour_minute(value &string) !int {
	host.calls << 'offset'
	if *value != '+0100' { return error('invalid offset') }
	return 3600
}
fn (mut host MockTime) from_unix_timestamp(seconds i64) !OffsetDateTime {
	host.calls << 'timestamp'
	if seconds == max_i64 { return error('timestamp range') }
	return OffsetDateTime{unix_seconds: seconds}
}
fn (mut host MockTime) to_offset(value OffsetDateTime, seconds int) OffsetDateTime {
	host.calls << 'convert'
	return OffsetDateTime{unix_seconds: value.unix_seconds, offset_seconds: seconds}
}
fn (mut host MockTime) now_utc() OffsetDateTime {
	host.calls << 'now'
	return OffsetDateTime{unix_seconds: 1234}
}
fn test_revision_targets_and_previous_borrow() {
	hex := 'abc'
	sha := parse_oid(&hex) or { panic(err) }
	entry := BlameEntry{sha: sha, filename: 'src/file', previous: OptionalText{present: true, text: 'def old name'}}
	assert entry.revision_target(sha, mock_repo_path) == none
	target := entry.revision_target(none, mock_repo_path) or { panic('target') }
	assert target.sha == sha && target.path.value == 'src/file'
	previous := entry.previous_revision_target(mock_repo_path) or { panic('previous') }
	assert previous.path.value == 'old name'
	view := entry.previous_sha_and_filename() or { panic('view') }
	assert *view.filename == 'old name' && entry.previous.text == 'def old name'
	zero := BlameEntry{}
	assert zero.revision_target(none, mock_repo_path) == none
	absolute := BlameEntry{sha: sha, filename: '/bad', previous: OptionalText{present: true, text: 'def /bad'}}
	assert absolute.revision_target(none, mock_repo_path) == none
	assert absolute.previous_revision_target(mock_repo_path) == none
	bad := BlameEntry{previous: OptionalText{present: true, text: 'no-space'}}
	assert bad.previous_sha_and_filename() == none
}
fn test_author_time_offset_order_errors_and_fallback() {
	mut host := MockTime{}
	entry := BlameEntry{author_time: i64(1709741400), author_tz: '+0100'}
	stamp := entry.author_offset_date_time(mut host) or { panic(err) }
	assert stamp == OffsetDateTime{1709741400, 3600}
	assert host.calls == ['offset','timestamp','convert']
	mut missing := MockTime{}
	no_zone := BlameEntry{author_time: i64(1)}
	assert (no_zone.author_offset_date_time(mut missing) or { panic(err) }).unix_seconds == 1234
	assert missing.calls == ['now']
	mut invalid := MockTime{}
	bad := BlameEntry{author_time: i64(1), author_tz: 'bad'}
	bad.author_offset_date_time(mut invalid) or { assert err.msg() == 'invalid offset'; assert invalid.calls == ['offset']; return }
	assert false
}
fn test_author_timestamp_validation_after_offset() {
	mut host := MockTime{}
	entry := BlameEntry{author_time: max_i64, author_tz: '+0100'}
	entry.author_offset_date_time(mut host) or {
		assert err.msg() == 'timestamp range' && host.calls == ['offset','timestamp']
		return
	}
	assert false
}
