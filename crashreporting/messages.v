module crashreporting

import json2
import sync.arc

pub fn send_crash_server_message(crash_client &arc.Arc[Client], message CrashServerMessage, mut env Environment) {
	data := env.adapters.serialize_message(&message) or {
		log(mut env, 'warning', 'Failed to serialize crash server message: ${err}')
		return
	}
	env.adapters.send_message(crash_client.get(), 0, data, mut env) or { log(mut env, 'warning', 'Failed to send data to crash server ${err}') }
}

pub fn set_gpu_info(crash_client &arc.Arc[Client], specs GpuSpecs, mut env Environment) {
	send_crash_server_message(crash_client, CrashServerMessage{ kind: .gpu_info, gpu: specs }, mut env)
}

pub fn set_user_info(crash_client &arc.Arc[Client], info UserInfo, mut env Environment) {
	value := if staff := info.is_staff { ?string(staff.str()) } else { none }
	set_tags(crash_client, [TagUpdate{ key: sentry_user_id, value: info.metrics_id },
		TagUpdate{ key: 'sentry[user][is_staff]', value: value }], mut env)
}

pub fn set_tag(crash_client &arc.Arc[Client], key string, value ?string, mut env Environment) {
	set_tags(crash_client, [TagUpdate{ key: key, value: value }], mut env)
}

pub fn set_tags(crash_client &arc.Arc[Client], tags []TagUpdate, mut env Environment) {
	$if !prod {
		for i in 0 .. tags.len {
			assert tags[i].key.starts_with('sentry['), 'crash tag keys must be Sentry submission fields'
		}
	}
	send_crash_server_message(crash_client, CrashServerMessage{ kind: .set_tags, updates: tags.clone() }, mut env)
}

pub fn shutdown_crash_handler(crash_client &arc.Arc[Client], mut env Environment) {
	send_crash_server_message(crash_client, CrashServerMessage{ kind: .shutdown }, mut env)
}

pub fn encode_message(message &CrashServerMessage) ![]u8 {
	text := match message.kind {
		.init { '{"Init":${json2.encode(&message.init_data)}}' }
		.panic_info { '{"Panic":${json2.encode(&message.panic_data)}}' }
		.gpu_info { '{"GPUInfo":${json2.encode(&message.gpu)}}' }
		.abort_message_location { '{"AbortMessageLocation":${json2.encode(&message.location)}}' }
		.shutdown { '"Shutdown"' }
		.set_tags {
			mut updates := []string{}
			for i in 0 .. message.updates.len {
				updates << '[${json2.encode(&message.updates[i].key)},${encode_tag_value(&message.updates[i])}]'
			}
			'{"SetTags":[${updates.join(',')}]}'
		}
	}
	return text.bytes()
}

struct WireInit {
	session_id      ?string
	zed_version     ?string
	binary          ?string
	release_channel ?string
	commit_sha      ?string
}

struct WirePanic {
	message ?string
	span    ?string
}

struct WireGpu {
	device_name          ?string
	driver_info          ?string
	driver_name          ?string
	is_software_emulated ?bool
}

struct WireLocation {
	pid     ?u32
	address ?u64
}

struct WireText implements IClone {
mut:
	value   string
	present bool
	valid   bool
}

fn (mut target WireText) from_json(value json2.Any) {
	match value {
		string {
			target.value = value.clone()
			target.present = true
			target.valid = true
		}
		json2.Null { target.valid = true }
		else { target.valid = false }
	}
}

struct WireMessage {
	init_data  ?WireInit     @[json: 'Init']
	panic_data ?WirePanic    @[json: 'Panic']
	gpu        ?WireGpu      @[json: 'GPUInfo']
	updates    ?[][]WireText @[json: 'SetTags']
	location   ?WireLocation @[json: 'AbortMessageLocation']
}

fn init_from_wire(value &WireInit) !InitCrashHandler {
	return InitCrashHandler{ session_id: (value.session_id or { return error('missing session_id') }).clone(), zed_version: (value.zed_version or { return error('missing zed_version') }).clone(), binary: (value.binary or { return error('missing binary') }).clone(), release_channel: (value.release_channel or { return error('missing release_channel') }).clone(), commit_sha: (value.commit_sha or { return error('missing commit_sha') }).clone() }
}

fn gpu_from_wire(value &WireGpu) !GpuSpecs {
	return GpuSpecs{ device_name: (value.device_name or { return error('missing device_name') }).clone(), driver_info: (value.driver_info or { return error('missing driver_info') }).clone(), driver_name: (value.driver_name or { return error('missing driver_name') }).clone(), is_software_emulated: value.is_software_emulated or { return error('missing is_software_emulated') } }
}

pub fn decode_message(bytes &[]u8) !CrashServerMessage {
	text := bytes.bytestr()
	if text.trim_space().starts_with('"') {
		name := json2.decode[string](text)!
		if name == 'Shutdown' { return CrashServerMessage{ kind: .shutdown } }
		return error('unknown crash server message')
	}
	fields := json2.decode[map[string]json2.Any](text)!
	if fields.len != 1 { return error('crash message must have one variant') }
	wire := json2.decode[WireMessage](text)!
	if value := wire.init_data {
		return CrashServerMessage{ kind: .init, init_data: init_from_wire(&value)! }
	}
	if value := wire.panic_data {
		return CrashServerMessage{ kind: .panic_info, panic_data: CrashPanic{ message: (value.message or { return error('missing message') }).clone(), span: (value.span or { return error('missing span') }).clone() } }
	}
	if value := wire.gpu {
		return CrashServerMessage{ kind: .gpu_info, gpu: gpu_from_wire(&value)! }
	}
	if value := wire.location {
		return CrashServerMessage{ kind: .abort_message_location, location: AbortMessageLocation{ pid: value.pid or { return error('missing pid') }, address: value.address or { return error('missing address') } } }
	}
	if values := wire.updates {
		mut updates := []TagUpdate{}
		for i in 0 .. values.len {
			pair := &values[i]
			if pair.len != 2 || !(*pair)[0].valid || !(*pair)[0].present || !(*pair)[1].valid {
				return error('tag update must be a string/optional-string pair')
			}
			key := (*pair)[0].value.clone()
			value := if (*pair)[1].present { ?string((*pair)[1].value.clone()) } else { none }
			updates << TagUpdate{ key: key, value: value }
		}

		return CrashServerMessage{ kind: .set_tags, updates: updates }
	}
	return error('unknown crash server message')
}

pub fn encode_crash_info(info &CrashInfo) []u8 {
	mut keys := info.tags.keys()
	keys.sort()
	mut tags := []string{}
	for key in keys { tags << '${json2.encode(&key)}:${json2.encode(info.tags[key])}' }
	panic_json := if info.panic != none {
		json2.encode((info.panic or { panic('checked panic') }).clone())
	} else {
		'null'
	}
	dump_json := if info.minidump_error != none {
		json2.encode((info.minidump_error or { panic('checked error') }).clone())
	} else {
		'null'
	}
	abort_json := if info.abort_message != none {
		json2.encode((info.abort_message or { panic('checked abort') }).clone())
	} else {
		'null'
	}
	gpu_json := if info.active_gpu != none {
		json2.encode((info.active_gpu or { panic('checked GPU') }).clone())
	} else {
		'null'
	}
	text := '{"init":${json2.encode(&info.init)},"panic":${panic_json},"minidump_error":${dump_json},"abort_message":${abort_json},"gpus":${json2.encode(&info.gpus)},"active_gpu":${gpu_json},"tags":{${tags.join(',')}}}'
	return text.bytes()
}

pub fn decode_crash_info(bytes &[]u8) !CrashInfo { return json2.decode[CrashInfo](bytes.bytestr()) }

fn encode_tag_value(update &TagUpdate) string {
	if update.value == none { return 'null' }
	return json2.encode((update.value or { panic('checked tag') }).clone())
}
