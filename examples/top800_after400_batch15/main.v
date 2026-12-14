// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke example for the twenty batch-15 source ports.
// These checks use pure algorithms and explicitly supplied in-memory adapters;
// they do not call unconnected native services or perform network/file writes.
module main

import modules.gpui.gpuisvgrenderer
import modules.extensions.extensionbuilder
import modules.llm.providers.deepseekprovider
import modules.extensions.extensioncli
import modules.debugger.javascriptdap
import modules.search.searchtextfinder
import modules.llm.providers.openaiprovider
import modules.platform.macos.macosevents
import modules.agent.edit_prediction.predictionopenaiclient
import modules.gpui.nativeviewexample
import tooling.editfilebenchmark
import modules.project.projectbookmarkstore
import modules.editor.editorbookmarks
import modules.llm.providers.vercelgatewayprovider
import modules.terminal.wslkernel
import modules.editor.editorcodeactions
import modules.platform.macos.macosdisplaylink
import modules.editor.spliteditorview
import modules.agent.contextserverclient
import tooling.perfcli
import sync.arc

fn rendering_and_events() {
 mut xml:=gpuisvgrenderer.XmlBuffer{}
 text:='<editor & "view">'
 gpuisvgrenderer.push_xml_escaped(mut xml,&text)
 assert xml.text=='&lt;editor &amp; &quot;view&quot;&gt;'
 group:=gpuisvgrenderer.Group{children:[gpuisvgrenderer.Node(gpuisvgrenderer.TextNode{spans:[gpuisvgrenderer.Span{underline:4.0},gpuisvgrenderer.Span{underline:2.0}]})]}
 assert gpuisvgrenderer.underline_width(&group)==6

 escape:='escape'
 assert macosevents.key_to_menu_equivalent(&escape).text()==rune(0x1b).str()
 event:=macosevents.NativeEvent{modifier_flags:macosevents.native_shift|macosevents.native_command}
 modifiers:=macosevents.read_modifiers(&event)
 assert modifiers.shift && modifiers.platform && !modifiers.control

 css:='rgb(255, 0, 128)'
 color:=nativeviewexample.parse_css_color(&css) or {panic('CSS color')}
 assert color.r==1 && color.g==0 && color.a==1

 duration:=macosdisplaylink.duration_from_seconds(0.25) or {panic('duration')}
 assert duration.seconds==0 && duration.nanoseconds==250000000
 assert macosdisplaylink.frame_request_instant(none,100,1000,900000000)==900000000
 timestamp:=macosdisplaylink.CVTimeStamp{host_time:100,flags:macosdisplaylink.timestamp_host_time_valid}
 assert macosdisplaylink.frame_request_instant(&timestamp,200,1000,900000000)==800000000

 state:=spliteditorview.new_state()
 state.get().on_drag_move(spliteditorview.Point{x:25},spliteditorview.Bounds{width:100,height:20})
 clone:=state.clone()
 assert clone.get().left_ratio()==0.25 && state.get().right_ratio()==0.75
 clone.get().on_double_click()
 assert state.get().left_ratio()==0.5
}

fn development_tools() {
 os_name:='linux';architecture:='aarch64'
 assert (extensionbuilder.wasi_sdk_platform(&os_name,&architecture) or {panic('SDK platform')})=='arm64-linux'
 assert (extensionbuilder.bounded_concurrency(2) or {panic(err)}).limit==2
 features:=[extensioncli.Feature.themes]
 extensioncli.validate_extension_features(&features) or {panic(err)}

 command:='node "script with spaces.js" --inspect'
 arguments:=javascriptdap.split_posix(&command) or {panic('POSIX command')}
 assert arguments==['node','script with spaces.js','--inspect']
 shell_argument:='path with spaces'
 assert (wslkernel.quote_posix(&shell_argument) or {panic(err)})=="'path with spaces'"

 text:='abcçxyz'
 mut chunks:=editfilebenchmark.chunk_ends(&text,4)
 assert (chunks.next() or {panic('first chunk')})==3
 assert (chunks.next() or {panic('second chunk')})==7
 assert (chunks.next() or {panic('third chunk')})==8
 assert chunks.next()==none

 metadata_text:='ZED_MDATA_version 0\nZED_MDATA_iter_count 8\n'
 metadata:=perfcli.parse_metadata_stdout(&metadata_text) or {panic(err)}
 assert metadata.version==0 && (metadata.iterations or {panic('iterations')})==8
 assert (perfcli.next_iterations(3) or {panic('iteration growth')})==12
}

fn language_models() {
 custom:=deepseekprovider.Model{kind:.custom,name:'local-model',max_tokens:32000}
 assert custom.id()=='local-model' && custom.token_limit()==32000
 assert (deepseekprovider.into_deepseek_reasoning_effort('max') or {panic('reasoning effort')})==.max
 override:=openaiprovider.Settings{api_url:'https://example.invalid/v1'}
 assert openaiprovider.api_url(&override)=='https://example.invalid/v1'
 assert !openaiprovider.open_ai_reasoning_effort_is_supported(.none)

 tags:=[' Vision ','tools'];vision:='vision'
 assert vercelgatewayprovider.has_tag(&tags,&vision)
 body:='{"error":{"message":"temporary failure"}}'
 assert vercelgatewayprovider.extract_error_message(&body)=='temporary failure'
 empty:=[]u8{}
 assert predictionopenaiclient.siphash13(&empty)==u64(0xd1fba762150c532c)
}

fn release_bookmark_subscription(_ u64) {}
fn bookmark_subscription() !projectbookmarkstore.Buffer {
 return projectbookmarkstore.new_buffer(1,release_bookmark_subscription)
}
fn bookmarks_and_actions() {
 // Only the explicitly supplied subscription adapter is called here.
 host:=arc.new(projectbookmarkstore.Host{subscribe_worktree:bookmark_subscription})
 mut store:=projectbookmarkstore.new_store(host) or {panic(err)}
 assert store.is_empty()
 store.forget_failed_paths()
 assert store.failed_paths().len==0

 tab_host:=editorbookmarks.Host{
  items:fn () ![]editorbookmarks.Item{return [editorbookmarks.Item{id:2,activation:4,bookmarks_tab:true},editorbookmarks.Item{id:3,activation:7,bookmarks_tab:true}]}
  activate:fn (id u64,focus bool,local bool) !bool{assert id==3 && focus && local;return true}
 }
 assert editorbookmarks.activate_bookmarks_tab(&tab_host) or {panic(err)}
 assert editorcodeactions.source_equal(editorcodeactions.CodeActionSource{kind:.quick_action_bar,row:1},editorcodeactions.CodeActionSource{kind:.quick_action_bar,row:9})
 assert !editorcodeactions.source_equal(editorcodeactions.CodeActionSource{kind:.indicator,row:1},editorcodeactions.CodeActionSource{kind:.indicator,row:9})

 seed:=searchtextfinder.QuerySeed{kind:.text,text:'a.b[0]'}
 assert seed.into_query(searchtextfinder.SearchOptions{bits:4})=='a\\.b\\[0\\]'
 assert searchtextfinder.options_from_bits(255).bits==15
}

fn context_protocol() {
 text:='{ "value": [1, 2] }'
 params:=contextserverclient.json_value(&text) or {panic(err)}
 method:='tools/list'
 request:=contextserverclient.Request{id:contextserverclient.RequestId(7),method:&method,params:&params}
 encoded:=request.encode()
 parsed:=contextserverclient.parse_message(&encoded) or {panic(err)}
 assert parsed.kind==.request && parsed.method==method
 assert parsed.params.text==text
 integer_id:=contextserverclient.RequestId(7)
 string_id:=contextserverclient.RequestId('7')
 assert contextserverclient.request_id_key(&integer_id)!=contextserverclient.request_id_key(&string_id)
}

fn main() {
 rendering_and_events()
 development_tools()
 language_models()
 bookmarks_and_actions()
 context_protocol()
 println('All 20 batch-15 ports passed the combined ownership smoke example.')
}
