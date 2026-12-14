module main

import modules.gpui.asynccontext
import modules.collaboration.calldiagnostics
import tooling.compliancegit
import modules.agent.contextservertypes
import modules.project.diffbufferlist
import modules.extensions.extensionapi
import modules.git.gitstatus
import modules.debugger.godap
import modules.ui.htmlminifier
import modules.ui.htmlrendering
import modules.editor.inputlatencyui
import modules.settings.languagemodelsettings
import modules.ui.mermaidaccentcolors
import modules.ui.mermaidcss
import modules.ui.pickershape
import modules.gpui.platformkeystroke
import modules.ui.redistributablecolumns
import sync.arc
import modules.application.telemetrylog
import modules.settings.terminalsettings
import modules.workspace.workspacepathlink
import modules.foundation.zedpaths

// htmlminifier/ownership_fixtures/ownership_positive.v.txt
fn htmlminifier_main() {
 mut writer:=htmlminifier.Writer{}
 mut minifier:=htmlminifier.new(&writer,htmlminifier.MinifierOptions{omit_doctype:true,collapse_whitespace:true})
 dom:=htmlminifier.Node{kind:.document,children:[htmlminifier.Node{kind:.text,contents:' hello  world '.to_owned()}]}
 minifier.minify_dom(&dom) or {panic(err)}
 assert writer.text()=='hello world'
 assert dom.children.len==1
}

// contextservertypes/ownership_fixtures/positive.v.txt
fn contextservertypes_main() {
 source := '{"content":[{"type":"text","text":"value"}]}'
 response := contextservertypes.call_tool_response_from_json(&source) or { panic(err) }
 view := response.content[0].text() or { panic('missing text') }
 assert *view == 'value'
 assert response.text_contents() == 'value'
}

// languagemodelsettings/ownership_fixtures/ownership_positive.v.txt
fn languagemodelsettings_main() {
 original := languagemodelsettings.OpenAiAvailableModel{name:'owned'.to_owned(),max_tokens:1}
 copy := original.clone()
 assert copy.name == original.name
 defaults := languagemodelsettings.compatible_capabilities_default()
 assert defaults.tools
}

// redistributablecolumns/ownership_fixtures/ownership_positive.v.txt
fn redistributablecolumns_main() {
 state := redistributablecolumns.new(1,[redistributablecolumns.Length{kind:.fraction,value:1}],[redistributablecolumns.TableResizeBehavior{kind:.resizable}])
 view := state.preview_widths()
 assert view.len == 1
 assert state.cols() == 1
 assert state.preview_fractions(16)[0] == 1
}

// platformkeystroke/ownership_fixtures/positive.v.txt
fn platformkeystroke_main() {
	source := 'ctrl-x'.to_owned()
	stroke := platformkeystroke.parse(&source) or { panic(err) }
	view := stroke.display(.linux)
	assert view.str() == 'ctrl-X'
	assert source == 'ctrl-x'
	copy := stroke.clone()
	binding := platformkeystroke.from_keystroke(copy)
	assert binding.inner().key == stroke.key
}

// compliancegit/ownership_fixtures/positive.v.txt
fn compliancegit_main() {
	sha := compliancegit.new_commit_sha('abcdef1234'.to_owned())
	view := sha.short()
	assert *view == 'abcdef12'
	assert sha.value == 'abcdef1234'
}

// gitstatus/ownership_fixtures/positive.v.txt
fn gitstatus_main() {
	source := '?? src/main.v\x00'.to_owned()
	status := gitstatus.git_status_from_str(&source) or { panic(err) }
	copy := status.clone()
	assert arc.ptr_eq(&status.entries,&copy.entries)
	assert (*status.entries.get())[0].path.value == 'src/main.v'
	assert source.len > 0
}

// pickershape/ownership_fixtures/positive.v.txt
fn pickershape_main() {
	window := pickershape.Window{viewport_width:1000,viewport_height:800}
	shape := pickershape.default_shape()
	bounds := pickershape.default_size_bounds()
	copy := shape
	first := shape.height(none,&bounds,&window)
	assert copy.height(none,&bounds,&window) == first
	div := pickershape.Div{element:'content'.to_owned()}
	sized := shape.apply_height(none,&bounds,div,&window)
	assert sized.element == 'content'
}

// extensionapi/ownership_fixtures/positive.v.txt
fn extensionapi_main() {
	id := extensionapi.new_language_server_id('server'.to_owned())
	copy := id.clone()
	assert *id.as_ref() == 'server'
	assert copy.value == 'server'
}

// terminalsettings/ownership_fixtures/positive.v.txt
fn terminalsettings_main() {
	settings := terminalsettings.VenvSettings{enabled:true,venv_name:'dev'.to_owned(),has_venv_name:true,directories:['.venv'.to_owned()],has_directories:true}
	view := settings.as_option() or { panic('missing view') }
	assert *view.venv_name == 'dev'
	copy := settings.clone()
	assert copy.venv_name == settings.venv_name
}

// godap/ownership_fixtures/positive.v.txt
fn godap_main() {
    version := godap.AdapterVersion{tag_name: 'v1'.to_owned(), url: 'https://example.invalid'.to_owned()}
    copy := version.clone()
    assert version.tag_name == copy.tag_name
    adapter := godap.GoDebugAdapter{}
    assert adapter.name() == 'Delve'
}

// zedpaths/ownership_fixtures/positive.v.txt
fn zedpaths_main() {
	mut paths := zedpaths.new_paths(zedpaths.Environment{platform:.linux,home:'/home/test'.to_owned()},zedpaths.FileSystem{})
	first := paths.data_dir() or { panic(err) }
	second := paths.data_dir() or { panic(err) }
	assert arc.ptr_eq(&first,&second)
	assert *first.get() == '/home/test/.local/share/zed'
}

// htmlrendering/ownership_fixtures/ownership_positive.v.txt
fn htmlrendering_main() {
 text:=htmlrendering.ParsedHtmlText{contents:'hello'.to_owned()}
 renderer:=htmlrendering.MarkdownElement{}
 mut allocator:=htmlrendering.new(htmlrendering.SourceRange{start:0,end:5})
 mut builder:=htmlrendering.MarkdownElementBuilder{}
 renderer.render_html_text(&text,mut allocator,mut builder)
 assert builder.commands[0].text==text.contents
}

// mermaidcss/ownership_fixtures/positive.v.txt
fn mermaidcss_contrast(background mermaidcss.Hsla) mermaidcss.Hsla { return mermaidcss.Hsla{l: 1 - background.l} }
fn mermaidcss_main() {
	theme := mermaidcss.MermaidTheme{font_family: 'font'.to_owned()}
	id := 'drawing'.to_owned()
	events := [mermaidaccentcolors.Event{kind: .start, element: mermaidaccentcolors.Element{name: 'style'}}, mermaidaccentcolors.Event{kind: .end, element: mermaidaccentcolors.Element{name: 'style'}}]
	mut iterator := mermaidcss.process(mermaidaccentcolors.array_source(events), &theme, &id, mermaidcss.ColorAdapters{text_color_for_background: mermaidcss_contrast})
	_ = iterator.next()
	result := iterator.next() or { panic('missing CSS') }
	assert result.event.text.contains('#drawing text')
	assert theme.font_family == 'font'
	assert id == 'drawing'
	assert (iterator.next() or { panic('missing end') }).event.kind == .end
	assert iterator.next() == none
}

// telemetrylog/ownership_fixtures/ownership_positive.v.txt
fn telemetrylog_read(value &telemetrylog.EventWrapper) int{return value.event_type.len}
fn telemetrylog_main(){
 event:=telemetrylog.EventWrapper{event_type:'owned'.to_owned()}
 assert telemetrylog_read(&event)==5&&event.event_type=='owned'
}

// workspacepathlink/ownership_fixtures/ownership_positive.v.txt
fn workspacepathlink_main(){
 target:=workspacepathlink.OpenTarget{location:workspacepathlink.PathWithPosition{path:'owned.rs'.to_owned()}}
 borrowed:=target.path()
 assert borrowed.path==target.location.path
}

// inputlatencyui/ownership_fixtures/ownership_positive.v.txt
fn inputlatencyui_main(){
 original:=inputlatencyui.InputLatencySnapshot{latency_histogram:inputlatencyui.Histogram{bins:[inputlatencyui.HistogramBin{value:1,count:1}]}}
 copy:=original.clone()
 assert copy.latency_histogram.len()==original.latency_histogram.len()
}

// diffbufferlist/ownership_fixtures/positive.v.txt
fn diffbufferlist_main() {
    repo := arc.new(diffbufferlist.Repository{id: 1})
    copy := repo.clone()
    assert repo.strong_count() == 2
    assert arc.ptr_eq(&repo, &copy)
}

// calldiagnostics/ownership_fixtures/positive.v.txt
fn calldiagnostics_main() {
    snapshot := arc.new(calldiagnostics.CallDiagnosticsSnapshot{remote_audio: [calldiagnostics.RemoteAudioDiagnostics{participant_id: 'p'.to_owned()}]})
    retained := snapshot.clone()
    assert snapshot.strong_count() == 2
    assert retained.get().remote_audio[0].participant_id == 'p'
}

// asynccontext/ownership_fixtures/positive.v.txt
fn asynccontext_main() {
    entity := arc.new(asynccontext.Entity{id: 7})
    copy := entity.clone()
    weak := entity.downgrade()
    retained := weak.upgrade() or { panic('expired') }
    assert arc.ptr_eq(&entity, &copy)
    assert retained.get().id == 7
    value := asynccontext.NativeValue{text: 'owned'.to_owned()}
    independent := value.clone()
    assert value.text == independent.text
}

fn main() {
	htmlminifier_main()
	contextservertypes_main()
	languagemodelsettings_main()
	redistributablecolumns_main()
	platformkeystroke_main()
	compliancegit_main()
	gitstatus_main()
	pickershape_main()
	extensionapi_main()
	terminalsettings_main()
	godap_main()
	zedpaths_main()
	htmlrendering_main()
	mermaidcss_main()
	telemetrylog_main()
	workspacepathlink_main()
	inputlatencyui_main()
	diffbufferlist_main()
	calldiagnostics_main()
	asynccontext_main()
	println('Validated 20 translated modules together')
}
