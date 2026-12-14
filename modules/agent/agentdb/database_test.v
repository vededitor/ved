// vtest vflags: -ownership -gc none
module agentdb

import json2
import modules.llm.languagemodelcore as modelcore
import modules.llm.providers.openaiclient as wire
import sync.arc

__global (
	fixture_locks               int
	fixture_connection_releases int
	fixture_executor_releases   int
	fixture_task_releases       int
	fixture_statement_releases  int
)

fn release_connection(_ u64) { fixture_connection_releases++ }

fn release_executor(_ u64) { fixture_executor_releases++ }

fn release_task(_ u64) { fixture_task_releases++ }

fn release_statement(_ u64) { fixture_statement_releases++ }

fn release_lock(_ u64) { fixture_locks-- }

struct SavedRow {
mut:
	id           string
	parent       ?string
	folders      ?string
	folder_order ?string
	title        string
	updated      string
	created      ?string
	kind         string
	data         []u8
}

struct FixtureWire {
	version  string
	title    string
	temp_dir ?string
}

struct FixtureHost {
mut:
	events              []string
	warnings            []string
	rows                []SavedRow
	queries             map[u64]string
	next_statement      u64
	next_task           u64
	pending             []DatabaseWork
	cached              []arc.Arc[NativeTask]
	stateless_mode      bool
	test_name           ?string
	prepare_failure     string
	execute_failure     string
	query_failure       string
	encode_failure      bool
	compress_failure    bool
	decode_failure      bool
	decompress_failure  bool
	utf8_failure        bool
	remove_failures     []string
	missing_directories []string
	user_ids            int
	bound               string
	column_value        string
	column_next         int
	legacy_messages     []LegacyMessage
	legacy_usage        []TokenUsage
}

fn fixture_json(raw string) JsonValue { return wire.json_value(&raw) or { panic(err) } }

fn fixture_thread(title string, temp ?string) DbThread {
	return DbThread{ title: modelcore.shared_string(title), updated_at: DateTime{ seconds: 10 }, sandboxed_terminal_temp_dir: temp }
}

fn fixture_executor() arc.Arc[NativeExecutor] { return native_executor(7, release_executor) }

fn fixture_connection() arc.Arc[NativeConnection] {
	return native_connection(9, release_connection)
}

fn (mut fixture FixtureHost) encode_shared_thread(saved &SharedThread) ![]u8 {
	fixture.events << 'encode_shared'
	if fixture.encode_failure { return error('encode failed') }
	return json2.encode(FixtureWire{ version: saved.version.clone(), title: saved.title.str() }).bytes()
}

fn (mut fixture FixtureHost) decode_shared_thread(data &[]u8) !SharedThread {
	fixture.events << 'decode_shared'
	if fixture.decode_failure { return error('decode failed') }
	decoded := json2.decode[FixtureWire](data.bytestr())!
	return SharedThread{ title: modelcore.shared_string(decoded.title), version: decoded.version }
}

fn (mut fixture FixtureHost) encode_db_thread(saved &DbThread, version &string) ![]u8 {
	fixture.events << 'encode_db'
	assert fixture_locks == 0
	assert *version == db_thread_version
	if fixture.encode_failure { return error('encode failed') }
	return json2.encode(FixtureWire{ version: version.clone(), title: saved.title.str(), temp_dir: if path := saved.sandboxed_terminal_temp_dir {
		path.clone()
	} else {
		none
	} }).bytes()
}

fn (mut fixture FixtureHost) decode_db_thread(data &[]u8) !DbThread {
	fixture.events << 'decode_db'
	if fixture.decode_failure { return error('decode failed') }
	decoded := json2.decode[FixtureWire](data.bytestr())!
	return fixture_thread(decoded.title, decoded.temp_dir)
}

fn (mut fixture FixtureHost) decode_legacy_thread(data &[]u8) !LegacyThread {
	fixture.events << 'decode_legacy'
	_ = data
	return LegacyThread{ summary: modelcore.shared_string('legacy'), messages: fixture.legacy_messages.clone(), request_token_usage: fixture.legacy_usage.clone() }
}

fn (mut fixture FixtureHost) compress(data []u8, level int) ![]u8 {
	fixture.events << 'compress'
	assert fixture_locks == 0
	assert level == 3
	if fixture.compress_failure { return error('compress failed') }
	mut result := ['Z'.bytes()[0]]
	result << data
	return result
}

fn (mut fixture FixtureHost) decompress(data &[]u8) ![]u8 {
	fixture.events << 'decompress'
	if fixture.decompress_failure { return error('decompress failed') }
	if data.len == 0 || (*data)[0] != u8(`Z`) { return error('bad compressed data') }
	return (*data)[1..].clone()
}

fn (mut fixture FixtureHost) utf8_string(data &[]u8) !string {
	if fixture.utf8_failure { return error('invalid UTF-8') }
	return data.bytestr()
}

fn (mut fixture FixtureHost) messages_to_markdown(messages &[]arc.Arc[DbMessage]) string {
	return 'messages:${messages.len}'
}

fn (mut fixture FixtureHost) new_user_message_id() string {
	fixture.user_ids++
	return 'user-${fixture.user_ids}'
}

fn (mut fixture FixtureHost) global_database_tasks() []arc.Arc[NativeTask] {
	mut result := []arc.Arc[NativeTask]{}
	for i in 0 .. fixture.cached.len { result << fixture.cached[i].clone() }
	return result
}

fn (mut fixture FixtureHost) set_global_database_task(task arc.Arc[NativeTask]) {
	fixture.cached << task
}

fn (mut fixture FixtureHost) background_executor() arc.Arc[NativeExecutor] {
	return fixture_executor()
}

fn (mut fixture FixtureHost) spawn_database_work(executor &arc.Arc[NativeExecutor], work DatabaseWork) arc.Arc[NativeTask] {
	assert executor.get().id == 7
	fixture.events << 'spawn:${work.kind}'
	fixture.pending << work
	fixture.next_task++
	return native_task(fixture.next_task, release_task)
}

fn (mut fixture FixtureHost) stateless() bool { return fixture.stateless_mode }

fn (mut fixture FixtureHost) test_support_name() ?string {
	return if name := fixture.test_name { name.clone() } else { none }
}

fn (mut fixture FixtureHost) data_directory() string { return '/data' }

fn (mut fixture FixtureHost) join_path(root &string, child &string) string {
	return '${*root}/${*child}'
}

fn (mut fixture FixtureHost) create_directory_all(path &string) ! {
	fixture.events << 'mkdir:${*path}'
}

fn (mut fixture FixtureHost) open_memory(name &string) !arc.Arc[NativeConnection] {
	fixture.events << 'memory:${*name}'
	return fixture_connection()
}

fn (mut fixture FixtureHost) open_file(path &string) !arc.Arc[NativeConnection] {
	fixture.events << 'file:${*path}'
	return fixture_connection()
}

fn (mut fixture FixtureHost) lock_connection(connection &arc.Arc[NativeConnection]) !ConnectionGuard {
	assert connection.get().id == 9
	assert fixture_locks == 0
	fixture_locks++
	fixture.events << 'lock'
	return connection_guard(9, release_lock)
}

fn (mut fixture FixtureHost) prepare(connection &arc.Arc[NativeConnection], query_text &string) !Statement {
	assert connection.get().id == 9
	fixture.events << 'prepare:${*query_text}'
	if *query_text == fixture.prepare_failure { return error('prepare failed') }
	fixture.next_statement++
	fixture.queries[fixture.next_statement] = query_text.clone()
	return statement(fixture.next_statement, release_statement)
}

fn sql_text(value &SqlValue) string {
	if value is string { return value.clone() }
	panic('expected SQL text')
}

fn sql_optional(value &SqlValue) ?string {
	if value is string { return value.clone() }
	return none
}

fn sql_bytes(value &SqlValue) []u8 {
	if value is []u8 { return value.clone() }
	panic('expected SQL blob')
}

fn (mut fixture FixtureHost) execute(query &Statement, parameters []SqlValue) ! {
	query_text := fixture.queries[query.id]
	fixture.events << 'execute:${query_text}'
	if query_text == fixture.execute_failure { return error('execute failed') }
	if query_text == insert_thread_sql {
		assert fixture_locks == 1
		assert parameters.len == 9
		id := sql_text(&parameters[0])
		mut row := SavedRow{ id: id.clone(), parent: sql_optional(&parameters[1]), folders: sql_optional(&parameters[2]), folder_order: sql_optional(&parameters[3]), title: sql_text(&parameters[4]), updated: sql_text(&parameters[5]), kind: sql_text(&parameters[6]), data: sql_bytes(&parameters[7]), created: sql_optional(&parameters[8]) }
		for i in 0 .. fixture.rows.len {
			if fixture.rows[i].id == id {
				row.created = if created := fixture.rows[i].created {
					created.clone()
				} else {
					none
				}
				fixture.rows[i] = row
				return
			}
		}
		fixture.rows << row
	} else if query_text == delete_thread_sql {
		assert fixture_locks == 1
		id := sql_text(&parameters[0])
		for i in 0 .. fixture.rows.len {
			if fixture.rows[i].id == id {
				fixture.rows.delete(i)
				break
			}
		}
	} else if query_text == delete_all_sql {
		assert fixture_locks == 1
		fixture.rows = []SavedRow{}
	}
}

fn (mut fixture FixtureHost) query_metadata(query &Statement) ![]MetadataRow {
	assert fixture_locks == 1
	assert fixture.queries[query.id] == list_threads_query
	if fixture.query_failure == list_threads_query { return error('query failed') }
	mut result := []MetadataRow{}
	for i in 0 .. fixture.rows.len {
		row := &fixture.rows[i]
		result << MetadataRow{ id: row.id.clone(), parent_id: if parent := row.parent {
			parent.clone()
		} else {
			none
		}, folder_paths: if paths := row.folders { paths.clone() } else { none }, folder_paths_order: if order := row.folder_order {
			order.clone()
		} else {
			none
		}, summary: row.title.clone(), updated_at: row.updated.clone(), created_at: if created := row.created {
			created.clone()
		} else {
			none
		} }
	}
	return result
}

fn (mut fixture FixtureHost) query_blobs(query &Statement, parameters []SqlValue) ![]BlobRow {
	assert fixture_locks == 1
	query_text := fixture.queries[query.id]
	if fixture.query_failure == query_text { return error('query failed') }
	mut result := []BlobRow{}
	id := if parameters.len > 0 { sql_text(&parameters[0]) } else { ''.to_owned() }
	for i in 0 .. fixture.rows.len {
		row := &fixture.rows[i]
		if query_text == all_blobs_sql || row.id == id {
			result << BlobRow{ data_type: row.kind.clone(), data: row.data.clone() }
		}
	}
	return result
}

fn (mut fixture FixtureHost) query_ids(query &Statement, parent string) ![]string {
	assert fixture_locks == 1
	assert fixture.queries[query.id] == select_children_sql
	if fixture.query_failure == select_children_sql { return error('children query failed') }
	mut result := []string{}
	for i in 0 .. fixture.rows.len {
		row := &fixture.rows[i]
		if p := row.parent {
			if p == parent { result << row.id.clone() }
		}
	}
	return result
}

fn (mut fixture FixtureHost) bind_text(query &Statement, start_index int, value &string) !int {
	_ = query
	fixture.bound = value.clone()
	return start_index + 1
}

fn (mut fixture FixtureHost) column_text(query &Statement, start_index int) !(string, int) {
	_ = query
	_ = start_index
	return fixture.column_value.clone(), fixture.column_next
}

fn (mut fixture FixtureHost) serialize_paths(paths &PathList) SerializedPathList {
	return SerializedPathList{ paths: paths.paths.join('\n'), order: 'original-order' }
}

fn (mut fixture FixtureHost) deserialize_paths(paths string, order string) PathList {
	fixture.events << 'paths-order:${order}'
	return PathList{ paths: paths.split('\n') }
}

fn (mut fixture FixtureHost) datetime_to_rfc3339(value DateTime) string {
	return value.seconds.str()
}

fn (mut fixture FixtureHost) datetime_from_rfc3339(value &string) !DateTime {
	if *value == 'invalid' { return error('invalid timestamp') }
	return DateTime{ seconds: value.i64() }
}

fn (mut fixture FixtureHost) remove_directory_all(path &string) !RemoveDirectoryResult {
	assert fixture_locks == 0
	fixture.events << 'remove:${*path}'
	if *path in fixture.remove_failures { return error('permission denied') }
	return if *path in fixture.missing_directories { .not_found } else { .removed }
}

fn (mut fixture FixtureHost) warn(message string) { fixture.warnings << message }

fn (mut fixture FixtureHost) run_next() !WorkResult {
	work := fixture.pending.pop_left()
	return run_database_work(work, mut fixture)!
}

fn (mut fixture FixtureHost) add_row(id string, parent ?string, path ?string, kind string) {
	data := json2.encode(FixtureWire{ version: db_thread_version, title: id.clone(), temp_dir: path }).bytes()
	mut blob := []u8{}
	if kind == 'zstd' { blob << u8(`Z`) }
	blob << data
	fixture.rows << SavedRow{ id: id, parent: parent, title: 'summary', updated: '15', kind: kind, data: blob }
}

fn thread_model_json(saved &DbThread) string {
	if model := saved.model { return model.to_json() }
	return ''
}

fn test_shared_metadata_and_default_reset_preserve_arc_identity() {
	message := arc.new(DbMessage{ role: .user, user_id: 'first' })
	snapshot := arc.new(ProjectSnapshot{})
	saved := DbThread{ title: modelcore.shared_string('title'), messages: [message.clone()], updated_at: DateTime{ seconds: 12 }, model: fixture_json('{"provider":"provider","model":"model"}'), profile: 'private', thinking_enabled: true, initial_project_snapshot: [snapshot.clone()], sandboxed_terminal_temp_dir: '/tmp/private' }
	shared := shared_thread_from_db(&saved)
	assert shared.version == shared_thread_version
	assert shared.messages[0].get() == message.get()
	assert saved.title.strong_count() == 2
	cloned := shared.clone()
	assert cloned.messages[0].get() == message.get()
	public := shared.to_db_thread()
	assert public.title.str() == '🔗 title'
	assert public.messages[0].get() == message.get()
	assert public.model != none
	assert thread_model_json(&public) == '{"model":"model","provider":"provider"}'
	assert saved.title.strong_count() == 2
	assert public.profile == none
	assert !public.thinking_enabled
	assert public.initial_project_snapshot.len == 0
	assert public.sandboxed_terminal_temp_dir == none
	assert public.request_token_usage.len == 0
	meta := DbThreadMetadata{ id: 's', parent_session_id: 'p', title: modelcore.shared_string('session'), updated_at: DateTime{ seconds: 20 }, folder_paths: PathList{ paths: [
		'/a',
		'/b',
	] } }
	info := session_info_from_metadata(&meta)
	assert info.session_id == 's'
	assert (info.work_dirs or { panic('missing directories') }).paths == ['/a', '/b']
	assert (info.title or { panic('missing title') }).str() == 'session'
	assert (info.updated_at or { panic('missing update') }).seconds == 20
	assert info.created_at == none && info.meta == none
}

fn test_legacy_migration_preserves_segments_context_tool_order_and_token_indices() {
	mut host := FixtureHost{}
	title_owner := modelcore.shared_string('legacy')
	summary_owner := modelcore.shared_string('details')
	snapshot_owner := arc.new(ProjectSnapshot{ data: fixture_json('{"snapshot":true}') })
	legacy := LegacyThread{
		summary:                  title_owner.clone()
		summary_state:            .generated
		detailed_summary:         [summary_owner.clone()]
		initial_project_snapshot: [snapshot_owner.clone()]
		model:                    fixture_json('{"model":"old"}')
		messages:                 [
			LegacyMessage{ role: .assistant, segments: [LegacySegment{ kind: .text, text: 'before user' }] },
			LegacyMessage{ role: .system, context: 'skip' },
			LegacyMessage{ role: .user, segments: [
				LegacySegment{ kind: .thinking, text: 'visible' },
				LegacySegment{ kind: .redacted_thinking, data: 'omit' },
			], context: 'unused' },
			LegacyMessage{ role: .assistant, segments: [
				LegacySegment{ kind: .text, text: 'answer' },
				LegacySegment{ kind: .thinking, text: 'thought', signature: 'sig' },
				LegacySegment{ kind: .redacted_thinking, data: 'secret' },
			], tool_uses: [
				LegacyToolUse{ id: 'a', name: 'first', input: fixture_json('{"x":1}') },
				LegacyToolUse{ id: 'b', name: 'second' },
			], tool_results: [
				LegacyToolResult{ tool_use_id: 'a', content: fixture_json('"old"') },
				LegacyToolResult{ tool_use_id: 'b', content: fixture_json('"middle"') },
				LegacyToolResult{ tool_use_id: 'a', is_error: true, content: fixture_json('"replace"'), output: fixture_json('{"ok":false}') },
				LegacyToolResult{ tool_use_id: 'unmatched' },
			] },
			LegacyMessage{ role: .assistant },
			LegacyMessage{ role: .user, segments: [LegacySegment{ kind: .redacted_thinking }], context: 'fallback' },
			LegacyMessage{ role: .assistant },
		]
		request_token_usage:      [TokenUsage{ input_tokens: 1 }, TokenUsage{ input_tokens: 2 },
			TokenUsage{ input_tokens: 3 }, TokenUsage{ input_tokens: 4 }, TokenUsage{ input_tokens: 5 },
			TokenUsage{ input_tokens: 6 }]
		profile:                  'profile'
	}
	upgraded := upgrade_from_agent_1(legacy, mut host)!
	assert upgraded.title.str() == 'legacy'
	assert title_owner.strong_count() == 2
	assert summary_owner.strong_count() == 2
	assert upgraded.initial_project_snapshot[0].get() == snapshot_owner.get()
	assert snapshot_owner.strong_count() == 2
	assert thread_model_json(&upgraded) == '{"model":"old"}'
	assert upgraded.messages.len == 6
	assert upgraded.messages[1].get().content[0].text == 'visible'
	assert upgraded.messages[1].get().user_id == 'user-1'
	assistant := upgraded.messages[2].get()
	assert assistant.content.len == 5
	assert assistant.content[1].kind == .thinking
	assert assistant.content[1].signature or { '' } == 'sig'
	assert assistant.content[2].data == 'secret'
	assert assistant.content[3].raw_input == '{"x":1}'
	assert assistant.content[3].is_input_complete
	assert assistant.content[3].thought_signature == none
	assert assistant.tool_results.len == 3
	assert assistant.tool_results[0].tool_use_id == 'a'
	assert assistant.tool_results[0].tool_name == 'unknown'
	assert assistant.tool_results[0].is_error
	assert assistant.tool_results[0].content[0].to_json() == '"replace"'
	assert assistant.tool_results[1].tool_name == 'second'
	assert assistant.tool_results[2].tool_name == 'unknown'
	assert assistant.reasoning_details == none
	assert upgraded.request_token_usage.len == 1
	assert upgraded.request_token_usage['user-1'].input_tokens == 5
	assert upgraded.messages[4].get().content[0].text == 'fallback'
	assert upgraded.detailed_summary[0].str() == 'details'
	assert upgraded.profile or { '' } == 'profile'
	assert upgraded.sandbox_grants.write_paths.len == 0
	assert !upgraded.sandbox_grants.network_any_host
}

fn test_legacy_unfinished_summary_and_empty_user_remain_empty() {
	mut host := FixtureHost{}
	for state in [SummaryState.not_generated, SummaryState.generating] {
		legacy := LegacyThread{ summary: modelcore.shared_string('legacy'), summary_state: state, messages: [
			LegacyMessage{ role: .user },
			LegacyMessage{ role: .assistant },
		], request_token_usage: []TokenUsage{} }
		result := upgrade_from_agent_1(legacy, mut host)!
		assert result.detailed_summary.len == 0
		assert result.messages[0].get().content.len == 0
		assert result.request_token_usage.len == 0
	}
}

fn test_codecs_version_dispatch_compression_and_markdown() {
	mut host := FixtureHost{}
	saved := fixture_thread('current', none)
	shared := shared_thread_from_db(&saved)
	bytes := shared.to_bytes(mut host)!
	decoded := shared_thread_from_bytes(&bytes, mut host)!
	assert decoded.title.str() == 'current'
	assert host.events == ['encode_shared', 'compress', 'decompress', 'decode_shared']
	assert saved.to_markdown(mut host) == 'messages:0'
	current := '{"version":"0.3.0","title":"now"}'.bytes()
	assert thread_from_json(&current, mut host)!.title.str() == 'now'
	for raw in ['{"version":"0.2.0"}', '{"version":"future"}', '{"version":1}', '{}', '[]'] {
		data := raw.bytes()
		assert thread_from_json(&data, mut host)!.title.str() == 'legacy'
	}
	bad := '{'.bytes()
	thread_from_json(&bad, mut host) or {
		assert err.msg().len > 0
		return
	}
	assert false
}

fn test_codec_errors_propagate_and_unknown_data_type_is_rejected() {
	mut host := FixtureHost{ compress_failure: true }
	db_value := fixture_thread('x', none)
	saved := shared_thread_from_db(&db_value)
	saved.to_bytes(mut host) or { assert err.msg() == 'compress failed' }
	host.compress_failure = false
	host.decompress_failure = true
	deserialize_thread(.zstd, []u8{}, mut host) or { assert err.msg() == 'decompress failed' }
	host.decompress_failure = false
	host.utf8_failure = true
	deserialize_thread(.json, '{}'.bytes(), mut host) or { assert err.msg() == 'invalid UTF-8' }
	query := statement(0, release_statement)
	assert DataType.json.bind(&query, 2, mut host)! == 3
	assert host.bound == 'json'
	assert DataType.zstd.bind(&query, 4, mut host)! == 5
	assert host.bound == 'zstd'
	host.column_value = 'zstd'
	host.column_next = 8
	kind, next := data_type_column(&query, 7, mut host)!
	assert kind == .zstd && next == 8
	host.column_value = 'other'
	data_type_column(&query, 0, mut host) or {
		assert err.msg() == 'Unknown data type: other'
		return
	}
	assert false
}

fn test_new_database_selects_storage_and_gates_created_at_backfill() {
	mut stateless := FixtureHost{ stateless_mode: true }
	_ = new_database(fixture_executor(), mut stateless)!
	assert stateless.events[0] == 'memory:THREAD_FALLBACK_DB'
	assert 'execute:${backfill_created_sql}' in stateless.events
	mut named := FixtureHost{ test_name: 'one' }
	_ = new_database(fixture_executor(), mut named)!
	assert named.events[0] == 'memory:THREAD_FALLBACK_one'
	mut production := FixtureHost{ execute_failure: add_created_sql }
	_ = new_database(fixture_executor(), mut production)!
	assert production.events[0] == 'mkdir:/data/threads'
	assert production.events[1] == 'file:/data/threads/threads.db'
	assert 'execute:${backfill_created_sql}' !in production.events
	mut prepare_fail := FixtureHost{ prepare_failure: add_created_sql }
	_ = new_database(fixture_executor(), mut prepare_fail)!
	assert 'execute:${backfill_created_sql}' !in prepare_fail.events
}

fn test_migration_fatal_and_best_effort_errors_keep_context() {
	mut create_fail := FixtureHost{ execute_failure: create_table_sql }
	new_database(fixture_executor(), mut create_fail) or { assert err.msg() == 'Failed to create threads table: execute failed' }
	mut index_fail := FixtureHost{ execute_failure: create_index_sql }
	_ = new_database(fixture_executor(), mut index_fail)!
	assert index_fail.warnings == ['Failed to create threads list index: execute failed']
	mut alter_fail := FixtureHost{ execute_failure: add_parent_sql }
	_ = new_database(fixture_executor(), mut alter_fail)!
	assert 'execute:${create_index_sql}' in alter_fail.events
	mut backfill_fail := FixtureHost{ execute_failure: backfill_created_sql }
	new_database(fixture_executor(), mut backfill_fail) or {
		assert err.msg() == 'execute failed'
		return
	}
	assert false
}

fn test_connect_reuses_global_task_and_defers_open_until_work_runs() {
	mut host := FixtureHost{ stateless_mode: true }
	first := connect(mut host)
	second := connect(mut host)
	assert first.get() == second.get()
	assert first.strong_count() == 3
	assert host.pending.len == 1
	assert host.events == ['spawn:connect']
	result := host.run_next()!
	assert result.databases.len == 1
	assert result.databases[0].get().connection.get().id == 9
	assert host.events[1] == 'memory:THREAD_FALLBACK_DB'
}

fn test_save_moves_capture_and_compresses_before_lock_preserving_created_time() {
	mut host := FixtureHost{}
	db := ThreadsDatabase{ executor: fixture_executor(), connection: fixture_connection() }
	saved := DbThread{ title: modelcore.shared_string('first'), updated_at: DateTime{ seconds: 10 }, subagent_context: SubagentContext{ parent_thread_id: 'parent' } }
	_ = db.save_thread('session', saved, PathList{ paths: ['/b', '/a'] }, mut host)
	assert host.rows.len == 0
	assert db.connection.strong_count() == 2
	_ = host.run_next()!
	assert host.rows.len == 1
	assert host.rows[0].title == 'first'
	assert host.rows[0].parent or { '' } == 'parent'
	assert host.rows[0].folders or { '' } == '/b\n/a'
	assert host.rows[0].folder_order or { '' } == 'original-order'
	assert host.rows[0].updated == '10'
	assert host.rows[0].created or { '' } == '10'
	assert host.rows[0].kind == 'zstd'
	assert db.connection.strong_count() == 1
	assert host.events.index('compress') < host.events.index('lock')
	assert fixture_locks == 0
	save_thread_sync(&db.connection, 'session', DbThread{ title: modelcore.shared_string('second'), updated_at: DateTime{ seconds: 30 } }, &PathList{}, mut host)!
	assert host.rows[0].title == 'second'
	assert host.rows[0].updated == '30'
	assert host.rows[0].created or { '' } == '10'
	assert host.rows[0].folders == none && host.rows[0].folder_order == none
}

fn test_save_failure_never_leaves_lock_held() {
	mut host := FixtureHost{ encode_failure: true }
	connection := fixture_connection()
	save_thread_sync(&connection, 's', fixture_thread('x', none), &PathList{}, mut host) or { assert err.msg() == 'encode failed' }
	assert 'lock' !in host.events
	host.encode_failure = false
	host.execute_failure = insert_thread_sql
	save_thread_sync(&connection, 's', fixture_thread('x', none), &PathList{}, mut host) or { assert err.msg() == 'execute failed' }
	assert fixture_locks == 0
}

fn test_list_metadata_defaults_parent_paths_and_invalid_timestamp_unlock() {
	mut host := FixtureHost{ rows: [
		SavedRow{ id: 'one', parent: 'parent', folders: '/a\n/b', title: 'A', updated: '20', created: '10' },
		SavedRow{ id: 'two', title: 'B', updated: '15' },
	] }
	db := ThreadsDatabase{ executor: fixture_executor(), connection: fixture_connection() }
	_ = db.list_threads(mut host)
	result := host.run_next()!
	assert result.metadata.len == 2
	assert result.metadata[0].parent_session_id or { '' } == 'parent'
	assert result.metadata[0].folder_paths.paths == ['/a', '/b']
	assert (result.metadata[0].created_at or { DateTime{} }).seconds == 10
	assert result.metadata[1].folder_paths.paths.len == 0
	assert result.metadata[1].created_at == none
	assert 'paths-order:' in host.events
	assert fixture_locks == 0
	host.rows[0].created = 'invalid'
	_ = db.list_threads(mut host)
	host.run_next() or {
		assert err.msg() == 'invalid timestamp'
		assert fixture_locks == 0
		return
	}
	assert false
}

fn test_load_absent_json_and_compressed_rows() {
	mut host := FixtureHost{}
	host.add_row('plain', none, none, 'json')
	host.add_row('compressed', none, '/tmp/a', 'zstd')
	db := ThreadsDatabase{ executor: fixture_executor(), connection: fixture_connection() }
	_ = db.load_thread('absent', mut host)
	assert host.run_next()!.loaded.len == 0
	_ = db.load_thread('plain', mut host)
	assert host.run_next()!.loaded[0].title.str() == 'plain'
	_ = db.load_thread('compressed', mut host)
	loaded := host.run_next()!
	assert loaded.loaded[0].sandboxed_terminal_temp_dir or { '' } == '/tmp/a'
	assert fixture_locks == 0
}

fn test_delete_recurses_through_children_and_cleans_directories_after_unlock() {
	mut host := FixtureHost{ remove_failures: ['/tmp/root'], missing_directories: ['/tmp/child'] }
	host.add_row('root', none, '/tmp/root', 'zstd')
	host.add_row('child', 'root', '/tmp/child', 'json')
	host.add_row('grandchild', 'child', '/tmp/grandchild', 'json')
	host.add_row('unrelated', none, none, 'json')
	db := ThreadsDatabase{ executor: fixture_executor(), connection: fixture_connection() }
	_ = db.delete_thread('root', mut host)
	_ = host.run_next()!
	assert host.rows.len == 1 && host.rows[0].id == 'unrelated'
	assert 'remove:/tmp/root' in host.events
	assert 'remove:/tmp/child' in host.events
	assert 'remove:/tmp/grandchild' in host.events
	assert host.warnings == ['failed to remove sandboxed terminal temp directory /tmp/root: permission denied']
	assert fixture_locks == 0
}

fn test_delete_all_warns_on_corrupt_blob_and_still_deletes_rows() {
	mut host := FixtureHost{}
	host.add_row('valid', none, '/tmp/valid', 'json')
	host.rows << SavedRow{ id: 'broken', kind: 'zstd', data: 'bad'.bytes() }
	db := ThreadsDatabase{ executor: fixture_executor(), connection: fixture_connection() }
	_ = db.delete_threads(mut host)
	_ = host.run_next()!
	assert host.rows.len == 0
	assert 'remove:/tmp/valid' in host.events
	assert host.warnings == ['failed to deserialize thread before deleting it: bad compressed data']
	assert fixture_locks == 0
}

fn test_delete_query_error_aborts_without_filesystem_cleanup() {
	mut host := FixtureHost{ query_failure: select_children_sql }
	host.add_row('root', none, '/tmp/root', 'json')
	db := ThreadsDatabase{ executor: fixture_executor(), connection: fixture_connection() }
	_ = db.delete_thread('root', mut host)
	host.run_next() or { assert err.msg() == 'children query failed' }
	assert host.rows.len == 1
	assert 'remove:/tmp/root' !in host.events
	assert fixture_locks == 0
	host.query_failure = ''
	host.execute_failure = delete_all_sql
	_ = db.delete_threads(mut host)
	host.run_next() or { assert err.msg() == 'execute failed' }
	assert host.rows.len == 1
	assert 'remove:/tmp/root' !in host.events
	assert fixture_locks == 0
}

fn test_native_and_statement_owners_release_exactly_once() {
	before_conn := fixture_connection_releases
	before_exec := fixture_executor_releases
	before_task := fixture_task_releases
	before_statement := fixture_statement_releases
	mut connection := fixture_connection()
	mut clone := connection.clone()
	connection.drop()
	assert fixture_connection_releases == before_conn
	clone.drop()
	assert fixture_connection_releases == before_conn + 1
	mut executor := fixture_executor()
	executor.drop()
	mut task := native_task(42, release_task)
	task.drop()
	mut query := statement(3, release_statement)
	query.drop()
	query.drop()
	assert fixture_executor_releases == before_exec + 1
	assert fixture_task_releases == before_task + 1
	assert fixture_statement_releases == before_statement + 1
	fixture_locks++
	mut guard := connection_guard(3, release_lock)
	guard.drop()
	guard.drop()
	assert fixture_locks == 0
}
