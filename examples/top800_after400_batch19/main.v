module main

import modules.ui.componentpreview
import modules.telemetry.crashreporting
import modules.foundation.darwincommand
import modules.debugger.debugstackframes
import tooling.docspreprocessor
import modules.editor.editorscroll
import modules.git.gitstageddiff
import modules.gpui.gpuistyled
import modules.agent.edit_prediction.predictionscorecli
import modules.project.projectsearchquery
import modules.project.projectterminals
import modules.terminal.repleditor
import modules.settings.settingsnumberfield
import sync.arc
import modules.theme.themesettingscore
import modules.workspace.titlebarcollab
import modules.project.trustedworktrees
import modules.gpui.windowa11y
import tooling.workflowsteps

// Rank 401: crates/util/src/command/darwin.rs
fn check_darwincommand() {
	program := 'echo'.repeat(1)
	mut command := darwincommand.new_command(&program)
	argument := 'hello'.repeat(1)
	command.arg(&argument)
	assert *command.get_program() == 'echo'
	args := command.get_args()
	assert args.len == 1 && (*args)[0] == 'hello'
}

// Rank 402: crates/debugger_ui/src/session/running/stack_frame_list.rs
fn check_debugstackframes() {
	value := debugstackframes.StackFrame{ id: 1, name: 'main'.clone(), source: debugstackframes.Source{ path: '/src/main.v'.clone() } }
	absolute := debugstackframes.abs_path_from_stack_frame(&value) or { panic('missing absolute path') }
	assert absolute.get().value == '/src/main.v'
	copy := value.clone()
	assert copy.name == value.name
	session := arc.new(debugstackframes.SessionIdentity{ id: 1, adapter: 'mock'.clone() })
	borrowed := session.get()
	assert borrowed.id == 1
	lease := debugstackframes.Lease{ id: 2 }
	assert lease.id == 2
}

// Rank 403: crates/project/src/terminals.rs
fn projectterminals_inspect(task &projectterminals.SpawnInTerminal) {
	assert task.args.len == 1
}

fn check_projectterminals() {
	task := projectterminals.SpawnInTerminal{ command: 'echo', args: ['hello'] }
	projectterminals_inspect(&task)
	projectterminals_inspect(&task)
}

// Rank 404: crates/settings_ui/src/components/number_field.rs
fn check_settingsnumberfield() {
	mut window := settingsnumberfield.Window{}
	field := settingsnumberfield.new('owned'.to_owned(), settingsnumberfield.unsigned_number(.u64, 9), mut window)
	rendered := field.aria_label('Count'.to_owned()).render(mut window)
	assert rendered.node.role == 'spin_button'
	println('settingsnumberfield ownership positive passed')
}

// Rank 405: crates/component_preview/src/component_preview.rs
fn check_componentpreview() {
	mut host := componentpreview.Host{}
	page := componentpreview.new_page(componentpreview.ComponentMetadata{ id: 'Owned'.to_owned(), name: 'Owned'.to_owned() }, 0)
	node := page.render(mut host)
	assert node.kind == 'vertical'
	println('componentpreview ownership positive passed')
}

// Rank 406: crates/gpui/src/window/a11y.rs
fn check_windowa11y() {
	mut nodes := windowa11y.new_node_builder()
	nodes.begin_frame('Owned'.to_owned())
	mut subtree := windowa11y.new_subtree(0, nodes)
	assert subtree.push_child(2, windowa11y.Node{ label: 'Child'.to_owned() })
	subtree.parent_node().label = 'Parent'.to_owned()
	nodes = subtree.finish()
	update := nodes.finalize()
	assert update.nodes.len == 2
	println('windowa11y ownership positive passed')
}

// Rank 407: crates/title_bar/src/collab.rs
fn check_titlebarcollab() {
	screen := arc.new(titlebarcollab.Screen{ metadata_value: titlebarcollab.ScreenMetadata{ id: 4, label: 'Owned'.to_owned() } })
	weak := screen.downgrade()
	mut host := titlebarcollab.Host{ active_room: 1, rooms: {
		u64(1): titlebarcollab.Room{ id: 1 }
	} }
	titlebarcollab.toggle_screen_sharing(titlebarcollab.ScreenRequest{ source: screen.clone() }, mut host)
	titlebarcollab.run_screen_tasks(mut host)
	assert host.rooms[1].shared_screen_id == ?u64(4)
	assert weak.upgrade() != none
	println('titlebarcollab ownership positive passed')
}

// Rank 408: crates/theme_settings/src/settings.rs
fn check_themesettingscore() {
	settings := themesettingscore.ThemeSettings{ ui_font: themesettingscore.Font{ family: 'Owned'.to_owned() } }
	name := settings.agent_ui_font_family()
	assert *name == 'Owned'
	original := arc.new(themesettingscore.Theme{ name: 'Example' })
	result := settings.apply_theme_overrides(original.clone(), &themesettingscore.ThemeAdapters{})
	assert arc.ptr_eq(&original, &result)
	println('themesettingscore ownership positive passed')
}

// Rank 409: crates/docs_preprocessor/src/main.rs
fn check_docspreprocessor() {
	resources := docspreprocessor.Resources{ manifest: docspreprocessor.ActionManifest{ actions: [docspreprocessor.ActionDef{ name: 'action'.to_owned(), human_name: 'A'.to_owned() }] } }
	name := 'action'
	action := resources.find_action_by_name(&name) or { panic('missing') }
	assert action.human_name == 'A'
	mut book := docspreprocessor.Book{ items: [docspreprocessor.BookItem{ kind: .chapter, chapter: docspreprocessor.Chapter{ name: 'Owned'.to_owned(), path: 'owned.md'.to_owned(), content: '---\ntitle: Owned\n---\n{#action action}'.to_owned() } }] }
	mut issues := []docspreprocessor.PreprocessorError{}
	docspreprocessor.handle_frontmatter(mut book, mut issues)
	docspreprocessor.template_and_validate_actions(mut book, &resources, mut issues)
	assert book.items[0].chapter.content.contains('<code class="hljs">A</code>')
	assert resources.manifest.actions[0].name == 'action'
	assert issues.len == 0
	path := '/docs/./page.html'.to_owned()
	root := '/docs'.to_owned()
	relative := docspreprocessor.pretty_path(&path, &root)
	assert *relative == 'page.html'
	assert path == '/docs/./page.html'
}

// Rank 410: crates/editor/src/scroll.rs
fn check_editorscroll() {
	mut context := editorscroll.EditorContext{}
	mut manager := editorscroll.new_scroll_manager(&context)
	owner := editorscroll.new_shared_anchor(editorscroll.SharedScrollAnchor{})
	manager.set_shared_scroll_anchor(owner.clone())
	assert owner.strong_count() == 2
	manager.set_hovered_scroll_thumb_axis(.horizontal, mut context)
	state := manager.active_scrollbar_state() or { panic('missing') }
	manager.set_dragged_scroll_thumb_axis(.vertical, mut context)
	assert state.axis == .horizontal
	assert state.thumb_state == .hovered
	assert manager.dragging_scrollbar_axis() or { editorscroll.Axis.horizontal } == .vertical
	assert owner.read().scroll_anchor.offset.x == 0
}

// Rank 411: tooling/xtask/src/tasks/workflows/steps.rs
fn check_workflowsteps() {
	name := 'test'.to_owned()
	command := 'echo build'.to_owned()
	step := workflowsteps.named_bash(&name, &command)
	assert name == 'test'
	assert command == 'echo build'
	assert step.run == 'echo build'
}

// Rank 412: crates/project/src/search.rs
fn check_projectsearchquery() {
	query := projectsearchquery.text('needle'.to_owned(), projectsearchquery.QueryOptions{}) or { panic(err) }
	view := query.as_str()
	content := 'needle and needle'.to_owned()
	assert query.search_str(&content).len == 2
	assert *view == 'needle'
	assert content == 'needle and needle'
}

// Rank 414: crates/repl/src/repl_editor.rs
fn repleditor_observe(value &repleditor.Editor) { println(value.id) }

fn check_repleditor() {
	value := repleditor.Editor{ id: 7 }
	repleditor_observe(&value)
	repleditor_observe(&value)
}

// Rank 415: crates/edit_prediction_cli/src/score.rs
fn check_predictionscorecli() {
	files := [predictionscorecli.RelatedFile{ path: 'project/file'.to_owned() }]
	options := predictionscorecli.ContextOptions{}
	filtered := predictionscorecli.filtered_related_files(&files, &options)
	assert files.len == 1 && filtered.len == 1
	clone := files.clone()
	assert clone[0].path == files[0].path
}

// Rank 416: crates/git_ui/src/staged_diff.rs
fn gitstageddiff_inspect(value &gitstageddiff.Subscription) {
	assert value.id == 1
}

fn check_gitstageddiff() {
	value := gitstageddiff.Subscription{ id: 1 }
	gitstageddiff_inspect(&value)
	gitstageddiff_inspect(&value)
}

// Rank 419: crates/project/src/trusted_worktrees.rs
fn trustedworktrees_observe(value &trustedworktrees.TrustedWorktreesStore) {
	println(value.has_restricted_worktrees(1))
}

fn check_trustedworktrees() {
	value := trustedworktrees.new_store([]trustedworktrees.DbPaths{})
	trustedworktrees_observe(&value)
	trustedworktrees_observe(&value)
}

// Rank 423: crates/crashes/src/crashes.rs
fn check_crashreporting() {
	client := arc.new(crashreporting.Client{ id: 1 })
	mut env := crashreporting.Environment{}
	crashreporting.set_tag(&client, 'sentry[tags][phase]', 'startup'.to_owned(), mut env)
	assert client.strong_count() == 1
	mut server := crashreporting.new_server('/logs'.to_owned())
	server.on_message(0, env.packets[0].data.clone())
	assert server.tags['sentry[tags][phase]'] == 'startup'
	println('crashreporting ownership positive passed')
}

// Rank 425: crates/gpui/src/styled.rs
fn check_gpuistyled() {
	mut style := gpuistyled.new().font_family('Owned'.to_owned()).flex()
	style.text_style().font_weight = f32(500)
	assert style.refinement.text.font_weight or { 0 } == 500
	result := style.truncate()
	assert result.refinement.text.white_space or { panic('missing') } == .nowrap
	println('gpuistyled ownership positive passed')
}

fn main() {
	check_darwincommand()
	check_debugstackframes()
	check_projectterminals()
	check_settingsnumberfield()
	check_componentpreview()
	check_windowa11y()
	check_titlebarcollab()
	check_themesettingscore()
	check_docspreprocessor()
	check_editorscroll()
	check_workflowsteps()
	check_projectsearchquery()
	check_repleditor()
	check_predictionscorecli()
	check_gitstageddiff()
	check_trustedworktrees()
	check_crashreporting()
	check_gpuistyled()
	println('All 18 batch 19 ownership checks passed')
}
