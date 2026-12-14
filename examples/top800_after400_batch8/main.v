// SPDX-License-Identifier: GPL-3.0-or-later
// Fresh combined execution of the twenty batch-eight ownership positive controls.
module main

import modules.agent.acp.acpsessionupdates
import modules.agent.agentconnections
import modules.llm.apikeystate
import modules.workspace.applicationmenu
import modules.theme.fallbackthemes
import modules.agent.fetchtool
import modules.agent.globalskillpaths
import modules.gpui.gpuianchored
import modules.gpui.gpuinativeview
import modules.theme.iconthemeselector
import modules.llm.providers.languagemodelsinit
import modules.language.languagerunnable
import modules.editor.mousecontextmenu
import modules.git.multidiffview
import modules.agent.edit_prediction.predictionudiff
import modules.agent.edit_prediction.splitdataset
import modules.storage.sqlezstatement
import modules.agent.subagentcard
import sync.arc
import modules.vim.vimmark
import modules.workspace.workspacetasks

// Ownership positive control: gpuinativeview/ownership_fixtures/positive_owned_window.v.txt
fn gpuinativeview_into_id(window gpuinativeview.Window) u64 { return window.handle }
fn check_gpuinativeview() ! {
    window := gpuinativeview.Window{handle: 17}
    assert gpuinativeview_into_id(window) == 17
    mut platform := gpuinativeview.MissingPlatform{}
    mut other := gpuinativeview.Window{handle: 19}
    if _ := gpuinativeview.new(voidptr(1), mut other, mut platform) { assert false } else { assert err.msg().contains('cannot show native views') }
}

// Ownership positive control: predictionudiff/ownership_fixtures/positive_borrow.v.txt
fn check_predictionudiff() ! {
	opened := predictionudiff.opened_buffers({'file': arc.new(predictionudiff.BufferHandle{1})})
	path := 'file'
	first := opened.get(&path) or { panic('missing') }
	mut iterator := opened.buffers()
	second := iterator.next() or { panic('missing') }
	assert arc.ptr_eq(first, second)
	assert first.get().id == 1
	assert iterator.next() == none
}

// Ownership positive control: globalskillpaths/ownership_fixtures/positive_borrow.v.txt
fn check_globalskillpaths() ! {
	scope := globalskillpaths.Scope{home: '/home/test'.to_owned()}
	path := '~/.agents/skills/a'.to_owned()
	resolved := scope.resolve_lexical_global_skill_path(&path) or { panic('missing') }
	assert resolved == '/home/test/.agents/skills/a'
	assert path == '~/.agents/skills/a'
	assert scope.global_skills_dir() == '/home/test/.agents/skills'
}

// Ownership positive control: languagerunnable/ownership_fixtures/positive_borrow.v.txt
fn check_languagerunnable() ! {
	capture := languagerunnable.RunnableMatchCapture{kind: .named, capture_name: 'suite'.to_owned()}
	name := capture.name() or { panic('missing') }
	assert *name == 'suite'
	assert !capture.is_run()
	buffer := languagerunnable.BufferSnapshot{text: 'text'.to_owned()}
	mut iterator := languagerunnable.runnable_ranges(&buffer, languagerunnable.Range{0, 4})
	assert iterator.next() == none
	assert buffer.text == 'text'
}

// Ownership positive control: splitdataset/ownership_fixtures/positive_borrow.v.txt
fn check_splitdataset() ! {
	text := 'train=80%'
	value := splitdataset.parse_split_spec(&text) or { panic(err) }
	items := [value]
	assert splitdataset.compute_split_counts(&items, 10) or { panic(err) } == [8]
	assert items[0].path == 'train'
	lines := ['a'.to_owned(), 'b'.to_owned()]
	groups := splitdataset.group_lines(&lines, .none)
	assert lines == ['a', 'b'] && groups.len == 2
}

// Ownership positive control: workspacetasks/ownership_fixtures/positive.v.txt
fn workspacetasks_release(_ u64) {}
fn workspacetasks_consume(owner workspacetasks.Resource) { assert owner.id() == 41 }
fn check_workspacetasks() ! {
    owner := workspacetasks.resource(41, workspacetasks_release)
    workspacetasks_consume(owner.clone())
    assert owner.id() == 41
}

// Ownership positive control: gpuianchored/ownership_fixtures/positive_borrow.v.txt
fn check_gpuianchored() ! {
	element := gpuianchored.position(gpuianchored.anchored(), gpuianchored.Point{5, 10})
	children := gpuianchored.Bounds{size: gpuianchored.Size{20, 30}}
	first := element.fitted_bounds(children, gpuianchored.Bounds{}, gpuianchored.Size{100, 100}, 0)
	second := element.fitted_bounds(children, gpuianchored.Bounds{}, gpuianchored.Size{100, 100}, 0)
	assert first == second
	assert element.id() == none
}

// Ownership positive control: subagentcard/ownership_fixtures/positive.v.txt
fn subagentcard_consume(card subagentcard.SubagentCardState) { assert card.title(none) == 'owned' }
fn check_subagentcard() ! {
    card := subagentcard.SubagentCardState{label:'owned'.to_owned()}
    subagentcard_consume(card.clone())
    assert card.title(none) == 'owned'
}

// Ownership positive control: applicationmenu/ownership_fixtures/positive.v.txt
fn applicationmenu_release(_ u64) {}
fn applicationmenu_consume(owner applicationmenu.Handle) { assert owner.id() == 41 }
fn check_applicationmenu() ! {
    owner := applicationmenu.handle(41, applicationmenu_release)
    applicationmenu_consume(owner.clone())
    assert owner.id() == 41
}

// Ownership positive control: agentconnections/ownership_fixtures/positive_retained_project.v.txt
fn agentconnections_release(_ u64) {}
fn agentconnections_retain_project() arc.Arc[agentconnections.Project] {
    store := agentconnections.new(arc.new(agentconnections.Project{id: 7, lease: agentconnections.NativeLease{id: 7, release: agentconnections_release}}), []agentconnections.NativeLease{})
    return store.project()
}
fn check_agentconnections() ! { project := agentconnections_retain_project(); assert project.get().id == 7 }

// Ownership positive control: fallbackthemes/ownership_fixtures/positive_shared.v.txt
fn check_fallbackthemes() ! {
	theme := fallbackthemes.zed_default_dark()
	shared := theme.styles.syntax.clone()
	assert arc.ptr_eq(&shared, &theme.styles.syntax)
	assert shared.get().highlights.len == 43
	assert theme.name == 'One Dark'
}

// Ownership positive control: languagemodelsinit/ownership_fixtures/positive_shared.v.txt
fn check_languagemodelsinit() ! {
	settings := languagemodelsinit.Settings{disable_ai: true, openai_compatible: ['custom'.to_owned()]}
	assert languagemodelsinit.ai_disabled(&settings)
	assert settings.openai_compatible[0] == 'custom'
	client := arc.new(languagemodelsinit.Client{
		http: arc.new(languagemodelsinit.HttpClient{identity: 1})
		credentials: arc.new(languagemodelsinit.CredentialsProvider{identity: 2})
	})
	copy := client.clone()
	assert arc.ptr_eq(&client, &copy)
	assert client.strong_count() == 2
}

// Ownership positive control: apikeystate/ownership_fixtures/positive_clone.v.txt
fn check_apikeystate() ! {
    text := 'secret'.to_owned()
    key := apikeystate.from_env('KEY', &text)
    other := key.clone()
    assert *key.key() == 'secret'
    assert *other.key() == 'secret'
    assert text == 'secret'
}

// Ownership positive control: multidiffview/ownership_fixtures/positive.v.txt
fn multidiffview_release(_ u64) {}
fn multidiffview_consume(owner multidiffview.Resource) { assert owner.id() == 41 }
fn check_multidiffview() ! {
    owner := multidiffview.resource(41, multidiffview_release)
    multidiffview_consume(owner.clone())
    assert owner.id() == 41
}

// Ownership positive control: acpsessionupdates/ownership_fixtures/positive_move.v.txt
fn check_acpsessionupdates() ! {
    mut pending := acpsessionupdates.PendingSessionUpdates{}
    pending.begin(acpsessionupdates.RequestId{integer: 1})
    notification := acpsessionupdates.InboundSessionNotification{session_id: 'session'.to_owned()}
    assert pending.stage(notification, 1) == none
    id := acpsessionupdates.RequestId{integer: 1}
    session_id := 'session'
    values := pending.take(&id, &session_id) or { panic(err) }
    assert values.len == 1 && values[0].session_id == 'session'
}

// Ownership positive control: fetchtool/ownership_fixtures/positive_move.v.txt
fn fetchtool_cancel(_ u64) {}
fn check_fetchtool() ! {
    tool := fetchtool.new(arc.new(fetchtool.HttpClient{id: 1}))
    url := 'example.invalid'.to_owned()
    assert fetchtool.normalize_url(&url) == 'https://example.invalid'
    assert url == 'example.invalid'
    task := tool.run(fetchtool.ToolInput{url: url}, fetchtool.TaskLease{id: 1, cancel: fetchtool_cancel})
    _ = task
}

// Ownership positive control: mousecontextmenu/ownership_fixtures/positive.v.txt
fn mousecontextmenu_release(_ u64) {}
fn mousecontextmenu_consume(owner mousecontextmenu.Resource) { assert owner.id() == 41 }
fn check_mousecontextmenu() ! {
    owner := mousecontextmenu.resource(41, mousecontextmenu_release)
    mousecontextmenu_consume(owner.clone())
    assert owner.id() == 41
}

// Ownership positive control: iconthemeselector/ownership_fixtures/positive.v.txt
fn iconthemeselector_release(_ u64) {}
fn iconthemeselector_consume(owner iconthemeselector.Resource) { assert owner.id() == 41 }
fn check_iconthemeselector() ! {
    owner := iconthemeselector.resource(41, iconthemeselector_release)
    iconthemeselector_consume(owner.clone())
    assert owner.id() == 41
}

// Ownership positive control: vimmark/ownership_fixtures/positive_borrow.v.txt
fn vimmark_inspect(mark &vimmark.PathMark) int { return mark.points.len }
fn check_vimmark() ! {
	path := arc.new('/file'.to_owned())
	mark := vimmark.PathMark{path: path.clone(), points: [vimmark.Point{1, 2}]}
	assert vimmark_inspect(&mark) == 1
	assert vimmark_inspect(&mark) == 1
	assert arc.ptr_eq(&path, &mark.path)
	assert path.strong_count() == 2
}

// Ownership positive control: sqlezstatement/ownership_fixtures/positive_borrow.v.txt
fn check_sqlezstatement_1() ! {
	connection := sqlezstatement.open_memory() or { panic(err) }
	query := "SELECT 'hello'"
	mut statement := sqlezstatement.prepare(&connection, &query) or { panic(err) }
	assert statement.step()! == .row
	text := sqlezstatement.into_column(statement.column_text(0)!)
	assert statement.step()! == .done
	assert text == 'hello'
	assert connection.can_write()
}

// Ownership positive control: sqlezstatement/ownership_fixtures/positive_column_escape.v.txt
fn sqlezstatement_2_retained_text() !sqlezstatement.ColumnSnapshot[string] {
	connection := sqlezstatement.open_memory()!
	query := "SELECT 'hello'"
	mut statement := sqlezstatement.prepare(&connection, &query)!
	assert statement.step()! == .row
	return statement.column_text(0)
}
fn sqlezstatement_2_retained_blob() !sqlezstatement.ColumnSnapshot[[]u8] {
	connection := sqlezstatement.open_memory()!
	query := "SELECT x'010203'"
	mut statement := sqlezstatement.prepare(&connection, &query)!
	assert statement.step()! == .row
	return statement.column_blob(0)
}
fn check_sqlezstatement_2() ! {
	text := sqlezstatement_2_retained_text()!
	bytes := sqlezstatement_2_retained_blob()!
	assert text.value == 'hello'
	assert bytes.value == [u8(1), 2, 3]
}

fn main() {
	check_gpuinativeview()!
	check_predictionudiff()!
	check_globalskillpaths()!
	check_languagerunnable()!
	check_splitdataset()!
	check_workspacetasks()!
	check_gpuianchored()!
	check_subagentcard()!
	check_applicationmenu()!
	check_agentconnections()!
	check_fallbackthemes()!
	check_languagemodelsinit()!
	check_apikeystate()!
	check_multidiffview()!
	check_acpsessionupdates()!
	check_fetchtool()!
	check_mousecontextmenu()!
	check_iconthemeselector()!
	check_vimmark()!
	check_sqlezstatement_1()!
	check_sqlezstatement_2()!
	println('All twenty batch-eight ownership controls passed.')
}
