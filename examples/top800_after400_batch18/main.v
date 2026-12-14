// SPDX-License-Identifier: Apache-2.0
// Combined imported ownership controls for top800 ranks after 400, batch 18.
// Rust source revision: 1ee5d079e0c70319134f3579db345be210b808bb.
module main

// Keep imports in source rank order. Upstream V 076d37f reports a spurious
// messages[0] move when predictionanthropic is imported before predictionsynthesis.
// The same ownership flags, calls, and assertions pass with the wrapper first.
import modules.remote.wsltransport
import modules.gpui.gpuiinteractive
import modules.ui.markdownhtmlparser
import modules.git.gitbranchmode
import modules.agent.edit_prediction.predictionsynthesis
import modules.gpui.gpuiimage
import sync.arc
import modules.debugger.debuggerconsole
import modules.gpui.gpuiappcontext
import modules.git.gitblameui
import modules.agent.acp.acptools
import modules.project.projectimagestore
import modules.platform.graphics.wgpucontext
import modules.git.gitsolodiff
import modules.platform.web.webplatform
import modules.editor.debuggerhover
import modules.agent.edit_prediction.predictionanthropic
import modules.llm.providers.anthropicclient
import modules.agent.edit_prediction.predictionmetricscli
import modules.extensions.extensioncard
import modules.workspace.tabswitcher
import modules.gpui.gpuicolor

// #427: crates/remote/src/transport/wsl.rs
// Imported ownership control: wsltransport/ownership_fixtures/positive_command.v.txt
fn batch18_wsltransport_owned_wsl_path_task() wsltransport.OutputTask {
	options := wsltransport.WslConnectionOptions{ distro_name: 'Ubuntu'.to_owned(), user: 'developer'.to_owned() }
	path := '\\\\?\\C:\\project dir\\file'.to_owned()
	return options.abs_windows_path_to_wsl_path(&path)
}

fn check_wsltransport() ! {
	task := batch18_wsltransport_owned_wsl_path_task()
	assert task.commands.len == 2
	assert task.commands[0].args == ['--user', 'developer', '--distribution', 'Ubuntu', '--cd',
		'~', '--exec', 'wslpath', '-u', 'C:/project dir/file']
	assert '--exec' !in task.commands[1].args
	options := wsltransport.WslConnectionOptions{ distro_name: 'Ubuntu'.to_owned() }
	program := 'echo'.to_owned()
	args := ['hello world'.to_owned()]
	command := wsltransport.wsl_command_impl(&options, &program, &args, true)
	assert command.args.last() == 'hello world'
	assert options.distro_name == 'Ubuntu' && program == 'echo' && args[0] == 'hello world'
}

// #429: crates/gpui/src/interactive.rs
// Imported ownership control: gpuiinteractive/ownership_fixtures/positive.v.txt
fn check_gpuiinteractive() ! {
	owner := gpuiinteractive.ExternalPaths{ values: ['owned'.clone()] }
	borrowed := owner.paths()
	assert (*borrowed)[0] == 'owned'
	assert owner.paths().len == 1
	event := gpuiinteractive.KeyDownEvent{ keystroke: gpuiinteractive.Keystroke{ key: 'a'.clone() } }
	input := event.to_platform_input()
	assert input.kind_name() == 'key_down'
	assert (input.keyboard_event() or { panic('key') }).kind_name() == 'key_down'
}

// #431: crates/markdown/src/html/html_parser.rs
// Imported ownership control: markdownhtmlparser/ownership_fixtures/positive_image.v.txt
fn check_markdownhtmlparser() ! {
	mut image := markdownhtmlparser.new_image('image.png'.to_owned(), markdownhtmlparser.SourceRange{ start: 1, end: 12 })
	alt := 'owned description'.to_owned()
	image.set_alt_text(alt.clone())
	assert alt == 'owned description'
	assert image.alt_text or { panic('missing alt') } == 'owned description'
	node := markdownhtmlparser.HtmlNode{ kind: .element, name: 'p', children: [markdownhtmlparser.HtmlNode{ kind: .text, contents: 'text'.to_owned() }] }
	mut output := []markdownhtmlparser.ParsedHtmlElement{}
	markdownhtmlparser.parse_html_node(markdownhtmlparser.SourceRange{ end: 4 }, &node, mut output, markdownhtmlparser.default_context())
	assert output.len == 1
	assert node.children[0].contents == 'text'
}

// #433: crates/git_ui/src/git_panel/branch_mode.rs
// Imported ownership control: gitbranchmode/ownership_fixtures/ownership_positive.v.txt
fn check_gitbranchmode() ! {
	mut base := gitbranchmode.new_branch_base()
	assert base.is_resolving() && base.needs_lookup()
	held := base.default_lookup.clone()
	assert held.strong_count() == 2
	base.default_branch = gitbranchmode.DefaultBranch{ kind: .found, name: 'main'.to_owned() }
	assert base.effective() == ?string('main')
	assert !base.needs_lookup_to_decide()
	weak := held.downgrade()
	upgraded := weak.upgrade() or { panic('lost shared lookup') }
	assert upgraded.strong_count() == 3
}

// #435: crates/edit_prediction_cli/src/synthesize.rs
// Imported ownership control: predictionsynthesis/ownership_fixtures/positive_parser.v.txt
fn check_predictionsynthesis() ! {
	diff := '--- a/a.py\n+++ b/a.py\n@@ -1 +1 @@\n-before\n+after'.to_owned()
	hunks := predictionsynthesis.split_into_hunks(&diff)
	assert hunks.len == 1 && diff.contains('-before')
	path := predictionsynthesis.extract_file_from_hunk(&hunks[0]) or { panic('missing path') }
	assert path == 'a.py'
	text := 'one\ntwo\nthree'.to_owned()
	excerpt, offset := predictionsynthesis.extract_cursor_excerpt(&text, 4)!
	assert excerpt == text && offset == 4
}

// #436: crates/gpui/src/elements/img.rs
// Imported ownership control: gpuiimage/ownership_fixtures/positive.v.txt
fn batch18_gpuiimage_release(_ u64) {}

fn check_gpuiimage() ! {
	owner := gpuiimage.handle(8, batch18_gpuiimage_release)
	copy := owner.clone()
	assert owner.id() == copy.id()
	source := gpuiimage.source_render(arc.new(gpuiimage.RenderImage{ frames: [gpuiimage.Frame{ size: gpuiimage.Size{2, 1}, pixels: [u8(2)] }] }))
	retained := source.clone()
	assert retained.renders[0].get().render_size(0).width == 2
	assert source.renders[0].get().frame_count() == 1
}

// #439: crates/debugger_ui/src/session/running/console.rs
// Imported ownership control: debuggerconsole/ownership_fixtures/ownership_positive.v.txt
fn check_debuggerconsole() ! {
	owner := arc.new(debuggerconsole.Identity{ id: 1 })
	request := debuggerconsole.OutputRequest{ console: owner.downgrade(), session: owner.clone(), token: 7 }
	copied := request.clone()
	assert copied.token == request.token && owner.strong_count() == 3
	text := 'res'
	range := debuggerconsole.replace_range_for_completion(&text, debuggerconsole.Anchor{ offset: 3 }, 'result'.bytes(), &debuggerconsole.Snapshot{ text: text })
	assert range.start.offset == 0
}

// #440: crates/gpui/src/app/context.rs
// Imported ownership control: gpuiappcontext/ownership_fixtures/positive.v.txt
fn batch18_gpuiappcontext_consume_app(app gpuiappcontext.App) {
	assert app.owner.payload() == unsafe { nil }
}

fn batch18_gpuiappcontext_consume(view gpuiappcontext.Entity) {
	assert view.id == 1
}

fn check_gpuiappcontext() ! {
	app := gpuiappcontext.new_app(gpuiappcontext.empty_handle(), gpuiappcontext.Bindings{})
	view := gpuiappcontext.entity(1, 11, gpuiappcontext.empty_handle())
	weak := view.downgrade()
	cx := gpuiappcontext.new_context(&app, view.downgrade())
	batch18_gpuiappcontext_consume_app(app)
	assert cx.entity_id() == 1
	app_view := cx.deref()
	assert app_view.owner.payload() == unsafe { nil }
	retained := cx.entity()
	assert retained.id == 1 && weak.is_alive()
	batch18_gpuiappcontext_consume(retained)
	drop_owned(cx)
	assert app_view.owner.payload() == unsafe { nil }
	batch18_gpuiappcontext_consume_app(app_view)
	batch18_gpuiappcontext_consume(view)
	assert !weak.is_alive()
}

// #441: crates/git_ui/src/blame_ui.rs
// Imported ownership control: gitblameui/ownership_fixtures/ownership_positive.v.txt
fn check_gitblameui() ! {
	owner := arc.new(gitblameui.Identity{ id: 1 })
	request := gitblameui.OpenRequest{ repository: owner.clone(), workspace: owner.downgrade(), path: 'a'.clone(), revision: 'abcdef'.clone() }
	copied := request.clone()
	assert request.path == copied.path && owner.strong_count() == 3
}

// #444: crates/acp_tools/src/acp_tools.rs
// Imported ownership control: acptools/ownership_fixtures/ownership_positive.v.txt
fn check_acptools() ! {
	owner := acptools.identity(7)
	first := acptools.ActiveConnection{ agent_id: 'Agent'.to_owned(), connection: owner.clone() }
	second := first.clone()
	assert owner.strong_count() == 3
	assert second.agent_id == 'Agent'
	value := acptools.JsonValue{ kind: .object_, object: {
		'message': acptools.json_string('text'.to_owned())
	} }
	cloned := value.clone()
	assert cloned.object['message'].text == 'text'
	id := acptools.RequestId{ number: '18446744073709551615' }
	assert id.display() == '18446744073709551615'
}

// #445: crates/project/src/image_store.rs
// Imported ownership control: projectimagestore/ownership_fixtures/positive.v.txt
fn batch18_projectimagestore_make_image() projectimagestore.ImageEntity {
	return projectimagestore.new_image(projectimagestore.image_id(1) or { panic(err) }, arc.new(projectimagestore.File{ path: 'owned'.clone() }), arc.new(projectimagestore.Image{ content: [u8(1)] }), none)
}

fn check_projectimagestore() ! {
	image := batch18_projectimagestore_make_image()
	weak := image.downgrade()
	copy := weak.upgrade() or { panic('dropped') }
	snapshot := copy.snapshot()
	assert snapshot.file.get().path == 'owned'
	assert image.snapshot().image.get().content == [u8(1)]
}

// #446: crates/gpui_wgpu/src/wgpu_context.rs
// Imported ownership control: wgpucontext/ownership_fixtures/positive.v.txt
fn check_wgpucontext() ! {
	state := wgpucontext.new_device_error_state()
	retained := state.clone()
	mut first := wgpucontext.ErrorCursor{}
	mut second := wgpucontext.ErrorCursor{}
	state.record('owned error'.clone())
	if value := state.observe_error(mut first) {
		assert value.message == 'owned error'
	} else {
		assert false
	}
	if value := retained.observe_error(mut second) {
		assert value.message == 'owned error'
	} else {
		assert false
	}
	assert state.observe_error(mut first) == none
	assert state.owners() == 2
}

// #447: crates/git_ui/src/solo_diff_view.rs
// Imported ownership control: gitsolodiff/ownership_fixtures/ownership_positive.v.txt
fn batch18_gitsolodiff_pending() gitsolodiff.OpenTask {
	owner := arc.new(gitsolodiff.Identity{ id: 9 })
	return gitsolodiff.OpenTask{ state: .pending, request: [gitsolodiff.OpenRequest{ project: owner.clone(), repository: owner.clone(), workspace: owner, path: 'a'.clone(), project_path: 'project/a'.clone() }] }
}

fn check_gitsolodiff() ! {
	task := batch18_gitsolodiff_pending()
	assert task.request[0].workspace.get().id == 9
	assert task.request[0].workspace.strong_count() == 3
}

// #448: crates/gpui_web/src/platform.rs
// Imported ownership control: webplatform/ownership_fixtures/positive.v.txt
fn batch18_webplatform_release(_ u64) {}

fn check_webplatform() ! {
	owner := webplatform.handle(8, batch18_webplatform_release)
	other := owner.clone()
	assert owner.owners() == 2 && other.id() == 8
	assert webplatform.cursor_css(.closed_hand) == 'grabbing'
}

// #454: crates/editor/src/debugger_hover.rs
// Imported ownership control: debuggerhover/ownership_fixtures/ownership_positive.v.txt
fn check_debuggerhover() ! {
	view := debuggerhover.new_view(debuggerhover.HoverData{ root: debuggerhover.Variable{ name: 'a'.clone() } }, []arc.Weak[debuggerhover.Identity]{}, arc.new(debuggerhover.Identity{ id: 1 }))
	tree := debuggerhover.render(&view, &debuggerhover.Theme{})
	assert tree.children[0].kind == 'Scalar'
	assert view.nodes.len == 1
}

// #455: crates/edit_prediction_cli/src/anthropic_client.rs
// Imported ownership control: predictionanthropic/ownership_fixtures/positive_request.v.txt
fn check_predictionanthropic() ! {
	model := 'claude'.to_owned()
	messages := [anthropicclient.Message{ role: .user, content: [anthropicclient.RequestContent{ kind: .text, text: 'owned prompt'.to_owned() }] }]
	hash := predictionanthropic.request_hash(&model, 8192, &messages, none)
	request := predictionanthropic.completion_request(&model, 8192, messages)
	assert model == 'claude' && hash.len == 16
	assert request.messages[0].content[0].text == 'owned prompt'
	assert request.max_tokens == 8192 && request.tools.len == 0
}

// #456: crates/edit_prediction_metrics/src/main.rs
// Imported ownership control: predictionmetricscli/ownership_fixtures/positive_patch.v.txt
fn check_predictionmetricscli() ! {
	args := predictionmetricscli.new_arguments(['base.txt'.to_owned()])
	flag := '--base'
	value := args.string_arg(0, &flag)!
	assert value.text == 'base.txt'
	base := 'before\n'.to_owned()
	patch := '@@ -1 +1 @@\n-before\n+after\n'.to_owned()
	assert predictionmetricscli.apply_patch_to_excerpt(&base, &patch, 0, none)! == 'after\n'
	assert base == 'before\n' && patch.contains('-before')
}

// #457: crates/extensions_ui/src/components/extension_card.rs
// Imported ownership control: extensioncard/ownership_fixtures/ownership_positive.v.txt
fn check_extensioncard() ! {
	manifest := arc.new(extensioncard.Manifest{ id: arc.new('id'.clone()), version: arc.new('1'.clone()) })
	card := extensioncard.manifest(manifest, &extensioncard.ExtensionStatus{}, .installed)
	rendered := extensioncard.render(card)
	assert rendered.card.actions[0].label == 'Uninstall'
}

// #459: crates/tab_switcher/src/tab_switcher.rs
// Imported ownership control: tabswitcher/ownership_fixtures/ownership_positive.v.txt
fn check_tabswitcher() ! {
	pane := arc.new(tabswitcher.Identity{ id: 1 })
	item := arc.new(tabswitcher.Identity{ id: 2 })
	original := tabswitcher.TabMatch{ pane: pane.downgrade(), item: item.clone(), detail: 1 }
	copied := original.clone()
	assert copied.item.get().id == original.item.get().id
	assert item.strong_count() == 3 && pane.strong_count() == 1
}

// #460: crates/gpui/src/color.rs
// Imported ownership control: gpuicolor/ownership_fixtures/ownership_positive.v.txt
fn check_gpuicolor() ! {
	text := '#f09'.clone()
	color := gpuicolor.parse_rgba(&text) or { panic(err) }
	assert text == '#f09'
	copy := color
	assert color == copy
	serialized := color.serialize()
	retained := serialized.clone()
	moved := serialized
	assert retained == moved && moved.value == '#ff0099ff'
	mut pixels := [u8(64), 32, 16, 128]
	gpuicolor.swap_rgba_pa_to_bgra(mut pixels)
	assert pixels == [u8(31), 63, 127, 128]
}

fn main() {
	check_wsltransport() or { panic(err) }
	check_gpuiinteractive() or { panic(err) }
	check_markdownhtmlparser() or { panic(err) }
	check_gitbranchmode() or { panic(err) }
	check_predictionsynthesis() or { panic(err) }
	check_gpuiimage() or { panic(err) }
	check_debuggerconsole() or { panic(err) }
	check_gpuiappcontext() or { panic(err) }
	check_gitblameui() or { panic(err) }
	check_acptools() or { panic(err) }
	check_projectimagestore() or { panic(err) }
	check_wgpucontext() or { panic(err) }
	check_gitsolodiff() or { panic(err) }
	check_webplatform() or { panic(err) }
	check_debuggerhover() or { panic(err) }
	check_predictionanthropic() or { panic(err) }
	check_predictionmetricscli() or { panic(err) }
	check_extensioncard() or { panic(err) }
	check_tabswitcher() or { panic(err) }
	check_gpuicolor() or { panic(err) }
	println('Batch 18: 20 imported ownership controls passed.')
}
