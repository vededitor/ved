// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the final nine files after rank 300.
// Native services are represented by local release callbacks only.
module main

import modules.platform.linux.x11.x11clipboard
import modules.editor.outlinepicker
import modules.gpui.gpuikeymap
import modules.agent.listdirectorytool
import modules.vim.vimrepeat
import modules.sandbox.windowspsec
import modules.platform.ios.ioswindow
import modules.platform.web.webwindow
import modules.agent.rulesskillsmigration
import modules.project.lsplogstore as native

fn release_smoke(id u64) {
	assert id > 0
}

struct OutlineRelease {}

fn (mut release OutlineRelease) release(id u64) {
	assert id == 11
}

fn smoke_clipboard() {
	bytes := [u8(1), 0, 0, 0, 0x78, 0x56, 0x34, 0x12, 0xff]
	assert x11clipboard.parse_formats(&bytes) == [u32(1), 0x12345678]
	data := x11clipboard.ClipboardData{ bytes: 'hello 雪'.bytes(), format: 42 }
	copied := data.clone()
	assert copied.bytes == data.bytes && copied.format == 42
	failure := x11clipboard.unknown('conversion stopped')
	assert failure.debug() == 'Unknown { .. } - "Unknown error while interacting with the clipboard: conversion stopped"'
}

fn smoke_outline() {
	mut owner := outlinepicker.new_native_handle(11, OutlineRelease{})
	weak := owner.downgrade()
	mut shared := owner.clone()
	assert shared.get().id == 11 && owner.strong_count() == 2
	owner.drop()
	assert shared.strong_count() == 1
	shared.drop()
	assert weak.upgrade() == none
	assert outlinepicker.name() == 'outline view'
}

fn match_keystrokes(left &gpuikeymap.Keystroke, right &gpuikeymap.Keystroke) bool {
	return left.key == right.key && left.modifiers == right.modifiers
}

fn smoke_keymap() {
	bindings := [
		gpuikeymap.KeyBinding{ action: gpuikeymap.Action{ type_id: 1, name: 'default' }, keystrokes: [gpuikeymap.Keystroke{ key: 'x' }], meta: u32(2) },
		gpuikeymap.KeyBinding{ action: gpuikeymap.Action{ kind: .no_action }, keystrokes: [gpuikeymap.Keystroke{ key: 'x' }], meta: u32(1) },
		gpuikeymap.KeyBinding{ action: gpuikeymap.Action{ type_id: 2, name: 'user' }, keystrokes: [gpuikeymap.Keystroke{ key: 'x' }], meta: u32(0) },
	]
	mut keymap := gpuikeymap.new_keymap(bindings, gpuikeymap.KeymapAdapters{ should_match: match_keystrokes })
	input := [gpuikeymap.Keystroke{ key: 'x' }]
	contexts := []gpuikeymap.KeyContext{}
	matches, pending := keymap.bindings_for_input(&input, &contexts)
	assert matches.len == 1 && !pending
	assert matches.binding(0).action.name == 'user'
	assert keymap.version().value == 1
	keymap.clear()
	assert keymap.version().value == 2 && keymap.bindings().len == 0
	assert matches.binding(0).action.name == 'user'
}

fn smoke_directory() {
	tool := listdirectorytool.new(native.new_entity(12, release_smoke))
	assert listdirectorytool.kind() == .read
	assert tool.initial_title(listdirectorytool.Input{ path: 'lib' }) == "List the `lib` directory's contents"
	entries := [
		listdirectorytool.SkillEntry{ display: 'z.md' },
		listdirectorytool.SkillEntry{ display: 'beta', is_dir: true },
		listdirectorytool.SkillEntry{ display: 'a.md' },
		listdirectorytool.SkillEntry{ display: 'alpha', is_dir: true },
	]
	path := '~/.agents/skills'
	assert listdirectorytool.list_global_skill_directory(&entries, &path) == '# Folders:\nalpha\nbeta\n\n# Files:\na.md\nz.md\n'
	empty := []listdirectorytool.SkillEntry{}
	assert listdirectorytool.list_global_skill_directory(&empty, &path) == '~/.agents/skills is empty.\n'
}

fn smoke_vim_repeat() {
	palette := vimrepeat.command(.show_character_palette)
	insert := vimrepeat.command(.insert_after)
	assert !vimrepeat.should_replay(&palette) && vimrepeat.should_replay(&insert)
	event := vimrepeat.action_event(insert)
	equivalent := vimrepeat.repeatable_insert(&event) or { panic('missing repeatable insertion') }
	assert equivalent.kind() == .insert_before
	replayer := vimrepeat.new()
	weak := replayer.downgrade()
	second := replayer.clone()
	assert replayer.owner_count() == 2
	vimrepeat.stop(second)
	assert replayer.owner_count() == 1
	vimrepeat.stop(replayer)
	assert weak.upgrade() == none
}

fn smoke_windows_policy() ! {
	path := 'C:\\work'
	paths := windowspsec.PolicyPaths{ read_write: [windowspsec.native_path(&path)] }
	bytes := windowspsec.encode_spec(&paths, windowspsec.NetworkAccess{ kind: .localhost_port, port: 4242 })!
	view := windowspsec.verified_root(&bytes)!
	assert view.read_write_paths()! == ['C:\\work']
	assert bytes[4..8].bytestr() == 'PSEC'
	encoded := windowspsec.encode_base64(&bytes)
	assert windowspsec.decode_base64(&encoded)! == bytes
}

fn smoke_ios_window() {
	assert ioswindow.layer_class() == .ca_metal_layer
	mut owner := ioswindow.native_handle(13, release_smoke)
	weak := owner.downgrade()
	mut handler := ioswindow.input_handler(owner.clone(), 8)
	owner.drop()
	assert handler.lease().id == 13
	handler.drop()
	assert weak.upgrade() == none
	reference := ioswindow.WindowReference{}
	assert reference.upgrade() == none
}

fn smoke_web_window() {
	controls := webwindow.browser_window_controls()
	assert controls.fullscreen && !controls.maximize && !controls.minimize && !controls.window_menu
	mut owner := webwindow.native_handle(14, release_smoke)
	weak := owner.downgrade()
	mut shared := owner.clone()
	assert owner.owner_count() == 2 && shared.id() == 14
	owner.release()
	assert shared.owner_count() == 1 && shared.id() == 14
	shared.release()
	assert weak.upgrade() == none
	lifecycle := webwindow.new_lifecycle(.open)
	copied := lifecycle.clone()
	assert copied.get() == .open && lifecycle.get() == .open
	active := webwindow.new_active_window(u64(14))
	assert active.get() == ?u64(14)
}

fn smoke_rules_to_skills() {
	title := ' Review & Tests! '
	name := rulesskillsmigration.slugify_skill_name(&title) or { panic('missing skill name') }
	assert name == 'review-and-tests'
	body := '\u2003Follow the project conventions.\n'
	file := rulesskillsmigration.format_skill_file(&name, &body)
	assert file == '---\nname: review-and-tests\ndescription: (no description)\ndisable-model-invocation: true\n---\n\nFollow the project conventions.\n'
	rules := [rulesskillsmigration.RuleText{ title: 'Review', body: body }]
	assert rulesskillsmigration.format_default_rules_section(&rules) == '## Review\n\nFollow the project conventions.'
	assert rulesskillsmigration.MigrationResult{}.is_empty()
}

fn main() {
	smoke_clipboard()
	smoke_outline()
	smoke_keymap()
	smoke_directory()
	smoke_vim_repeat()
	smoke_windows_policy() or { panic(err) }
	smoke_ios_window()
	smoke_web_window()
	smoke_rules_to_skills()
	println('batch9: all 9 module smoke groups passed')
}
