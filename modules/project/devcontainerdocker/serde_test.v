// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerdocker

import sync.arc

struct CodecFixture {
mut:
	parsed Value
	stream []Value
	parse_error bool
}

fn (mut fixture CodecFixture) parse_json(_ &string) !Value {
	if fixture.parse_error { return error('invalid JSON') }
	return fixture.parsed.clone()
}

fn (mut fixture CodecFixture) parse_json_stream(_ &string) ![]Value {
	if fixture.parse_error { return error('invalid JSON stream') }
	return fixture.stream.clone()
}

fn (mut _ CodecFixture) serialize_json(value &Value) string {
	return match value.kind {
		.null_ { 'null' }
		.boolean { value.boolean.str() }
		.number { value.text.clone() }
		.string_ { '"${value.text}"' }
		.array { '[]' }
		.object { '{}' }
	}
}

struct LogFixture { mut: messages []string }
fn (mut log LogFixture) log(_ LogLevel, message string) { log.messages << message }

fn text_node(text string) Value { return Value{kind: .string_, text: text} }
fn numeric_node(text string) Value { return Value{kind: .number, text: text} }
fn object_node(object map[string]Value) Value { return Value{kind: .object, object: object} }
fn array_node(array []Value) Value { return Value{kind: .array, array: array} }

fn test_environment_maps_skip_null_and_stringify_other_values() {
	mut codec := CodecFixture{}
	value := object_node({'unset': Value{}, 'text': text_node('a=b'), 'bool': boolean_value(true), 'number': numeric_node('18446744073709551615'), 'nested': array_node([]Value{})})
	decoded := deserialize_environment(&value, mut codec) or { panic(err) }
	result := (decoded.value or { panic('expected environment') }).clone()
	assert 'unset' !in result
	assert result['text'] == 'a=b' && result['bool'] == 'true'
	assert result['number'] == '18446744073709551615' && result['nested'] == '[]'
}

fn test_environment_sequences_allow_key_only_and_ignore_non_strings() {
	mut codec := CodecFixture{}
	value := array_node([text_node('UNSET'), text_node('A=one=two'), text_node('=empty-key'), numeric_node('4'), text_node('A=last')])
	decoded := deserialize_environment(&value, mut codec) or { panic(err) }
	result := (decoded.value or { panic('expected environment') }).clone()
	assert result.len == 3 && result['UNSET'] == '' && result['A'] == 'last' && result[''] == 'empty-key'
	assert (deserialize_environment(&Value{}, mut codec) or { panic(err) }).value == none
	assert (deserialize_environment(numeric_node('4'), mut codec) or { panic(err) }).value == none
}

fn test_labels_require_strings_and_ignore_key_only_sequence_entries() {
	value := array_node([text_node('ignored'), text_node('a=first'), text_node('a=last=tail')])
	decoded := deserialize_labels(&value) or { panic(err) }
	result := (decoded.value or { panic('expected labels') }).clone()
	assert result.len == 1 && result['a'] == 'last=tail'
	assert (deserialize_labels(&Value{}) or { panic(err) }).value == none
	if _ := deserialize_labels(array_node([numeric_node('3')])) { assert false }
	if _ := deserialize_labels(object_node({'a': boolean_value(true)})) { assert false }
	if _ := deserialize_labels(text_node('a=b')) { assert false }
	assert LabelsVisitor{}.visit_none().value == none
}

fn test_port_string_or_u32_and_exact_boundary() {
	assert deserialize_string_or_int(text_node('08080')) or { panic(err) } == '08080'
	assert deserialize_string_or_int(numeric_node('4294967295')) or { panic(err) } == '4294967295'
	for invalid in ['4294967296', '-1', '-0', '1.0', '1e2', '1844674407370955161500', ''] {
		if _ := deserialize_string_or_int(numeric_node(invalid)) { assert false }
	}
	if _ := deserialize_string_or_int(boolean_value(true)) { assert false }
}

fn test_compose_volume_short_syntax_and_windows_drives() {
	for raw, expected in {'data:/var/lib/data:ro': '/var/lib/data', 'C:\\work:D:\\target:ro': 'D:\\target', 'C:/work:/container:ro,z': '/container', 'named:/target': '/target', ':/empty-source': '/empty-source'} {
		mount := parse_compose_volume_string(&raw) or { panic(raw.clone()) }
		assert mount.target == expected && mount.options.len == 0 && !mount.read_only
	}
	for raw in ['/anonymous', 'C:\\anonymous'] {
		mount := parse_compose_volume_string(&raw) or { panic(raw.clone()) }
		assert mount.source == none && mount.target == raw
	}
	for invalid in ['', 'source:', 'source::ro'] {
		assert parse_compose_volume_string(&invalid) == none
	}
	input_1 := 'C:relative:/target'
	mount := parse_compose_volume_string(&input_1) or { panic('drive-relative') }
	assert (mount.source or { '' }) == 'C' && mount.target == 'relative'
}

fn test_compose_volumes_mix_objects_strings_and_validate_shapes() {
	value := array_node([text_node('data:/target'), object_node({'type': text_node('tmpfs'), 'target': text_node('/tmp'), 'read_only': boolean_value(true)})])
	mounts := deserialize_compose_volumes(&value) or { panic(err) }
	assert mounts.len == 2 && mounts[0].target == '/target'
	assert mounts[1].source == none && mounts[1].read_only
	if _ := deserialize_compose_volumes(&Value{}) { assert false }
	if _ := deserialize_compose_volumes(array_node([text_node('')])) { assert false }
	if _ := deserialize_compose_volumes(array_node([object_node({})])) { assert false }
}

fn test_top_level_null_volumes_and_nullable_vectors() {
	value := object_node({'anonymous': Value{}, 'named': object_node({'name': text_node('external')})})
	volumes := deserialize_compose_top_level_volumes(&value) or { panic(err) }
	assert volumes['anonymous'].name == none && (volumes['named'].name or { '' }) == 'external'
	if _ := deserialize_compose_top_level_volumes(&Value{}) { assert false }
	assert deserialize_nullable_vec[string](none).len == 0
	assert deserialize_nullable_vec[string](['one', 'two']) == ['one', 'two']
}

fn test_metadata_accepts_one_object_or_many_and_rejects_invalid_payloads() {
	mut codec := CodecFixture{parsed: object_node({'remoteUser': text_node('ubuntu')})}
	mut logger := LogFixture{}
	encoded := text_node('native JSON text')
	decoded := deserialize_metadata(&encoded, mut codec, mut logger) or { panic(err) }
	result := (decoded.value or { panic('metadata') }).clone()
	assert result.len == 1 && result[0]['remoteUser'].text == 'ubuntu'
	codec.parsed = array_node([object_node({'id': text_node('feature')}), object_node({})])
	many := deserialize_metadata(&encoded, mut codec, mut logger) or { panic(err) }
	assert (many.value or { panic('metadata') }).len == 2
	codec.parsed = array_node([numeric_node('1')])
	if _ := deserialize_metadata(&encoded, mut codec, mut logger) { assert false }
	assert logger.messages.len == 1
	codec.parse_error = true
	if _ := deserialize_metadata(&encoded, mut codec, mut logger) { assert false }
	assert logger.messages.len == 2
	assert (deserialize_metadata(&Value{}, mut codec, mut logger) or { panic(err) }).value == none
}

fn test_inspect_serde_defaults_and_running() {
	mut codec := CodecFixture{}
	mut logger := LogFixture{}
	for labels in [Value{}, object_node({'unrelated': text_node('ignored')})] {
		value := object_node({'Id': text_node('image'), 'Config': object_node({'Labels': labels, 'Env': array_node([text_node('A=one=two'), text_node('BAD'), text_node('A=last')])})})
		inspect := docker_inspect_from_value(&value, mut codec, mut logger) or { panic(err) }
		assert inspect.config.labels.metadata == none && inspect.config.image_user == none && !inspect.is_running()
		env := inspect.config.env_as_map(mut logger) or { panic(err) }
		assert env['A'] == 'last' && 'BAD' !in env
	}
	assert logger.messages.len == 2
	value := object_node({'Id': text_node('image'), 'Config': object_node({}), 'State': object_node({'Running': boolean_value(true)})})
	inspect := docker_inspect_from_value(&value, mut codec, mut logger) or { panic(err) }
	assert inspect.is_running() && inspect.config.env.len == 0
	bad := object_node({'Id': text_node('image'), 'Config': object_node({'Env': Value{}})})
	if _ := docker_inspect_from_value(&bad, mut codec, mut logger) { assert false }
}

fn test_compose_defaults_ports_and_serialization_omissions() {
	mut codec := CodecFixture{}
	value := object_node({'services': object_node({'app': object_node({'command': Value{}, 'ports': array_node([object_node({'target': numeric_node('5443'), 'published': text_node('5442')})])})})})
	config := docker_compose_config_from_value(&value, mut codec) or { panic(err) }
	assert config.name == none && config.volumes.len == 0
	service := config.services['app'].clone()
	assert service.command.len == 0 && service.volumes.len == 0 && service.ports[0].target == '5443'
	encoded := config.to_value()
	assert 'name' !in encoded.object && 'volumes' in encoded.object
	encoded_service := encoded.object['services'].object['app']
	assert 'command' !in encoded_service.object && 'volumes' !in encoded_service.object
	assert encoded_service.object['ports'].array[0].object['target'].kind == .string_
	if _ := docker_compose_config_from_value(object_node({'services': object_node({'app': object_node({'ports': Value{}})})}), mut codec) { assert false }
}

fn test_serialize_inspect_metadata_and_mount_attributes() {
	labels := DockerConfigLabels{metadata: [{'remoteUser': text_node('vscode')}]}
	assert labels.to_value().object['devcontainer.metadata'].kind == .array
	inspect := DockerInspect{id: 'id'}
	encoded := inspect.to_value()
	assert encoded.object['Mounts'].kind == .null_ && encoded.object['State'].kind == .null_
	mount := MountDefinition{target: '/tmp', options: ['ro']}
	assert 'options' !in mount.to_value().object && 'read_only' !in mount.to_value().object
	assert mount.to_value().object['source'].kind == .null_
}

fn test_ps_stream_cardinality_alias_errors_and_validation_before_count() {
	mut codec := CodecFixture{stream: [object_node({'ID': text_node('abc')})]}
	input_2 := ' \n '
	assert (parse_find_process_output(&input_2, mut codec) or { panic(err) }).value == none
	input_3 := 'native stream'
	one := parse_find_process_output(&input_3, mut codec) or { panic(err) }
	assert (one.value or { panic('one') }).id == 'abc'
	codec.stream << object_node({'Id': text_node('def')})
	input_4 := 'native stream'
	if _ := parse_find_process_output(&input_4, mut codec) { assert false }
	else {
		assert err is DevContainerError
		if err is DevContainerError { assert err.kind == .multiple_matching_containers && err.container_ids == ['abc', 'def'] }
	}
	codec.stream << numeric_node('4')
	input_5 := 'native stream'
	if _ := parse_find_process_output(&input_5, mut codec) { assert false }
	else {
		if err is DevContainerError { assert err.kind == .command_failed } else { assert false }
	}
	if _ := docker_ps_from_value(object_node({'Id': text_node('one'), 'ID': text_node('two')})) { assert false }
}

struct CountRelease implements Drop, NativeRelease {
mut:
	count arc.Atomic[int]
}

fn (mut release CountRelease) release_ticket(_ u64) { release.count.add(1) }
fn (mut release CountRelease) drop() { release.count.drop() }

struct MockHost {
mut:
	commands []Command
	kinds []string
	next_id u64
	releases arc.Atomic[int] = arc.new_atomic(0)
	process []ProcessPoll
	inspections []InspectPoll
	compositions []ComposePoll
	logs []string
	start_error bool
	poll_error bool
	inspect_start_errors int
	inspect_poll_errors int
	stream []Value
	json_error bool
}

fn (mut host MockHost) ticket(command Command, kind string) arc.Arc[Ticket] {
	host.commands << command
	host.kinds << kind
	host.next_id++
	return native_ticket(host.next_id, CountRelease{count: host.releases.clone()})
}

fn (mut host MockHost) start_process(command Command) !arc.Arc[Ticket] {
	if host.start_error { host.start_error = false; return error('spawn failed') }
	return host.ticket(command, 'process')
}

fn (mut host MockHost) poll_process(_ u64) !ProcessPoll {
	if host.poll_error { host.poll_error = false; return error('wait failed') }
	if host.process.len == 0 { return ProcessPoll{} }
	return host.process.pop_left()
}

fn (mut host MockHost) start_inspect(command Command) !arc.Arc[Ticket] {
	if host.inspect_start_errors > 0 { host.inspect_start_errors--; return error('first inspect failed') }
	return host.ticket(command, 'inspect')
}

fn (mut host MockHost) poll_inspect(_ u64) !InspectPoll {
	if host.inspect_poll_errors > 0 { host.inspect_poll_errors--; return error('inspect parse failed') }
	if host.inspections.len == 0 { return InspectPoll{} }
	return host.inspections.pop_left()
}

fn (mut host MockHost) start_compose_config(command Command) !arc.Arc[Ticket] {
	return host.ticket(command, 'compose')
}

fn (mut host MockHost) poll_compose_config(_ u64) !ComposePoll {
	if host.compositions.len == 0 { return ComposePoll{} }
	return host.compositions.pop_left()
}

fn (mut _ MockHost) parse_json(_ &string) !Value { return error('unused fixture') }
fn (mut host MockHost) parse_json_stream(_ &string) ![]Value {
	if host.json_error { return error('invalid stream') }
	return host.stream.clone()
}
fn (mut _ MockHost) serialize_json(_ &Value) string { return 'null' }
fn (mut host MockHost) log(_ LogLevel, message string) { host.logs << message }

fn fixture_docker(buildx bool) Docker { return Docker{cli: 'docker'.to_owned(), has_buildx: buildx} }
fn succeeded() ProcessPoll { return ProcessPoll{ready: true, output: ProcessOutput{success: true}} }

fn test_discovery_honors_podman_and_explicit_buildkit_without_probe() {
	for cli in ['docker', 'podman'] {
		for setting in [false, true] {
			mut host := MockHost{}
			mut operation := new_docker(&cli, setting)
			assert operation.poll(mut host) or { panic(err) }
			result := operation.take_result() or { panic(err) }
			if result is DockerCreated {
				assert result.value.supports_compose_buildkit() == (setting && cli != 'podman')
				assert result.value.docker_cli() == cli
			} else { assert false }
			assert host.commands.len == 0
			assert host.logs.len == if cli != 'podman' && !setting { 1 } else { 0 }
		}
	}
}

fn test_discovery_probe_pending_success_and_failures() {
	mut host := MockHost{process: [ProcessPoll{}, succeeded()]}
	input_6 := 'docker'
	mut operation := new_docker(&input_6, none)
	assert !(operation.poll(mut host) or { panic(err) })
	assert host.commands[0].args == ['buildx', 'version'] && host.releases.load() == 0
	assert operation.poll(mut host) or { panic(err) }
	assert host.releases.load() == 1
	result := operation.take_result() or { panic(err) }
	if result is DockerCreated { assert result.value.supports_compose_buildkit() } else { assert false }
	for fail_start in [true, false] {
		mut failing := MockHost{start_error: fail_start, poll_error: !fail_start}
		input_7 := 'docker'
		mut probe := new_docker(&input_7, none)
		assert probe.poll(mut failing) or { panic(err) }
		fallback := probe.take_result() or { panic(err) }
		if fallback is DockerCreated { assert !fallback.value.supports_compose_buildkit() } else { assert false }
		assert failing.logs.len == 1
	}
}

fn test_query_and_compose_command_order_and_environment() {
	docker := fixture_docker(false)
	query := docker.create_docker_query_containers(['label=one'.to_owned(), 'label=two'.to_owned()])
	assert query.program == 'docker'
	assert query.args == ['ps', '-a', '--filter', 'label=one', '--filter', 'label=two', '--format={{ json . }}']
	input_8 := '-image'
	assert docker.create_docker_inspect(&input_8).args == ['inspect', '--format={{json . }}', '-image']
	files := ['a.yml', 'b.yml']
	assert docker.create_docker_compose_config_command(&files).args == ['compose', '-f', 'a.yml', '-f', 'b.yml', 'config']
	for buildx in [false, true] {
		configured := fixture_docker(buildx)
		mut host := MockHost{process: [succeeded()]}
		input_9 := 'project'
		services := ['app', 'db']
		mut operation := configured.docker_compose_build(&files, &input_9, &services)
		assert operation.poll(mut host) or { panic(err) }
		assert host.commands[0].args == ['compose', '--project-name', 'project', '-f', 'a.yml', '-f', 'b.yml', 'build', 'app', 'db']
		assert host.commands[0].env['DOCKER_BUILDKIT'] == if buildx { '1' } else { '0' }
		assert ('COMPOSE_DOCKER_CLI_BUILD' in host.commands[0].env) == !buildx
	}
	mut podman_host := MockHost{process: [succeeded()]}
	podman := Docker{cli: 'podman', has_buildx: true}
	input_10 := 'project'
	mut build := podman.docker_compose_build(&files, &input_10, none)
	assert build.poll(mut podman_host) or { panic(err) }
	assert podman_host.commands[0].env.len == 0
}

fn test_exec_preserves_source_shell_join_and_ignores_inner_environment() {
	docker := fixture_docker(true)
	mut host := MockHost{process: [ProcessPoll{ready: true, output: ProcessOutput{success: true, stdout: 'done'}}]}
	inner := Command{program: 'printf'.to_owned(), args: ['"%s"', 'hello world'], env: {'IGNORED': 'yes'}}
	environment := {'A': 'one=two'}
	input_11 := 'container'
	input_12 := '/work'
	input_13 := 'user'
	mut operation := docker.run_docker_exec(&input_11, &input_12, &input_13, &environment, inner)
	assert operation.poll(mut host) or { panic(err) }
	assert host.commands[0].args == ['exec', '-w', '/work', '-u', 'user', '-e', 'A=one=two', 'container', 'sh', '-c', 'printf "%s" hello world']
	assert host.commands[0].env.len == 0 && host.logs == ['Command output:\n done']
}

fn test_inspect_success_does_not_pull() {
	docker := fixture_docker(true)
	mut host := MockHost{inspections: [InspectPoll{ready: true, value: DockerInspect{id: 'found'.to_owned()}}]}
	input_14 := 'image'
	mut operation := docker.inspect(&input_14)
	assert operation.poll(mut host) or { panic(err) }
	assert host.kinds == ['inspect'] && host.releases.load() == 1
	result := operation.take_result() or { panic(err) }
	if result is Inspection { assert result.value.id == 'found' } else { assert false }
	if _ := operation.take_result() { assert false }
}

fn test_inspect_retries_after_missing_result_even_when_pull_fails() {
	docker := fixture_docker(false)
	mut host := MockHost{inspections: [InspectPoll{ready: true}, InspectPoll{ready: true, value: DockerInspect{id: 'retry'.to_owned()}}], process: [ProcessPoll{ready: true, output: ProcessOutput{stderr: 'offline'}}]}
	input_15 := 'image'
	mut operation := docker.inspect(&input_15)
	assert operation.poll(mut host) or { panic(err) }
	assert host.kinds == ['inspect', 'process', 'inspect']
	assert host.commands[1].args == ['pull', '--', 'image'] && host.releases.load() == 3
	assert host.logs == ['Non-success result from docker pull: offline']
	result := operation.take_result() or { panic(err) }
	if result is Inspection { assert result.value.id == 'retry' } else { assert false }
}

fn test_inspect_first_error_pull_start_error_and_empty_retry() {
	docker := fixture_docker(false)
	mut host := MockHost{inspect_start_errors: 1, start_error: true, inspections: [InspectPoll{ready: true}]}
	input_16 := 'image'
	mut operation := docker.inspect(&input_16)
	if _ := operation.poll(mut host) { assert false }
	else { if err is DevContainerError { assert err.kind == .command_failed && err.detail == 'docker' } else { assert false } }
	assert host.logs.len == 2 && host.releases.load() == 1
}

fn test_compose_config_pending_and_optional_empty_result() {
	docker := fixture_docker(false)
	mut host := MockHost{compositions: [ComposePoll{}, ComposePoll{ready: true}]}
	files := ['one.yml']
	mut operation := docker.get_docker_compose_config(&files)
	assert !(operation.poll(mut host) or { panic(err) })
	assert operation.poll(mut host) or { panic(err) }
	result := operation.take_result() or { panic(err) }
	if result is ComposeConfiguration { assert result.value == none } else { assert false }
	assert host.kinds == ['compose'] && host.releases.load() == 1
}

fn test_process_failures_preserve_error_categories() {
	docker := fixture_docker(false)
	for spawn_failure in [false, true] {
		mut pull_host := MockHost{start_error: spawn_failure, process: [ProcessPoll{ready: true}]}
		input_17 := 'image'
		mut pull := docker.pull_image(&input_17)
		if _ := pull.poll(mut pull_host) { assert false }
		else { if err is DevContainerError { assert err.kind == .resource_fetch_failed } else { assert false } }
		mut start_host := MockHost{start_error: spawn_failure, process: [ProcessPoll{ready: true}]}
		input_18 := 'container'
		mut start := docker.start_container(&input_18)
		if _ := start.poll(mut start_host) { assert false }
		else { if err is DevContainerError { assert err.kind == .command_failed && err.detail == 'docker' } else { assert false } }
		mut exec_host := MockHost{start_error: spawn_failure, process: [ProcessPoll{ready: true}]}
		environment := map[string]string{}
		input_19 := 'container'
		input_20 := '/'
		input_21 := 'root'
		mut execute := docker.run_docker_exec(&input_19, &input_20, &input_21, &environment, new_command('true'))
		if _ := execute.poll(mut exec_host) { assert false }
		else { if err is DevContainerError { assert err.kind == if spawn_failure { ErrorKind.container_not_valid } else { ErrorKind.dev_container_scripts_failed } } else { assert false } }
	}
}

fn test_find_preserves_multiple_match_error_and_rewraps_parse_failure() {
	docker := fixture_docker(false)
	mut host := MockHost{process: [ProcessPoll{ready: true, output: ProcessOutput{success: true, stdout: 'native stream'}}], stream: [object_node({'ID': text_node('one')}), object_node({'ID': text_node('two')})]}
	mut operation := docker.find_process_by_filters(['label=project'])
	if _ := operation.poll(mut host) { assert false }
	else { if err is DevContainerError { assert err.kind == .multiple_matching_containers && err.container_ids == ['one', 'two'] } else { assert false } }
	assert host.logs.len == 0
	mut bad_host := MockHost{json_error: true, process: [ProcessPoll{ready: true, output: ProcessOutput{success: true, stdout: 'invalid'}}]}
	mut bad := docker.find_process_by_filters([]string{})
	if _ := bad.poll(mut bad_host) { assert false }
	else { if err is DevContainerError { assert err.kind == .command_failed && err.detail == 'docker' } else { assert false } }
	assert bad_host.logs.len == 1
}

fn test_pending_drop_releases_native_ticket_and_capture_once() {
	docker := fixture_docker(false)
	mut host := MockHost{}
	input_22 := 'container'
	mut operation := docker.start_container(&input_22)
	weak := operation.capture.downgrade()
	assert !(operation.poll(mut host) or { panic(err) })
	assert !(operation.poll(mut host) or { panic(err) })
	assert host.commands.len == 1 && host.releases.load() == 0
	operation.drop()
	operation.drop()
	assert host.releases.load() == 1 && weak.upgrade() == none
}

fn test_scope_exit_cancels_and_drops_unclaimed_results() {
	docker := fixture_docker(false)
	mut host := MockHost{}
	{
		input_23 := 'container'
		mut pending := docker.start_container(&input_23)
		assert !(pending.poll(mut host) or { panic(err) })
	}
	assert host.releases.load() == 1
	{
		input_24 := 'docker'
		mut completed := new_docker(&input_24, true)
		assert completed.poll(mut host) or { panic(err) }
	}
	assert host.releases.load() == 1
}

fn test_rust_unicode_whitespace_empty_output_skips_decoder() {
    mut codec := CodecFixture{parse_error: true}
    text := '\u0085\u00a0\u1680\u2002\u2028\u202f\u205f\u3000'
    assert (parse_find_process_output(&text, mut codec) or { panic(err) }).value == none
}
