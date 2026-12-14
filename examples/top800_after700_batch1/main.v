// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership controls for twenty translations strictly after rank 700.
module main

import modules.agent.acp.acpsubmission
import modules.application.aionboarding
import modules.application.autoupdatehelper
import modules.ui.buttonlike
import modules.agent.contextlistener
import modules.editor.creasemap
import modules.gpui.datatableexample
import modules.gpui.exampleeditor
import tooling.extensionbump
import modules.platform.web.helloweb
import modules.network.httpproxy
import modules.ui.iconbutton
import modules.theme.icontheme
import modules.terminal.kerneloptions
import modules.agent.edit_prediction.mercuryprediction
import modules.terminal.nativekernel
import modules.ui.pickerwindowcontrols
import modules.project.projecttaskstore
import sync.arc
import modules.agent.terminalinlineassistant
import modules.agent.terminaltooleval
import modules.theme.themesettings
import tooling.xtaskgpui

// Ownership positive control: kerneloptions/ownership_fixtures/positive.v.txt
fn check_kerneloptions() {
	mut delegate := kerneloptions.new_delegate([kerneloptions.section('Kernels'),
		kerneloptions.kernel_entry(kerneloptions.KernelSpecification{ key: 'a', kind: .jupyter, name: 'Alpha' }, true)], none, kerneloptions.NoSelectionHandler{})
	_ = delegate.update_matches('ALPHA')
	assert delegate.selected_index() == 1
	row := delegate.render_match(1, true) or { panic('row missing') }
	assert row.title == 'Alpha'
}

// Ownership positive control: iconbutton/ownership_fixtures/positive.v.txt
fn check_iconbutton() {
	theme := buttonlike.Theme{}
	button := iconbutton.new_button('id', 'Check').shape(.square)
	assert button.id().key().len > 0
	rendered := button.render(&theme, iconbutton.FixedIconMetrics{})
	assert rendered.icon.name == 'Check'
}

// Shared text allocation and UTF16 round-trips do not require a native runtime.
fn check_exampleeditor() {
	text := exampleeditor.new_text('A😀é'.to_owned())
	other := text.clone()
	other.set('new😀'.to_owned())
	assert text.read() == 'new😀'
	assert exampleeditor.offset_from_utf16('A😀Z', 3) == 5
	assert exampleeditor.offset_to_utf16('A😀Z', 5) == 3
	assert exampleeditor.previous_boundary('éZ', 3) == 0
	assert exampleeditor.next_boundary('éZ', 0) == 3
}

// Ownership positive control: xtaskgpui/ownership_fixtures/positive.v.txt
fn check_xtaskgpui() {
	text := '[package]\nname = "gpui"\nversion = "0.1.0"\n'
	name := 'gpui'
	version := '0.2.0'
	changed := xtaskgpui.update_crate_package_fields(&text, &name, &version) or { panic(err) }
	assert changed.contains('0.2.0')
	assert text.contains('0.1.0')
	args := xtaskgpui.GpuiArgs{ sha: '0123456789abcdef0123456789abcdef01234567' }
	command := xtaskgpui.GpuiCommand{ kind: .plan, args: args }
	assert command.args.dry_run
}

// Ownership positive control: aionboarding/ownership_fixtures/positive.v.txt
fn check_aionboarding() {
	tree := aionboarding.preview()
	assert tree.children.len == 8
}

// Ownership positive control: mercuryprediction/ownership_fixtures/positive.v.txt
fn check_mercuryprediction() {
	mut app := mercuryprediction.App{}
	first := mercuryprediction.mercury_api_token(mut app)
	second := mercuryprediction.mercury_api_token(mut app)
	assert arc.ptr_eq(&first, &second)
	token := 'token'
	mercuryprediction.set_api_key(&first, &token)
	assert (mercuryprediction.api_key(&second) or { '' }) == 'token'
	mercury := mercuryprediction.new_mercury(mut app)
	mercury.set_payment_required_error(true)
	assert mercury.has_payment_required_error()
}

// Ownership positive control: autoupdatehelper/ownership_fixtures/positive.v.txt
fn check_autoupdatehelper() {
	job := autoupdatehelper.mkdir('old')
	owned_jobs := [job]
	assert owned_jobs[0].name == 'old'
	base := 'app'
	args := ['--user-data-dir'.to_owned(), 'path with spaces'.to_owned()]
	command := autoupdatehelper.zed_launch_command(&base, &args)
	assert command.arguments == args
	assert command.program.ends_with('Zed.exe')
}

// Ownership positive control: themesettings/ownership_fixtures/positive.v.txt
struct ThemesettingsHost {}

fn (_ ThemesettingsHost) initialize_themes(_ themesettings.LoadThemes, mut _ themesettings.ThemeRegistry) ! {}

fn (_ ThemesettingsHost) install_provider(_ themesettings.ThemeSettingsProviderImpl) {}

fn (_ ThemesettingsHost) observe_settings_store_detached() ! {}

fn (_ ThemesettingsHost) update_theme(_ arc.Arc[themesettings.Theme]) {}

fn (_ ThemesettingsHost) update_icon_theme(_ arc.Arc[icontheme.IconTheme]) {}

fn (_ ThemesettingsHost) reset_font_size(_ themesettings.FontKind) {}

fn (_ ThemesettingsHost) set_buffer_font_size(_ f32) {}

fn (_ ThemesettingsHost) refresh_windows() {}

struct ThemesettingsLog {}

fn (_ ThemesettingsLog) error(_ string) {}

fn (_ ThemesettingsLog) warn(_ string) {}

fn check_themesettings() {
	cx := themesettings.App{ settings: themesettings.ThemeSettings{ ui_font: themesettings.Font{ family: 'owned'.to_owned() }, buffer_font: themesettings.Font{ family: 'buffer'.to_owned() } }, runtime: ThemesettingsHost{}, diagnostics: ThemesettingsLog{} }
	assert themesettings.ui_font(&cx).family == 'owned'
	assert themesettings.buffer_font(&cx).family == 'buffer'
	source := themesettings.ThemeFamilyContent{ name: 'Family'.to_owned(), author: 'Author'.to_owned() }
	palettes := themesettings.PaletteProvider(themesettings.MissingPaletteProvider{})
	family := themesettings.refine_theme_family(source, &palettes) or { panic(err) }
	assert family.name == 'Family'
	mut registry := themesettings.ThemeRegistry{}
	registry.insert_family(family)
	assert registry.families[0].author == 'Author'
}

// Ownership positive control: terminaltooleval/ownership_fixtures/positive.v.txt
fn check_terminaltooleval() {
	assertion := terminaltooleval.git_pty_safe('safe')
	copy := assertion.clone()
	input := terminaltooleval.TerminalToolInput{ command: 'git --no-pager log', cd: '/tmp' }
	assert assertion.evaluate(&input).score == 100
	assert copy.evaluate(&input).score == 100
	assert input.command == 'git --no-pager log'
}

// Ownership positive control: projecttaskstore/ownership_fixtures/positive.v.txt
fn check_projecttaskstore() {
	store := projecttaskstore.noop()
	assert store.task_inventory() == none
	buffer := arc.new(projecttaskstore.Buffer{ remote_id: 9 })
	location := projecttaskstore.Location{ buffer: buffer.clone() }
	pending := store.task_context_for_location({
		'ZED_FILE': 'file'
	}, location)
	_ = pending
	assert buffer.get().remote_id == 9
	path := 'tasks.json'.to_owned()
	settings := projecttaskstore.TaskSettingsLocation{ path: &path }
	assert *settings.path == 'tasks.json'
	assert path == 'tasks.json'
}

// Ownership positive control: datatableexample/ownership_fixtures/positive.v.txt
fn check_datatableexample() {
	quote := arc.new(datatableexample.Quote{ name: 'Demo', symbol: 'DD.X', last_done: 110, prev_close: 100 })
	row := datatableexample.new_row(0, quote)
	rendered := row.render()
	assert rendered.cells.len == 24
	assert rendered.cells[1].text == 'DD.X'
}

// Ownership positive control: extensionbump/ownership_fixtures/positive.v.txt
fn check_extensionbump() {
	bindings := extensionbump.WorkflowBindings{}
	workflow := extensionbump.extension_bump(&bindings)
	assert workflow.jobs.len == 4
	tag := extensionbump.StepOutput{ step: 'determine-tag', name: 'tag' }
	token := extensionbump.StepOutput{ step: 'generate-token', name: 'token' }
	step := extensionbump.create_version_tag(&tag, token)
	assert tag.name == 'tag'
	assert step.helper == 'steps.create_ref'
}

// Ownership positive control: creasemap/ownership_fixtures/positive.v.txt
fn check_creasemap() {
	snapshot := creasemap.MultiBufferSnapshot{ host: creasemap.FixedSnapshot{} }
	mut creases := creasemap.new_map(&snapshot)
	ids := creases.insert([creasemap.simple(creasemap.Range[creasemap.Anchor]{}, creasemap.FoldPlaceholder{ text: 'fold'.to_owned() })], &snapshot)
	saved := creases.snapshot()
	creases.remove(ids, &snapshot)
	assert saved.query_row(0, &snapshot) != none
	assert creases.snapshot().creases().len == 0
}

// Ownership positive control: pickerwindowcontrols/ownership_fixtures/positive.v.txt
fn check_pickerwindowcontrols() {
	side := pickerwindowcontrols.Side{ kind: .right_corner, layout: .right }
	before := pickerwindowcontrols.PositionAndShape{ right: 100, bottom: 200, preview: 50 }
	after := side.current_position_and_shape(before, pickerwindowcontrols.Point{ x: 5, y: 7 })
	assert after.right == 105 && after.bottom == 207 && after.preview == 55
	assert side.cursor() == .resize_up_left_down_right
}

// Ownership positive control: terminalinlineassistant/ownership_fixtures/positive.v.txt
fn terminalinlineassistant_retired_fs() arc.Weak[terminalinlineassistant.Fs] {
	fs := arc.new(terminalinlineassistant.Fs{ id: 1 })
	weak := fs.downgrade()
	owner := terminalinlineassistant.new_assistant(fs, arc.new(terminalinlineassistant.PromptBuilder{}))
	assert owner.assist_count() == 0
	return weak
}

fn check_terminalinlineassistant() {
	fs := arc.new(terminalinlineassistant.Fs{})
	owner := terminalinlineassistant.new_assistant(fs.clone(), arc.new(terminalinlineassistant.PromptBuilder{}))
	assert fs.strong_count() == 2
	assert owner.assist_count() == 0
	weak := terminalinlineassistant_retired_fs()
	assert weak.upgrade() == none
}

// Ownership positive control: contextlistener/ownership_fixtures/positive.v.txt
fn check_contextlistener() {
	queue := contextlistener.new_queue[string]()
	clone := queue.clone()
	assert queue.send('value')
	assert (clone.receive() or { '' }) == 'value'
	assert queue.send('next')
	assert (clone.receive() or { '' }) == 'next'
}

// Ownership positive control: httpproxy/ownership_fixtures/positive.v.txt
fn check_httpproxy() {
	method := httpproxy.RequestMethod{ kind: .http, verb: 'GET'.repeat(2) }
	assert *method.as_str() == 'GETGET'
	assert *method.as_str() == 'GETGET'
	cloned := method.clone()
	assert *cloned.as_str() == 'GETGET'
}

// Ownership positive control: acpsubmission/ownership_fixtures/positive.v.txt
fn check_acpsubmission() {
	mut session := acpsubmission.new_session(acpsubmission.SubmissionTransport{ kind: .completion })
	id := session.register(arc.new([acpsubmission.ContentBlock{ kind: 'text', text: 'hello'.to_owned() }]))
	record := session.get(id) or { panic('missing') }
	assert record.is_unsettled()
	assert session.latest_id() or { acpsubmission.SubmissionId{} } == id
}

// Ownership positive control: nativekernel/ownership_fixtures/positive.v.txt
fn check_nativekernel() {
	spec := nativekernel.LocalKernelSpecification{
		name:       'python'
		kernelspec: nativekernel.JupyterKernelspec{
			argv: [
				'python',
				'{connection_file}',
			]
		}
	}
	path := '/tmp/connection.json'
	first := spec.command(&path) or { panic(err) }
	second := spec.command(&path) or { panic(err) }
	assert first.args == second.args
	assert spec.name == 'python' && path == '/tmp/connection.json'
}

// Ownership positive control: helloweb/ownership_fixtures/positive.v.txt
fn check_helloweb() {
	job := helloweb.PrimeJob{ start: 0, end: 100 }
	assert job.execute() == 25
	assert job.end == 100
	query := '?backend=webgpu'.to_owned()
	assert helloweb.requested_backend(&query) == .web_gpu
	assert query.len > 0
}

fn main() {
	check_kerneloptions()
	check_iconbutton()
	check_exampleeditor()
	check_xtaskgpui()
	check_aionboarding()
	check_mercuryprediction()
	check_autoupdatehelper()
	check_themesettings()
	check_terminaltooleval()
	check_projecttaskstore()
	check_datatableexample()
	check_extensionbump()
	check_creasemap()
	check_pickerwindowcontrols()
	check_terminalinlineassistant()
	check_contextlistener()
	check_httpproxy()
	check_acpsubmission()
	check_nativekernel()
	check_helloweb()
	println('All twenty after-700 batch-one ownership controls passed.')
}
