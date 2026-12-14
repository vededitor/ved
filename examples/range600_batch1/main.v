module main

import modules.gpui.gpuiutil
import modules.language.languages.jsonlanguage
import modules.platform.common.rodioext
import modules.agent.edit_prediction.bm25context
import tooling.compliancegithub
import modules.telemetry.etwtracing
import modules.debugger.dapprotoconversions as dap
import modules.agent.edit_prediction.predictionprogress
import modules.text.multibufferanchor
import modules.text.multibuffertransaction
import modules.terminal.terminalpersistence as terminal
import modules.gpui.pathbuilder
import modules.workspace.workspacepersistencemodel as workspace

// Each selected port has one executed public-API control. Native integration
// remains in the typed adapters documented by the individual modules.
struct DeferredMessage implements Owned {
	text string
}

fn (mut action DeferredMessage) run() {
	assert action.text == 'owned deferred action'
}

fn check_gpuiutil() {
	command := gpuiutil.new_std_command('sh'.to_owned(), false)
	assert *command.program() == 'sh' && command.flags() == 0
	assert gpuiutil.canonical_float_bits(f32(-0.0)) == 0
	guard := gpuiutil.defer_call(DeferredMessage{'owned deferred action'.to_owned()})
	drop_owned(guard)
}

fn check_jsonlanguage() {
	mut items := [jsonlanguage.CompletionItem{ label: '"dark"' },
		jsonlanguage.CompletionItem{ label: 'true' }]
	jsonlanguage.unquote_filter_texts(mut items)
	assert items[0].filter_text or { '' } == 'dark'
	assert items[1].filter_text == none
	server := '/node/server'
	binary := jsonlanguage.language_server_binary('/node'.to_owned(),
		jsonlanguage.server_binary_arguments(&server))
	assert *binary.path() == '/node'
	assert *binary.args() == ['/node/server', '--stdio']
}

fn check_rodioext() {
	mut source := rodioext.take_samples(rodioext.samples([f32(1), 2, 3], 1, 3), 2)
	assert source.next() or { 0 } == 1
	assert source.next() or { 0 } == 2
	assert source.next() == none
}

fn check_bm25context() {
	index := bm25context.index_from_documents([bm25context.Document{
		relative_path:    'owned.rs'.to_owned()
		row_range:        bm25context.RowRange{0, 1}
		term_frequencies: {
			'alpha': 1
		}
		len:              1
	}])
	assert index.document(0).relative_path == 'owned.rs'
	terms := {
		'alpha': 1.0
	}
	root := 'repo'
	results := index.search(&terms, &root, 9)
	assert results[0].path == 'repo/owned.rs' && results[0].order == 9
	query := bm25context.Query{ active_path: 'owned.rs'.to_owned() }
	job := bm25context.disk_job(query, 10)
	assert job.next_order == 10
	first := bm25context.entity(7)
	second := first.clone()
	weak := first.downgrade()
	drop_owned(first)
	assert second.id() == 7 && second.strong_count() == 1
	drop_owned(second)
	assert weak.upgrade() == none
}

fn check_compliancegithub() {
	repository := compliancegithub.zed_repository()
	assert *repository.owner() == 'zed-industries' && *repository.name() == 'zed'
	review := compliancegithub.PullRequestReview{
		user: compliancegithub.some(compliancegithub.GithubUser{ login: 'reviewer'.to_owned() })
	}
	{
		login := review.author_login() or { panic('missing author') }
		assert *login == 'reviewer'
	}
	updated := compliancegithub.with_body(review, 'approved'.to_owned())
	assert *(updated.body() or { panic('missing body') }) == 'approved'
	data := compliancegithub.into_data(compliancegithub.GraphQLResponse[string]{
		data: compliancegithub.some('owned response'.to_owned())
	}) or { panic(err) }
	assert data == 'owned response'
}

fn check_etwtracing() {
	profile := etwtracing.heap_tracing_profile(u32(1234))
	assert profile.contains('<HeapProcessId Value="1234"/>')
	assert profile.contains('<FileCompression Value="true"/>')
	without_pid := etwtracing.heap_tracing_profile(none)
	assert without_pid.contains('Base="Heap.Verbose.Memory"')
	assert !without_pid.contains('<HeapProcessId Value=')
}

fn check_dapprotoconversions() {
	value := dap.Thread{ id: -7, name: 'worker'.to_owned() }
	wire := value.to_proto()
	assert wire.id == -7 && wire.name == 'worker'
	restored := dap.thread_from_proto(wire)
	assert restored.id == -7 && restored.name == 'worker'
	converted := dap.vec_to_proto[dap.Thread, dap.DapThread]([
		dap.Thread{ name: 'first'.to_owned() },
		dap.Thread{ name: 'second'.to_owned() },
	], dap.thread_to_wire)
	assert converted[0].name == 'first' && converted[1].name == 'second'
}

fn check_predictionprogress() {
	text := 'example'.to_owned()
	borrowed := predictionprogress.truncate_to_visible_width(&text, 3)
	assert *borrowed == 'exa'
	shortened := predictionprogress.truncate_with_ellipsis(&text, 5)
	assert *shortened.view() == 'exam…'
	assert text == 'example'
	assert predictionprogress.Step.qa.label() == 'QA'
	assert predictionprogress.format_duration(60000) == '1.0m'
}

fn check_multibufferanchor() {
	snapshot := multibufferanchor.snapshot_without_native([multibufferanchor.PathKey{23}], []multibufferanchor.BufferState{},
		[]multibufferanchor.DiffState{}, []multibufferanchor.Excerpt{},
		multibufferanchor.Point{})
	weak := snapshot.downgrade()
	anchor := multibufferanchor.in_buffer(0, multibufferanchor.TextAnchor{2, 17, .left})
	target := anchor.seek_target(&snapshot)
	assert snapshot.strong_count() == 2
	drop_owned(snapshot)
	assert target.kind == .missing && target.path_key().token == 23
	drop_owned(target)
	assert weak.upgrade() == none
}

fn check_multibuffertransaction() {
	mut history := multibuffertransaction.default_history()
	id := history.start_transaction(multibuffertransaction.Instant{1}) or { panic('start') }
	mut entries := multibuffertransaction.transaction_set()
	entries.insert(7, multibuffertransaction.TransactionId{11, 0})
	assert history.end_transaction(multibuffertransaction.Instant{10}, entries)
	copied := history.transaction(id) or { panic('snapshot') }
	assert copied.buffer_count() == 1
	assert (copied.buffer_transaction(7) or { panic('native id') }).value == 11
	removed := history.forget(id) or { panic('forget') }
	assert removed.id == id && history.undo_count() == 0
	assert copied.buffer_count() == 1
}

fn check_terminalpersistence() {
	pane := terminal.SerializedPane{
		children:     [u64(3), 7]
		active_item:  7
		pinned_count: 1
	}
	group := terminal.pane_group(pane)
	retained_group := group.clone()
	panel := terminal.split_panel(group)
	assert panel.items.group.pane.active_item == ?u64(7)
	assert retained_group.pane.children == [u64(3), 7]
	assert (terminal.deserialize_axis('vertical') or { panic(err) }).serialize() == 'vertical'
	assert terminal.migrations().len == 4
}

fn check_pathbuilder() {
	first := pathbuilder.path_from_curves([
		pathbuilder.curve_line(pathbuilder.Point{}, pathbuilder.Point{1, 2}),
	], .even_odd)
	second := first.clone()
	weak := first.downgrade()
	assert first.curves().len == 1 && second.strong_count() == 2
	drop_owned(first)
	assert second.curves().len == 1 && second.even_odd()
	drop_owned(second)
	assert weak.upgrade() == none
	mut dashes := [f32(2), 3, 4]
	builder := pathbuilder.fill().dash_array(&dashes)
	dashes[0] = 99
	assert *builder.dash_values() == [f32(2), 3, 4, 2, 3, 4]
}

fn check_workspacepersistencemodel() {
	saved := workspace.pane_group(workspace.new_pane([
		workspace.new_item('Terminal'.to_owned(), 7, true, false),
		workspace.new_item('Editor'.to_owned(), 9, false, true),
	], true, 1))
	retained := saved.clone()
	assert saved.pane.children[0].kind.strong_count() == 2
	drop_owned(saved)
	assert *retained.pane.children[0].kind.view() == 'Terminal'
	assert retained.pane.children[0].kind.strong_count() == 1
	opened := workspace.pane_group(workspace.new_pane([
		workspace.new_item('Terminal'.to_owned(), 7, true, false),
	], true, 1))
	merged := retained.with_panes_opened_while_restoring(opened)
	assert merged.kind == .group && merged.children.len == 2
	assert merged.children[0].pane.children.len == 1
	assert merged.children[0].pane.children[0].item_id == 9
	assert *merged.children[0].pane.children[0].kind.view() == 'Editor'
	assert !merged.children[0].pane.active && merged.children[0].pane.pinned_count == 0
	assert merged.children[1].pane.active && merged.children[1].pane.children[0].item_id == 7
}

fn main() {
	check_gpuiutil()
	check_jsonlanguage()
	check_rodioext()
	check_bm25context()
	check_compliancegithub()
	check_etwtracing()
	check_dapprotoconversions()
	check_predictionprogress()
	check_multibufferanchor()
	check_multibuffertransaction()
	check_terminalpersistence()
	check_pathbuilder()
	check_workspacepersistencemodel()
	println('All thirteen selected rank-600–700 ownership controls passed.')
}
