// SPDX-License-Identifier: GPL-3.0-or-later
module telemetrylog

import json2
import sync.arc

pub const max_events = 10000
pub struct NativeHandle implements Drop { pub: id u64 release fn(u64) @[required] }
pub fn (mut handle NativeHandle) drop(){handle.release(handle.id)}
pub struct EventWrapper implements IClone { pub: event_type string event_properties map[string]json2.Any signed_in bool }
pub struct MarkdownDocument { pub: source string languages arc.Arc[NativeHandle] }
pub struct TelemetryLogEntry {
pub:
 received_at i64
 event_type string
 event_properties map[string]json2.Any
 signed_in bool
 collapsed_md ?arc.Arc[MarkdownDocument]
pub mut:
 expanded_md ?arc.Arc[MarkdownDocument]
}
pub fn (entry &TelemetryLogEntry) props_as_json_object() map[string]json2.Any{return entry.event_properties.clone()}
fn (entry &TelemetryLogEntry) expanded_markdown() ?arc.Arc[MarkdownDocument]{if md:=entry.expanded_md{return md.clone()};return none}
fn (entry &TelemetryLogEntry) collapsed_markdown() ?arc.Arc[MarkdownDocument]{if md:=entry.collapsed_md{return md.clone()};return none}
pub struct HistorySubscription { pub: id u64 historical []EventWrapper queued []EventWrapper parse_error_count int read_error ?string }
pub enum StreamStatus { pending event closed }
pub struct StreamPoll { pub: status StreamStatus event ?EventWrapper }
pub struct TelemetryBackend implements Drop {
pub:
 id u64
 subscribe fn(u64) !HistorySubscription @[required]
 poll fn(u64,u64) !StreamPoll @[required]
 cancel fn(u64,u64) @[required]
 now fn() i64 @[required]
 format_timestamp fn(i64,i64) string @[required]
 log_file_path fn() string @[required]
 open_url fn(u64,string) @[required]
 release fn(u64) @[required]
}
pub fn (mut backend TelemetryBackend) drop(){backend.release(backend.id)}
struct Subscription implements Drop {
 owner arc.Arc[TelemetryBackend]
mut:
 id ?u64
 active bool
}
fn (mut subscription Subscription) drop(){if subscription.active{if id:=subscription.id{backend:=subscription.owner.get();backend.cancel(backend.id,id)};subscription.active=false}}
pub struct Toast { pub: id string message string }
pub struct TelemetryLogView {
 project arc.Arc[NativeHandle]
 languages arc.Arc[NativeHandle]
 focus arc.Arc[NativeHandle]
 backend arc.Arc[TelemetryBackend]
mut:
 subscription Subscription
 pending_subscription bool = true
pub mut:
 events []TelemetryLogEntry
 expanded map[int]bool
 search_query string
 filtered_indices []int
 list_count int
 list_scroll_reveal ?int
 notifications int
 toasts []Toast
}
pub struct WorkspaceBackend {
pub:
 id u64
 register_action fn(u64,string) @[required]
 add_to_active_pane fn(u64,TelemetryLogView,bool,bool) @[required]
}
pub fn init(workspace &WorkspaceBackend){workspace.register_action(workspace.id,'zed::OpenTelemetryLog')}
pub fn open_telemetry_log(workspace &WorkspaceBackend,project arc.Arc[NativeHandle],languages arc.Arc[NativeHandle],focus arc.Arc[NativeHandle],backend arc.Arc[TelemetryBackend]) {
 view:=new(project,languages,focus,backend)
 workspace.add_to_active_pane(workspace.id,view,true,true)
}
pub fn new(project arc.Arc[NativeHandle],languages arc.Arc[NativeHandle],focus arc.Arc[NativeHandle],backend arc.Arc[TelemetryBackend]) TelemetryLogView {
 return TelemetryLogView{project:project,languages:languages,focus:focus,backend:backend.clone(),subscription:Subscription{owner:backend},events:[]TelemetryLogEntry{cap:max_events}}
}
pub fn (mut view TelemetryLogView) poll() ! {
 backend:=view.backend.get()
 if view.pending_subscription{
  view.pending_subscription=false
  history:=backend.subscribe(backend.id) or{view.show_read_error_toast(err.msg());return}
  view.subscription.id=history.id;view.subscription.active=true
  mut initial:=[]EventWrapper{}
  if failure:=history.read_error{view.show_read_error_toast(failure.clone())}else{
   if history.parse_error_count>0{view.show_parse_error_toast(history.parse_error_count)}
   for event in history.historical{initial<<event.clone()}
  }
  for event in history.queued{initial<<event.clone()}
  view.push_events(&initial)
 }
 if !view.subscription.active{return}
 id:=view.subscription.id or{return}
 for{
  result:=backend.poll(backend.id,id)!
  match result.status{
   .pending{return}
   .closed{view.subscription.drop();return}
   .event{if event:=result.event{view.push_event(&event)}}
  }
 }
}
pub fn event_wrapper_to_entry(event &EventWrapper,languages &arc.Arc[NativeHandle],received_at i64) TelemetryLogEntry {
 properties:=event.event_properties.clone()
 mut collapsed:=?arc.Arc[MarkdownDocument](none)
 if properties.len>0{collapsed=collapsed_params_md(&properties,languages)}
 return TelemetryLogEntry{received_at:received_at,event_type:event.event_type.clone(),event_properties:properties,signed_in:event.signed_in,collapsed_md:collapsed}
}
pub fn (mut view TelemetryLogView) push_event(event &EventWrapper){view.push_events(&[EventWrapper{event_type:event.event_type.clone(),event_properties:event.event_properties.clone(),signed_in:event.signed_in}])}
pub fn (mut view TelemetryLogView) push_events(events &[]EventWrapper) {
 for event in events{view.events<<event_wrapper_to_entry(event,&view.languages,view.backend.get().now())}
 if view.events.len>max_events{view.events.delete_many(0,view.events.len-max_events)}
 for index in view.expanded.keys(){if index>=view.events.len{view.expanded.delete(index)}}
 view.recompute_filtered_indices();view.notifications++
}
pub fn (view &TelemetryLogView) entry_matches_filter(entry &TelemetryLogEntry) bool {
 if view.search_query.len==0{return true}
 query:=view.search_query.to_lower()
 if entry.event_type.to_lower().contains(query){return true}
 for key,value in entry.event_properties{
  if key.to_lower().contains(query){return true}
  text:=if value is string{value.clone()}else{json2.encode(value)}
  if text.to_lower().contains(query){return true}
 }
 return false
}
pub fn (mut view TelemetryLogView) recompute_filtered_indices(){
 mut indices:=[]int{}
 for i in 0 .. view.events.len{if view.entry_matches_filter(&view.events[i]){indices<<i}}
 view.filtered_indices=indices;view.list_count=view.filtered_indices.len
}
pub fn (mut view TelemetryLogView) set_search_query(query string){view.search_query=query;view.recompute_filtered_indices();view.notifications++}
pub fn (mut view TelemetryLogView) clear_events(){view.events.clear();view.expanded.clear();view.filtered_indices.clear();view.list_count=0;view.notifications++}
pub fn (mut view TelemetryLogView) show_read_error_toast(failure string){view.toasts<<Toast{id:'TelemetryLogReadError',message:'Failed to read telemetry log: ${failure}'}}
pub fn (mut view TelemetryLogView) show_parse_error_toast(count int){view.toasts<<Toast{id:'TelemetryLogParseError',message:if count==1{'1 telemetry log entry failed to parse'}else{'${count} telemetry log entries failed to parse'}}}
pub struct EntryRender {
pub:
 empty bool
 filtered_index int
 event_index int
 timestamp string
 event_type string
 signed_in bool
 expanded bool
 chevron string
 markdown ?arc.Arc[MarkdownDocument]
 code_overflow_x_scroll bool
 copy_button_visible_on_hover bool
 wrap_button_hidden bool = true
 code_border bool
 group string = 'telemetry-entry'
 cursor_pointer bool = true
 items_start bool = true
 header_full_width bool = true
 header_gap int = 2
 header_flex_shrink_zero bool = true
 chevron_color string = 'muted'
 chevron_size string = 'small'
 timestamp_color string = 'muted'
 timestamp_label_size string = 'small'
 event_type_color string = 'default'
 trailing_spacer bool = true
 code_font_family_source string = 'buffer_font'
 selection_background_source string = 'element_selection_background'
 syntax_theme bool = true
 font_buffer bool = true
 full_width bool = true
 padding_y int = 3
 padding_left int = 4
 padding_right int = 5
 gap int = 2
 border_bottom bool = true
 hover_background_opacity f32 = 0.5
 code_font_scale f32 = 0.8
 markdown_padding_left int = 6
 signed_in_chip_hover_only bool = true
}
pub fn (mut view TelemetryLogView) render_entry(filtered_index int) EntryRender {
 if filtered_index<0||filtered_index>=view.filtered_indices.len{return EntryRender{empty:true}}
 index:=view.filtered_indices[filtered_index]
 if index<0||index>=view.events.len{return EntryRender{empty:true}}
 expanded:=index in view.expanded
 if expanded&&view.events[index].expanded_md==none&&view.events[index].event_properties.len>0{
  props:=view.events[index].props_as_json_object()
  view.events[index].expanded_md=expanded_params_md(&props,&view.languages)
 }
 mut markdown:=?arc.Arc[MarkdownDocument](none)
 if expanded{if md:=view.events[index].expanded_markdown(){markdown=md}}
 else{if md:=view.events[index].collapsed_markdown(){markdown=md}}
 return EntryRender{filtered_index:filtered_index,event_index:index,timestamp:view.backend.get().format_timestamp(view.events[index].received_at,view.backend.get().now()),event_type:view.events[index].event_type.clone(),signed_in:view.events[index].signed_in,expanded:expanded,chevron:if expanded{'ChevronDown'}else{'ChevronRight'},markdown:markdown,code_overflow_x_scroll:expanded,copy_button_visible_on_hover:expanded}
}
pub fn (mut view TelemetryLogView) click_entry(event_index int){
 if event_index in view.expanded{view.expanded.delete(event_index)}else{
  view.expanded[event_index]=true
  for index,value in view.filtered_indices{if value==event_index{view.list_scroll_reveal=index;break}}
 }
 view.notifications++
}
pub fn collapsed_params_md(params &map[string]json2.Any,languages &arc.Arc[NativeHandle]) arc.Arc[MarkdownDocument] {
 compact:=json2.encode(*params);mut spaced:=''
 for ch in compact.runes(){spaced+=match ch{`{`{'{ '} `}`{' }'} `:`{': '} `,`{', '} else{ch.str()}}}
 return arc.new(MarkdownDocument{source:'```json\n${spaced}\n```',languages:languages.clone()})
}
pub fn expanded_params_md(params &map[string]json2.Any,languages &arc.Arc[NativeHandle]) arc.Arc[MarkdownDocument] {
 pretty:=json2.encode(*params,prettify:true,indent_string:'  ')
 return arc.new(MarkdownDocument{source:'```json\n${pretty}\n```',languages:languages.clone()})
}
pub fn (view &TelemetryLogView) tab_content_text() string{return 'Telemetry Log'}
pub fn (view &TelemetryLogView) tab_icon() string{return 'Sparkle'}
pub fn (view &TelemetryLogView) focus_handle() arc.Arc[NativeHandle]{return view.focus.clone()}
pub struct ViewRender { pub: track_focus bool = true empty_message ?string list_count int bottom_aligned bool = true overdraw_pixels int = 2048 vertical_scrollbar bool full_size bool = true editor_background bool = true }
pub fn (view &TelemetryLogView) render() ViewRender {
 if view.filtered_indices.len==0{return ViewRender{empty_message:if view.events.len==0{'No telemetry events recorded yet'}else{'No events match the current filter'}}}
 return ViewRender{list_count:view.list_count,vertical_scrollbar:true}
}
// Native Item/Editor entities remain explicit adapters; the toolbar retains the
// active log, and returned click bindings retain the same native owner.
pub struct LogHandle {
pub:
 owner arc.Arc[NativeHandle]
 has_events fn(u64) bool @[required]
 set_query fn(u64,string) @[required]
 clear fn(u64) @[required]
}
pub fn (handle &LogHandle) clone() LogHandle{return LogHandle{owner:handle.owner.clone(),has_events:handle.has_events,set_query:handle.set_query,clear:handle.clear}}
pub struct TelemetryLogToolbarItemView {
 search_editor arc.Arc[NativeHandle]
 backend arc.Arc[TelemetryBackend]
pub mut:
 telemetry_log ?LogHandle
 notifications int
 search_text string
}
pub fn new_toolbar(search_editor arc.Arc[NativeHandle],backend arc.Arc[TelemetryBackend]) TelemetryLogToolbarItemView{return TelemetryLogToolbarItemView{search_editor:search_editor,backend:backend}}
fn (toolbar &TelemetryLogToolbarItemView) active_log() ?LogHandle {if log:=toolbar.telemetry_log{return log.clone()};return none}
pub fn (mut toolbar TelemetryLogToolbarItemView) buffer_edited(query string){toolbar.search_text=query.clone();if log:=toolbar.active_log(){log.set_query(log.owner.get().id,query)}}
pub struct ToolbarRender {
pub:
 empty bool
 log ?LogHandle
 search_editor ?arc.Arc[NativeHandle]
 search_placeholder string = 'Filter events...'
 search_width int = 200
 gap int = 2
 clear_id string = 'clear_events'
 clear_tooltip string = 'Clear Events'
 clear_icon string = 'Trash'
 clear_disabled bool
 open_id string = 'open_log_file'
 open_tooltip string = 'Open Raw Log File'
 open_icon string = 'File'
}
pub fn (toolbar &TelemetryLogToolbarItemView) render_toolbar() ToolbarRender {
 log:=toolbar.telemetry_log or{return ToolbarRender{empty:true}}
 return ToolbarRender{log:log.clone(),search_editor:toolbar.search_editor.clone(),clear_disabled:!log.has_events(log.owner.get().id)}
}
pub fn (render &ToolbarRender) click_clear(){if log:=render.log{log.clear(log.owner.get().id)}}
pub fn (toolbar &TelemetryLogToolbarItemView) open_log_file(){backend:=toolbar.backend.get();backend.open_url(backend.id,'file://${backend.log_file_path()}')}
pub enum ToolbarItemLocation { hidden primary_right }
pub fn (mut toolbar TelemetryLogToolbarItemView) set_active_pane_item(active ?LogHandle) ToolbarItemLocation {
 if log:=active{toolbar.telemetry_log=log.clone();toolbar.notifications++;return .primary_right}
 had_log:=toolbar.telemetry_log!=none
 toolbar.telemetry_log=none
 if had_log{toolbar.notifications++}
 return .hidden
}
