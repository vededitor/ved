module main

import modules.debugger.debuggernewprocess
import modules.debugger.debuggervariablelist
import modules.editor.editorcompletions
import modules.extensions.extensionsui
import modules.remote.headlessproject
import modules.workspace.panegroup
import modules.remote.remoteservercore
import modules.sandbox.sandboxnet
import modules.settings.settingscontent
import modules.search.textfinderdelegate

struct SmokeClassifier {}

fn (_ &SmokeClassifier) is_word(value rune) bool {
	return (value >= `a` && value <= `z`) || (value >= `A` && value <= `Z`)
		|| (value >= `0` && value <= `9`) || value == `_`
}

// This executable links all declarations from the ten production modules.
// Pure source algorithms run here; per-module tests exercise typed adapters.
fn main() {
	request := debuggernewprocess.DebugRequest{ kind: .launch, program: '/tmp/zed' }
	debugger := 'lldb'
	assert debuggernewprocess.suggested_label(&request, &debugger, false) == 'zed (lldb)'
	boolean := 'True'
	empty_hint := ''
	assert debuggervariablelist.syntax_token_for_value(&boolean, &empty_hint, false) == 'boolean'
	assert extensionsui.category_provides(.themes) == .themes
	rebuild_json := '{"extension_id":"example"}'
	rebuild := extensionsui.rebuild_dev_extension_from_json(&rebuild_json) or { panic(err) }
	assert (rebuild.extension_id or { panic('extension id') }) == 'example'
	assert headlessproject.prompt_to_proto(.warning) == .warning
	assert panegroup.SplitDirection.left.opposite() == .right
	direction_json := '"up"'
	assert (panegroup.split_direction_from_json(&direction_json) or { panic(err) }) == .up
	assert remoteservercore.is_new_version('1.2.3', '1.2.3')
	assert !remoteservercore.is_new_version('1.2.3-alpha', '1.2.3')
	address := sandboxnet.SocketAddress{ ip: sandboxnet.ipv4(127, 0, 0, 1), port: 8080 }
	bytes := sandboxnet.encode_address(address)
	decoded := sandboxnet.decode_address(&bytes) or { panic('socket address') }
	assert decoded.port == 8080 && decoded.ip == address.ip
	pixels := settingscontent.pixel_setting(12.25)
	assert pixels.str() == '12.25'
	assert textfinderdelegate.name() == 'text finder'
	text := 'first\nsecond'
	point := textfinderdelegate.point_for_offset(&text, 8)
	assert point.row == 1 && point.column == 2
	classifier := editorcompletions.SnippetClassifier(SmokeClassifier{})
	prefix := 'foo::bar'
	assert editorcompletions.snippet_candidate_suffixes(&prefix, &classifier) == ['bar', ':bar',
		'::bar', 'foo::bar']
	println('All ten batch11 production modules linked; pure behavior checks passed.')
}
