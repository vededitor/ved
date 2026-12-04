// vtest vflags: -ownership
module devcontainerjson

import json2

fn test_mount_csv_and_format() {
	text := 'type=bind,"source=/a,b",target=/work,ro=false,consistency=delegated,x=y'.to_owned()
	mount := MountDefinition.parse(&text) or { panic(err) }
	assert mount.source or { '' } == '/a,b'
	assert !mount.read_only
	assert mount.options == ['consistency=delegated', 'x=y']
	assert mount.str() == 'type=bind,"source=/a,b",target=/work,consistency=delegated,x=y'
	windows := 'src=C:\\Users\\a,destination=/work,ro'.to_owned()
	parsed := MountDefinition.parse(&windows) or { panic(err) }
	assert parsed.str().starts_with('type=bind,')
	assert parsed.read_only
	assert parsed.str().ends_with('readonly,consistency=cached')
	bad := 'source=x'
	if _ := MountDefinition.parse(&bad) {
		assert false
	}
	quote := 'target="unfinished'
	if _ := MountDefinition.parse(&quote) {
		assert false
	}
	assert text.contains('source=')
}

fn test_lenient_decode_and_all_normalizers() {
	source := '{// comment\n"image":"base","dockerComposeFile":"compose.yml","appPort":[8080,"127.0.0.1:99:80","9000"],"mounts":["source=/tmp,target=/w",{"target":"/v","read_only":true}],"customizations":{"other":{"array":[1,],},"zed":{"extensions":["vlang"]}},"forwardPorts":[99,"host:443"],"features":{"a":true,"b":"1","c":{"version":"2"}},"portsAttributes":{"80":{"onAutoForward":"openBrowserOnce","protocol":"https"}},"build":{"dockerfile":"Dockerfile","cacheFrom":"old"},"hostRequirements":{"cpus":2},}'.to_owned()
	config := deserialize_devcontainer_json(&source) or { panic(err) }
	assert config.build_type().kind == .image
	assert config.override_command()
	assert config.app_port == ['8080:8080', '127.0.0.1:99:80', '9000:9000']
	assert (config.mounts or { []MountDefinition{} }).len == 2
	custom := config.customizations or { panic('missing customizations') }
	assert custom.zed.extensions == ['vlang']
	build := config.build or { panic('missing build') }
	assert build.cache_from or { []string{} } == ['old']
	ports := (config.ports_attributes or { panic('missing ports') }).clone()
	assert ports['80'].on_auto_forward == .open_browser_once
	assert (ports['80'].protocol or { PortAttributeProtocol.http }) == .https
	config.validate_devcontainer_contents() or { panic(err) }
	assert source.contains('other')
	for bad in ['{"mounts":null}', '{"appPort":-1}', '{"forwardPorts":[70000]}', '{"image":42}',
		'{"userEnvProbe":"bad"}', '{"appPort":4294967296}'] {
		if _ := deserialize_devcontainer_json(&bad) {
			assert false, bad
		}
	}
}

fn test_build_precedence_and_validation() {
	compose := '{"dockerComposeFile":[],"build":{"dockerfile":"D"}}'
	config := deserialize_devcontainer_json(&compose) or { panic(err) }
	assert config.build_type().kind == .docker_compose
	assert !config.override_command()
	if _ := config.validate_devcontainer_contents() {
		assert false
	}
	invalid := '{"build":{"dockerfile":"D"},"workspaceFolder":"/a"}'
	other := deserialize_devcontainer_json(&invalid) or { panic(err) }
	if _ := other.validate_devcontainer_contents() {
		assert false
	}
	invalid_env := '{"image":"i","containerEnv":{"A=B":"v"}}'
	env := deserialize_devcontainer_json(&invalid_env) or { panic(err) }
	if _ := env.validate_environment_names() {
		assert false
	}
	valid_env := '{"containerEnv":{"9-A":"ok","π":"ok"}}'
	valid := deserialize_devcontainer_json(&valid_env) or { panic(err) }
	valid.validate_environment_names() or { panic(err) }
}

fn test_lifecycle_forms_and_command_ordering() {
	value := json2.parse('{"one":"echo hello","two":["echo",2,"bye"],"ignored":42,"empty":[]}',
		strict: true
	) or { panic(err) }
	script := LifecycleScript.deserialize(&value) or { panic(err) }
	commands := script.script_commands()
	assert commands.len == 2
	assert commands['one'].program == '/bin/sh'
	assert commands['one'].arguments == ['-c', 'echo hello']
	assert commands['two'].arguments == ['bye']
	runner := new_runner('fixture', fn (state &string, command &Command) !CommandOutput {
		assert *state == 'fixture'
		assert command.working_directory == '/work'
		return CommandOutput{ success: false, stderr: 'deliberate nonzero exit'.bytes(), stdout: 'ok'.bytes() }
	})
	dir := '/work'
	script.run(&runner, &dir) or { panic(err) }
	missing := placeholder_runner()
	if _ := script.run(&missing, &dir) {
		assert false
	}
	invalid := json2.parse('["echo",1]', strict: true) or { panic(err) }
	if _ := LifecycleScript.deserialize(&invalid) {
		assert false
	}
}

fn test_native_output_uses_rust_lossy_utf8_sequences() {
	valid := 'hello\x00 café 💛'.bytes()
	assert utf8_lossy(&valid) == 'hello\x00 café 💛'
	truncated := [u8(0x61), 0xe2, 0x82]
	assert utf8_lossy(&truncated) == 'a�'
	interrupted := [u8(0xe2), 0x82, 0x41, 0xff]
	assert utf8_lossy(&interrupted) == '�A�'
	overlong := [u8(0xe0), 0x80, 0xaf]
	assert utf8_lossy(&overlong) == '���'
	surrogate := [u8(0xed), 0xa0, 0x80]
	assert utf8_lossy(&surrogate) == '���'
}
