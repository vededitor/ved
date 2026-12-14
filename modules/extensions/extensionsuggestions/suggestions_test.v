module extensionsuggestions
import sync.arc
#include "@VMODROOT/modules/extensions/extensionsuggestions/test_native.h"
fn C.zed_es_new() u64
fn C.zed_es_delete(u64)
fn C.zed_es_bump(u64, int)
fn C.zed_es_count(u64, int) int
fn C.zed_es_set_flag(u64, int, int)
fn C.zed_es_flag(u64, int) int
fn C.zed_es_text(u64, &char, &char)
fn C.zed_es_key(u64) &char
fn C.zed_es_value(u64) &char
struct Fixture implements Drop { id u64 }
fn (mut f Fixture) drop() { C.zed_es_delete(f.id) }
fn fixture() Fixture { return Fixture{C.zed_es_new()} }
fn released(id u64) { C.zed_es_bump(id, 0) }
fn registered(id u64, observer Observer) ! { C.zed_es_bump(id, int(observer.kind) + 1) }
fn read_value(id u64, key &string) !KvpValue {
 C.zed_es_bump(id, 5)
 assert key.ends_with('_extension_suggest')
 return match C.zed_es_flag(id, 0) {
  1 { KvpValue{value:'dismissed'.to_owned()} }
  2 { return error('read failed') }
  else { KvpValue{} }
 }
}
fn wrote(id u64, key &string, value &string) ! {
 C.zed_es_bump(id, 6)
 C.zed_es_text(id, key.str, value.str)
 if C.zed_es_flag(id, 1) != 0 { return error('write failed') }
}
fn workspace_ids(id u64) []u64 { return [u64(10), 20] }
fn dismissed(id u64, workspace u64, key &NotificationId) ! {
 C.zed_es_bump(id, 7)
 assert key.namespace == 'ExtensionSuggestionNotification'
 if workspace == 20 { return error('workspace closed') }
}
fn additional(id u64, language &string) ?AdditionalSuggestion {
 C.zed_es_bump(id, 8)
 if *language != 'HTML' { return none }
 return AdditionalSuggestion{extension_id:'emmet'.to_owned(),description:'**Expand HTML**'.to_owned(),title:'Emmet'.to_owned(),docs_url:'https://example.test/docs'.to_owned(),install_message:'Install Emmet'.to_owned()}
}
fn suggested(id u64, path &string) ?SuggestedExtension {
 C.zed_es_bump(id, 9)
 if !path.ends_with('.foo') { return none }
 return SuggestedExtension{extension_id:'foo'.to_owned(),file_name_or_extension:'foo'.to_owned()}
}
fn known_language(id u64, file &File, rope &string) bool {
 C.zed_es_bump(id, 10)
 assert file.path.len > 0 && *rope == 'buffer text'
 return C.zed_es_flag(id, 2) != 0
}
fn installed(id u64, extension arc.Arc[string]) ! {
 C.zed_es_bump(id, 11)
 C.zed_es_text(id, c'install', extension.get().str)
}
fn updated(id u64, enabled bool) ! {
 assert !enabled
 C.zed_es_bump(id, 12)
 if C.zed_es_flag(id, 3) != 0 { return error('settings failed') }
}
fn style(id u64, window Window) MarkdownStyle { return MarkdownStyle{native_id:window.id+100} }
fn text_size(id u64) f32 { return 1.25 }
fn services(id u64) arc.Arc[Services] {
 return new_services(Services{id:id,release:released,register_observer:registered,read_kvp:read_value,write_kvp:wrote,workspace_ids:workspace_ids,dismiss_workspace:dismissed,additional_suggestion:additional,file_suggestion:suggested,language_for_file:known_language,install_latest_extension:installed,update_settings_file:updated,markdown_style:style,default_text_size_rem:text_size})
}
fn buffer(id u64, path string, language ?Language) arc.Arc[Buffer] {
 return arc.new(Buffer{id:id,file:File{path:path},language:language,rope:'buffer text'.to_owned()})
}
fn active(buffer &arc.Arc[Buffer]) Workspace { return Workspace{id:10,panes:[Pane{active_item:editor_item(buffer.clone())}]} }
struct CountingBuilder implements Drop { id u64 }
fn (builder &CountingBuilder) build() NotificationContent {
 C.zed_es_bump(builder.id, 13)
 return NotificationContent{body:NotificationBody{text:'built'.to_owned()}}
}
fn (mut builder CountingBuilder) drop() { C.zed_es_bump(builder.id, 14) }
fn test_observers_only_subscribe_windowed_workspaces() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 mut w:=Workspace{id:10}
 init(mut app)
 assert C.zed_es_count(f.id,1)==1
 observe_new_workspace(mut w,false,mut app)
 assert C.zed_es_count(f.id,2)==0
 observe_new_workspace(mut w,true,mut app)
 assert C.zed_es_count(f.id,2)==1 && C.zed_es_count(f.id,3)==1 && C.zed_es_count(f.id,4)==1
}
fn test_active_singletons_and_inactive_fileless_buffers() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 a:=buffer(1,'a.foo'.to_owned(),none)
 b:=buffer(2,'b.foo'.to_owned(),none)
 mut w:=Workspace{panes:[Pane{active_item:Item{}},Pane{active_item:multi_buffer_editor()},Pane{active_item:editor_item(b.clone())}]}
 assert !is_active_in_some_pane(&w,&a) && is_active_in_some_pane(&w,&b)
 suggest_for_buffer(mut w,a.clone(),mut app)
 fileless:=arc.new(Buffer{id:3})
 w.panes<<Pane{active_item:editor_item(fileless.clone())}
 suggest_for_buffer(mut w,fileless.clone(),mut app)
 assert C.zed_es_count(f.id,8)==0 && C.zed_es_count(f.id,9)==0 && C.zed_es_count(f.id,10)==0
}
fn test_language_markdown_labels_actions_and_live_style() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 a:=buffer(1,'index.html'.to_owned(),Language{name:'HTML'.to_owned()})
 mut w:=active(&a)
 suggest_for_buffer(mut w,a.clone(),mut app)
 assert w.notifications.len==1 && C.zed_es_count(f.id,10)==0
 n:=&w.notifications[0]
 assert n.content.title=='Emmet' && n.content.more_info_message=='Learn more'
 assert n.content.more_info_url=='https://example.test/docs' && n.content.primary_message=='Install Emmet'
 assert n.content.secondary_message=="Don't show again"
 assert n.primary_icon=='Check' && n.primary_icon_color=='Success'
 assert n.secondary_icon=='Close' && n.secondary_icon_color=='Error'
 assert n.secondary_menu_entry=='Disable Suggestions'
 assert arc.ptr_eq(&n.primary.extension_id,&n.secondary.extension_id)
 element:=render_markdown(n,Window{id:7},&app)or{panic(err)}
 assert element.markdown.get().text=='**Expand HTML**'
 assert element.style.native_id==107 && element.text_size_rem==1.25
 assert arc.ptr_eq(&element.markdown,&n.content.body.markdown[0])
}
fn test_plain_languages_query_registry_before_extensions() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 a:=buffer(1,'file.foo'.to_owned(),Language{name:'Plain Text'.to_owned(),plain_text:true})
 mut w:=active(&a)
 C.zed_es_set_flag(f.id,2,1)
 suggest_for_buffer(mut w,a.clone(),mut app)
 assert w.notifications.len==0 && C.zed_es_count(f.id,9)==0
 C.zed_es_set_flag(f.id,2,0)
 suggest_for_buffer(mut w,a.clone(),mut app)
 assert w.notifications.len==1 && C.zed_es_count(f.id,8)==0
 assert w.notifications[0].content.body.text=="Do you want to install the recommended 'foo' extension for 'foo' files?"
 assert w.notifications[0].content.primary_message=='Yes, install extension'
 assert w.notifications[0].content.secondary_message=="No, don't install it"
}
fn test_guards_precede_builder_and_persistence_lookup() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 mut w:=Workspace{}
 id:='ext'
 app.settings.suggest_extensions=false
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 app.settings.suggest_extensions=true
 app.store.installed_extensions=['ext']
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 app.store.installed_extensions=[]string{}
 app.store.outstanding_operations=['ext']
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 app.store.outstanding_operations=[]string{}
 app.settings.auto_install_extensions['ext']=true
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 assert C.zed_es_count(f.id,5)==0 && C.zed_es_count(f.id,13)==0 && C.zed_es_count(f.id,14)==4
 app.settings.auto_install_extensions['ext']=false
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 assert w.notifications.len==1
 assert C.zed_es_count(f.id,5)==1 && C.zed_es_count(f.id,13)==1 && C.zed_es_count(f.id,14)==6
}
fn test_persisted_dismissal_and_read_failure_suppress() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 mut w:=Workspace{}
 id:='ext'
 C.zed_es_set_flag(f.id,0,1)
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 C.zed_es_set_flag(f.id,0,2)
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 assert w.notifications.len==0 && C.zed_es_count(f.id,13)==0
 assert app.errors==['read failed']
}
fn test_install_dismiss_callbacks_persist_across_workspaces() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 mut w:=Workspace{}
 id:='ext'.to_owned()
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 activate(&w.notifications[0].primary,mut app)
 assert C.zed_es_count(f.id,11)==1
 activate(&w.notifications[0].secondary,mut app)
 assert C.zed_es_count(f.id,7)==2 && C.zed_es_count(f.id,6)==0
 assert app.errors.len==0 && app.pending_writes.len==1
 run_pending_writes(mut app)
 assert C.zed_es_count(f.id,6)==1
 assert unsafe{C.zed_es_key(f.id).vstring()}=='ext_extension_suggest'
 assert unsafe{C.zed_es_value(f.id).vstring()}=='dismissed'
}
fn retained_write(id u64) WriteTask {
 mut app:=App{services:services(id)}
 value:='ext'.to_owned()
 dismiss_suggestion(&value,mut app)
 return app.pending_writes.pop_left()
}
fn test_pending_write_owns_service_after_app_scope_exit() {
 f:=fixture()
 task:=retained_write(f.id)
 assert C.zed_es_count(f.id,0)==0
 run_write_task(task)or{panic(err)}
 assert C.zed_es_count(f.id,0)==1 && C.zed_es_count(f.id,6)==1
 assert unsafe{C.zed_es_key(f.id).vstring()}=='ext_extension_suggest'
}
fn canceled_tasks(id u64) {
 mut app:=App{services:services(id)}
 value:='ext'.to_owned()
 dismiss_suggestion(&value,mut app)
 disable_extension_suggestions(mut app)
}
fn test_cancellation_releases_service_once_without_work() {
 f:=fixture()
 canceled_tasks(f.id)
 assert C.zed_es_count(f.id,0)==1 && C.zed_es_count(f.id,6)==0 && C.zed_es_count(f.id,12)==0
}
fn test_write_settings_failures_are_logged_and_disable_is_deferred() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 id:='ext'
 dismiss_suggestion(&id,mut app)
 disable_extension_suggestions(mut app)
 assert C.zed_es_count(f.id,12)==0
 C.zed_es_set_flag(f.id,1,1)
 C.zed_es_set_flag(f.id,3,1)
 run_pending_writes(mut app)
 run_pending_settings(mut app)
 assert app.errors==['write failed','settings failed']
 assert C.zed_es_count(f.id,12)==1 && app.pending_settings.len==0
}
fn test_events_forward_buffers_and_dismiss_only_installed_extensions() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 a:=buffer(1,'file.foo'.to_owned(),none)
 mut w:=active(&a)
 dispatch_event(mut w,Event{kind:.item_added,item:multi_buffer_editor()},mut app)
 assert w.notifications.len==0
 dispatch_event(mut w,Event{kind:.language_detected,buffers:[a.clone()]},mut app)
 assert w.notifications.len==1
 id:='other'
 show_suggestion(mut w,&id,mut app,CountingBuilder{f.id})
 app.store.installed_extensions=['foo']
 dispatch_event(mut w,Event{kind:.extensions_updated},mut app)
 assert w.notifications.len==1 && w.notifications[0].id.extension_id=='other'
}
fn notification_weak(id u64) arc.Weak[string] {
 mut app:=App{services:services(id)}
 mut w:=Workspace{}
 value:='ext'
 show_suggestion(mut w,&value,mut app,CountingBuilder{id})
 return w.notifications[0].primary.extension_id.downgrade()
}
fn test_notification_cancellation_releases_button_captures() {
 f:=fixture()
 weak:=notification_weak(f.id)
 if owner:=weak.upgrade(){_=owner;assert false}
 assert C.zed_es_count(f.id,0)==1
}

fn test_notification_menu_dispatches_deferred_disable_action() {
 f:=fixture()
 mut app:=App{services:services(f.id)}
 a:=buffer(1,'index.html'.to_owned(),Language{name:'HTML'.to_owned()})
 mut w:=active(&a)
 suggest_for_buffer(mut w,a.clone(),mut app)
 activate_menu(w.notifications[0].secondary_menu_action,mut app)
 assert app.pending_settings.len==1 && C.zed_es_count(f.id,12)==0
 run_pending_settings(mut app)
 assert app.pending_settings.len==0 && C.zed_es_count(f.id,12)==1 && app.errors.len==0
}
