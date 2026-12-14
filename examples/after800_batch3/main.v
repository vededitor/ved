// SPDX-License-Identifier: Apache-2.0
// Combined imported ownership controls for approved ranks842–861.
// Rust source revision: 1ee5d079e0c70319134f3579db345be210b808bb.
module main

import tooling.deploydocsworkflow
import tooling.workflowsteps
import modules.telemetry.ztracingweb
import modules.agent.acp.acpthreadsubagents
import modules.storage.sqlezmigrations
import modules.terminal.replsshkernel
import sync.arc
import modules.editor.cursorposition
import modules.debugger.debuggerdropdownmenus
import modules.settings.terminalsettings
import modules.terminal.terminalsettingscore
import modules.editor.editorinlineinput
import modules.ui.uiicon
import modules.collaboration.collabextensionsquery
import tooling.cratesiorealclient
import modules.git.sourcehutprovider
import modules.gpui.gpuideferred
import modules.agent.agentglobalskills
import modules.agent.agentskills
import modules.ui.uihighlightedlabel
import modules.editor.editorlinkedranges
import modules.project.lspfoldingranges
import modules.agent.agenttoolpicker
import modules.application.autoupdateui

// #842: tooling/xtask/src/tasks/workflows/deploy_docs.rs
// Imported ownership control: deploydocsworkflow/ownership_fixtures/positive.v.txt
fn check_deploydocsworkflow() ! {
	deps := deploydocsworkflow.Dependencies{linux_xl: 'runner', cloudflare_api_token: 'token', cloudflare_account_id: 'account'}
	job := deploydocsworkflow.Job{}
	copy := job.clone()
	output := workflowsteps.StepOutput{'resolve', 'project'}
	built := deploydocsworkflow.docs_deploy_steps(job, &output, &deps)
	assert built.configuration.steps.len == 4
	assert copy.configuration.steps.len == 0
	assert output.output == 'project' && deps.cloudflare_api_token == 'token'
}

// #843: crates/ztracing/src/web.rs
// Imported ownership control: ztracingweb/ownership_fixtures/positive.v.txt
fn check_ztracingweb() ! {
    layer, reporter := ztracingweb.performance_layer()
    metadata := ztracingweb.SpanMetadata{'editor'.to_owned(), 'layout'.to_owned()}
    layer.on_new_span(1, &metadata)
    assert metadata.name == 'layout'
    drop_owned(reporter)
    layer.on_close(1)
    assert layer.dropped_event_count() == 1
}

// #844: crates/acp_thread/src/subagents.rs
// Imported ownership control: acpthreadsubagents/ownership_fixtures/positive.v.txt
fn check_acpthreadsubagents() ! {
    converted := acpthreadsubagents.update_from_v1(acpthreadsubagents.UpdateV1{
        session_id: 'child'.to_owned()
        title: acpthreadsubagents.reported('Title'.to_owned())
        cwd: acpthreadsubagents.reported('/worktree'.to_owned())
    }) or { panic(err) }
    mut association := acpthreadsubagents.SubagentAssociation{}
    association.apply(&converted)
    drop_owned(converted)
    assert association.title or { '' } == 'Title'
    dirs := association.effective_work_dirs(none) or { panic('missing directories') }
    drop_owned(association)
    assert dirs.ordered_paths == ['/worktree']
}

// #845: crates/sqlez/src/migrations.rs
// Imported ownership control: sqlezmigrations/ownership_fixtures/positive.v.txt
fn batch3_sqlezmigrations_format_sql(query_text &string) !string { return query_text.clone() }
fn check_sqlezmigrations() ! {
	connection := sqlezmigrations.open_memory(batch3_sqlezmigrations_format_sql) or { panic(err) }
	mut policy := sqlezmigrations.RejectChanges{}
	domain := 'fixture'.to_owned()
	migrations := ['CREATE TABLE data(id INTEGER)'.to_owned()]
	connection.migrate(&domain, &migrations, mut policy) or { panic(err) }
	connection.migrate(&domain, &migrations, mut policy) or { panic(err) }
	assert domain == 'fixture' && migrations.len == 1
	observer := connection.close_observer()
	assert observer.load() == 0
}

// #846: crates/repl/src/kernels/ssh_kernel.rs
// Imported ownership control: replsshkernel/ownership_fixtures/positive.v.txt
struct Batch3ReplsshkernelHost {}
fn batch3_replsshkernel_release(id u64) {}
fn (host &Batch3ReplsshkernelHost) project_client(id u64) arc.Arc[replsshkernel.NativeLease] { return replsshkernel.handle(3, batch3_replsshkernel_release) }
fn (host &Batch3ReplsshkernelHost) project_remote_client(id u64) []arc.Arc[replsshkernel.NativeLease] { return []arc.Arc[replsshkernel.NativeLease]{} }
fn (host &Batch3ReplsshkernelHost) project_remote_id(id u64) ?u64 { return none }
fn (mut host Batch3ReplsshkernelHost) new_kernel_task() replsshkernel.NativeLease { return replsshkernel.NativeLease{10, batch3_replsshkernel_release} }
fn check_replsshkernel() ! {
    mut host := Batch3ReplsshkernelHost{}
    project := replsshkernel.handle(1, batch3_replsshkernel_release)
    weak := project.downgrade()
    task := replsshkernel.new_kernel(replsshkernel.SshRemoteKernelSpecification{name: 'python'.to_owned()}, '/work'.to_owned(), project, replsshkernel.handle(2, batch3_replsshkernel_release), mut host)
    drop_owned(task)
    assert weak.upgrade() == none
    document := replsshkernel.parse_connection_file('{"shell_port":1234,"custom":18446744073709551615}') or { panic(err) }
    assert document.port('shell_port') or { 0 } == 1234
    encoded := document.pretty_json()
    assert encoded.contains('18446744073709551615')
}

// #847: crates/go_to_line/src/cursor_position.rs
// Imported ownership control: cursorposition/ownership_fixtures/positive.v.txt
fn batch3_cursorposition_release(_ u64) {}
fn check_cursorposition() ! {
	workspace := cursorposition.resource(1,batch3_cursorposition_release)
	weak := workspace.downgrade()
	cursor := cursorposition.new_cursor(&workspace)
	drop_owned(workspace)
	assert weak.upgrade() == none
	assert cursor.position() == none
	delimiter := ':'
	rendered := cursor.render(true,.long,&delimiter)
	assert rendered.buttons.len == 0
}

// #848: crates/debugger_ui/src/dropdown_menus.rs
// Imported ownership control: debuggerdropdownmenus/ownership_fixtures/positive.v.txt
fn batch3_debuggerdropdownmenus_release(_ u64) {}
fn check_debuggerdropdownmenus() ! {
	leaf:=debuggerdropdownmenus.entity(7,batch3_debuggerdropdownmenus_release)
	weak:=leaf.downgrade()
	entry:=debuggerdropdownmenus.SessionListEntry{leaf:leaf.clone()}
	drop_owned(leaf)
	assert entry.leaf.get().id==7
	drop_owned(entry)
	assert weak.upgrade()==none
}

// #849: crates/terminal/src/terminal_settings.rs
// Imported ownership control: terminalsettingscore/ownership_fixtures/positive.v.txt
fn check_terminalsettingscore() ! {
	shell := terminalsettings.Shell{kind: .with_arguments, program: 'fish', args: ['-l'], title_override: 'terminal'}
	copy := shell.clone()
	converted := terminalsettingscore.settings_shell_to_task_shell(shell)
	assert converted.program == 'fish' && converted.args == ['-l']
	assert copy.program == 'fish'
	assert terminalsettingscore.cursor_shape_from(.hollow) == .hollow
}

// #850: crates/editor/src/inline_input.rs
// Imported ownership control: editorinlineinput/ownership_fixtures/positive.v.txt
fn batch3_editorinlineinput_release(_ u64) {}
fn check_editorinlineinput() ! {
	preview := editorinlineinput.InlineInputPreview{text: 'first\nsecond\nthird'.clone()}
	shown := preview.display_text(2)
	assert shown.text == 'first\nsecond\n… +1 more line' && shown.height_in_lines == 3
	input := editorinlineinput.handle(1, batch3_editorinlineinput_release)
	retained := input.clone()
	block := editorinlineinput.render_inline_input_block(input, []editorinlineinput.RenderedPreview{})
	assert retained.strong_count() == 2
	drop_owned(block)
	assert retained.strong_count() == 1
}

// #851: crates/ui/src/components/icon.rs
// Imported ownership control: uiicon/ownership_fixtures/positive.v.txt
fn check_uiicon() ! {
	icon := uiicon.from_path('icons/retained.svg'.clone())
	weak := icon.source_weak()
	copy := icon.clone()
	first := icon.size(uiicon.IconSize{kind: .small}).render(&uiicon.Theme{})
	second := copy.render(&uiicon.Theme{})
	assert first.source.get().path == 'icons/retained.svg'
	assert second.size_rems == 1 && first.size_rems == 0.875
	drop_owned(first)
	assert second.source.strong_count() == 1
	drop_owned(second)
	assert weak.upgrade() == none
}

// #852: crates/collab/src/db/queries/extensions.rs
// Imported ownership control: collabextensionsquery/ownership_fixtures/positive.v.txt
fn check_collabextensionsquery() ! {
	extension := collabextensionsquery.Extension{external_id: 'extension', name: 'Name'}
	copy := extension.clone()
	version := collabextensionsquery.ExtensionVersion{version: '1.0.0', authors: 'A, B'}
	metadata := collabextensionsquery.metadata_from_extension_and_version(extension, version)
	assert metadata.manifest.authors == ['A', 'B']
	assert copy.name == 'Name'
}

// #853: tooling/crates_io_client/src/real_crates_io_client.rs
// Imported ownership control: cratesiorealclient/ownership_fixtures/positive.v.txt
fn batch3_cratesiorealclient_released() arc.Weak[cratesiorealclient.SharedTransport] {
	client := cratesiorealclient.new(cratesiorealclient.shared_transport(cratesiorealclient.MissingTransport{}), cratesiorealclient.api_token('token'))
	return client.transport_weak()
}
fn check_cratesiorealclient() ! {
	throttle := cratesiorealclient.new_throttle()
	assert throttle.reserve(0) == 0
	assert throttle.reserve(0) == cratesiorealclient.min_request_interval
	weak := batch3_cratesiorealclient_released()
	assert weak.upgrade() == none
}

// #854: crates/git_hosting_providers/src/providers/sourcehut.rs
// Imported ownership control: sourcehutprovider/ownership_fixtures/positive.v.txt
fn check_sourcehutprovider() ! {
	provider := sourcehutprovider.public_instance()
	text := 'git@git.sr.ht:~owner/repo.git'.to_owned()
	remote := provider.parse_remote_url(&text) or { panic('remote') }
	copy := remote.clone()
	first := provider.build_permalink(remote, sourcehutprovider.BuildPermalinkParams{sha: 'abc', path: 'file.rs'})
	second := provider.build_commit_permalink(&copy, sourcehutprovider.BuildCommitPermalinkParams{sha: 'def'})
	assert first.str().contains('repo.git/tree/abc')
	assert second.str().contains('repo.git/commit/def')
	assert text.contains('~owner')
	assert copy.repo == 'repo.git'
	assert provider.name() == 'SourceHut'
}

// #855: crates/gpui/src/elements/deferred.rs
// Imported ownership control: gpuideferred/ownership_fixtures/positive.v.txt
fn batch3_gpuideferred_layout(id u64, mut window gpuideferred.Window, mut app gpuideferred.App) gpuideferred.LayoutId { return id + 3 }
fn batch3_gpuideferred_release(id u64) {}
fn check_gpuideferred() ! {
    mut window := gpuideferred.Window{offset: gpuideferred.Point{2, 4}}
    mut app := gpuideferred.App{}
    mut owner := gpuideferred.deferred(gpuideferred.AnyElement{native_id: 5, layout: batch3_gpuideferred_layout, release: batch3_gpuideferred_release}).priority(3)
    assert owner.request_layout(mut window, mut app) == 8
    owner.prepaint(mut window)
    owner.paint()
    assert window.draws.len == 1
    assert window.draws[0].priority == 3
}

// #856: crates/agent/src/global_skills.rs
// Imported ownership control: agentglobalskills/ownership_fixtures/positive.v.txt
fn check_agentglobalskills() ! {
	project := agentglobalskills.Project{resource: arc.new(agentglobalskills.NativeResource{})}
	task := agentglobalskills.load_remote_global_skills(&project)
	results := task.wait()
	assert results.len == 1
	item := &results[0]
	if item is agentskills.SkillLoadError {
		assert item.path == '~/.agents/skills'
		assert item.message.ends_with('project has no remote server')
	} else { assert false }
	path := agentglobalskills.GlobalSkillPath{path: '/skills/one'.clone()}
	assert path.into_descendant() or { panic('missing path') } == '/skills/one'
}

// #857: crates/ui/src/components/label/highlighted_label.rs
// Imported ownership control: uihighlightedlabel/ownership_fixtures/positive.v.txt
fn check_uihighlightedlabel() ! {
	label := uihighlightedlabel.new_label('a\tb'.clone(),[0,2]).single_line()
	assert *label.text() == 'a␉b'
	assert *label.highlight_indices() == [0,4]
	style := uihighlightedlabel.default_text_style()
	rendered := label.render(&style,&uihighlightedlabel.Theme{})
	assert rendered.text == 'a␉b' && rendered.highlights.len == 2
}

// #858: crates/editor/src/linked_editing_ranges.rs
// Imported ownership control: editorlinkedranges/ownership_fixtures/positive.v.txt
fn check_editorlinkedranges() ! {
    snapshot := editorlinkedranges.BufferSnapshot{text: 'abcdef'.to_owned(), anchor_offsets: {u64(1): 1, 2: 4, 3: 2, 4: 3}}
    range := editorlinkedranges.AnchorRange{editorlinkedranges.Anchor{1}, editorlinkedranges.Anchor{2}}
    mut cache := editorlinkedranges.LinkedEditingRanges{by_buffer: {u64(5): [editorlinkedranges.RangeGroup{range, [range]}]}}
    found := cache.get(5, editorlinkedranges.AnchorRange{editorlinkedranges.Anchor{3}, editorlinkedranges.Anchor{4}}, &snapshot) or { panic('missing match') }
    cache.clear()
    assert found.siblings.len == 1
    text := editorlinkedranges.shared_text('owned'.to_owned())
    other := text.clone()
    drop_owned(text)
    assert other.get().value == 'owned'
}

// #859: crates/project/src/lsp_store/folding_ranges.rs
// Imported ownership control: lspfoldingranges/ownership_fixtures/positive.v.txt
fn batch3_lspfoldingranges_release(id u64) {}
fn check_lspfoldingranges() ! {
    owner := lspfoldingranges.buffer(1, batch3_lspfoldingranges_release)
    other := owner.clone()
    drop_owned(owner)
    assert other.get().id == 1
    mut data := lspfoldingranges.FoldingRangeData{
        ranges: {u64(1): [lspfoldingranges.LspFoldingRange{collapsed_text: 'owned'.to_owned()}]}
        fetched_servers: {u64(1): true}
    }
    independent := data.clone()
    data.evict(none)
    assert independent.ranges[1][0].collapsed_text or { '' } == 'owned'
}

// #860: crates/agent_ui/src/agent_configuration/tool_picker.rs
// Imported ownership control: agenttoolpicker/ownership_fixtures/positive.v.txt
fn batch3_agenttoolpicker_release(_ u64) {}
fn check_agenttoolpicker() ! {
	parent:=agenttoolpicker.resource(1,batch3_agenttoolpicker_release)
	picker:=agenttoolpicker.resource(2,batch3_agenttoolpicker_release)
	fs:=agenttoolpicker.resource(3,batch3_agenttoolpicker_release)
	weak:=fs.downgrade()
	name:=arc.new('read'.clone())
	weak_name:=name.downgrade()
	mut delegate:=agenttoolpicker.builtin_delegate_shared([name],fs,'p',agenttoolpicker.ProfileSettings{},&parent)
	retained:=weak_name.upgrade() or {panic('original shared name was not retained')}
	assert *retained.get()=='read'
	drop_owned(retained)
	result:=delegate.update_matches('read',&picker).compute()
	assert delegate.apply_matches(result,&picker)
	assert delegate.match_count()==1 && delegate.can_select(0)
	row:=delegate.render_match(0,true) or {panic('missing row')}
	assert row.label=='read' && row.selected
	drop_owned(delegate)
	assert weak.upgrade()==none
	assert weak_name.upgrade()==none
	assert row.label=='read'
}

// #861: crates/auto_update_ui/src/auto_update_ui.rs
// Imported ownership control: autoupdateui/ownership_fixtures/positive.v.txt
fn batch3_autoupdateui_release_native(_ u64) {}
fn batch3_autoupdateui_released_workspace() autoupdateui.WeakHandle {
	workspace := autoupdateui.new_handle(7, .workspace, batch3_autoupdateui_release_native)
	copy := workspace.clone()
	assert copy.id() == 7 && copy.native().kind == .workspace
	return workspace.downgrade()
}
fn check_autoupdateui() ! {
	weak := batch3_autoupdateui_released_workspace()
	assert weak.upgrade() == none
	version := autoupdateui.Version{major: 1, minor: 22, pre: 'preview.1', build: 'sha'}
	assert version.release().str() == '1.22.0'
	failure := autoupdateui.ReleaseNotesError{url: 'https://zed.dev/releases/stable'}
	assert failure.primary_action().kind == .link
}

fn main() {
	check_deploydocsworkflow() or { panic(err) }
	check_ztracingweb() or { panic(err) }
	check_acpthreadsubagents() or { panic(err) }
	check_sqlezmigrations() or { panic(err) }
	check_replsshkernel() or { panic(err) }
	check_cursorposition() or { panic(err) }
	check_debuggerdropdownmenus() or { panic(err) }
	check_terminalsettingscore() or { panic(err) }
	check_editorinlineinput() or { panic(err) }
	check_uiicon() or { panic(err) }
	check_collabextensionsquery() or { panic(err) }
	check_cratesiorealclient() or { panic(err) }
	check_sourcehutprovider() or { panic(err) }
	check_gpuideferred() or { panic(err) }
	check_agentglobalskills() or { panic(err) }
	check_uihighlightedlabel() or { panic(err) }
	check_editorlinkedranges() or { panic(err) }
	check_lspfoldingranges() or { panic(err) }
	check_agenttoolpicker() or { panic(err) }
	check_autoupdateui() or { panic(err) }
	println('After-800 batch 3: 20 imported ownership controls passed.')
}
