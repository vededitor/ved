// SPDX-License-Identifier: GPL-3.0-or-later
module componentpreviewexample

import ui
import sync.arc

// Component preview uses the real V UI window host and component registry.
// Native application services remain explicit, retained handles.
pub struct Resource {
pub:
 id u64
 release fn(u64)
}
pub struct Lease implements Drop {
pub:
 resource Resource
}
fn (mut lease Lease) drop(){lease.resource.release(lease.resource.id)}
pub struct AppState {
pub:
 languages arc.Arc[Lease]
 client arc.Arc[Lease]
 user_store arc.Arc[Lease]
 workspace_store arc.Arc[Lease]
 fs arc.Arc[Lease]
 node_runtime arc.Arc[Lease]
 session arc.Arc[Lease]
}
pub interface Host {
mut:
 init_warn_logging()
 init_components()
 register_quit()
 bind_key(string,string)
 init_release_channel(&string)
 install_database()
 load_embedded_fonts() !
 set_http_client(&string) !
 new_real_fs() !arc.Arc[Lease]
 set_global_fs(arc.Arc[Lease])
 init_settings() !
 init_base_themes() !
 new_language_registry() !arc.Arc[Lease]
 production_client() !arc.Arc[Lease]
 init_client(&arc.Arc[Lease])
 new_user_store(&arc.Arc[Lease]) !arc.Arc[Lease]
 new_workspace_store(&arc.Arc[Lease]) !arc.Arc[Lease]
 new_session() !arc.Arc[Lease]
 unavailable_node_runtime() arc.Arc[Lease]
 set_global_state(arc.Arc[AppState])
 init_workspace(&arc.Arc[AppState])
 init_editor()
 init_preview(&arc.Arc[AppState])
 open_centered_window(int,int) !u64
 setup_ui_font(u64)
 local_project(&arc.Arc[AppState],bool) !arc.Arc[Lease]
 new_workspace(u64,&arc.Arc[Lease],&arc.Arc[AppState]) !arc.Arc[Lease]
 new_component_preview(arc.Weak[Lease],arc.Arc[Lease],arc.Arc[Lease],arc.Arc[Lease],u64) !arc.Arc[Lease]
 add_active_pane_item(&arc.Arc[Lease],arc.Arc[Lease],bool)
 attach_workspace(u64,arc.Arc[Lease])
 activate(bool)
 quit()
}
pub fn quit(mut host Host){host.quit()}
pub fn run_example(version &string,mut host Host) !{
 host.init_warn_logging()
 host.init_components()
 host.register_quit()
 host.bind_key('cmd-q','Quit')
 host.init_release_channel(version)
 host.install_database()
 host.load_embedded_fonts()!
 host.set_http_client(&'component_preview')!
 fs:=host.new_real_fs()!
 host.set_global_fs(fs.clone())
 host.init_settings()!
 host.init_base_themes()!
 languages:=host.new_language_registry()!
 client:=host.production_client()!
 host.init_client(&client)
 users:=host.new_user_store(&client)!
 workspaces:=host.new_workspace_store(&client)!
 session:=host.new_session()!
 node:=host.unavailable_node_runtime()
 state:=arc.new(AppState{languages:languages,client:client,user_store:users,workspace_store:workspaces,fs:fs,node_runtime:node,session:session})
 host.set_global_state(state.clone())
 host.init_workspace(&state)
 host.init_editor()
 host.init_preview(&state)
 window:=host.open_centered_window(1200,800)!
 host.setup_ui_font(window)
 project:=host.local_project(&state,false)!
 workspace:=host.new_workspace(window,&project,&state)!
 preview:=host.new_component_preview(workspace.downgrade(),project,state.get().languages.clone(),state.get().user_store.clone(),window)!
 host.add_active_pane_item(&workspace,preview,true)
 host.attach_workspace(window,workspace)
 host.activate(true)
}
// The application supplies the actual V UI component-preview view.
pub fn preview_frame(width f64,height f64) ui.Rect{return ui.rect(0,0,width,height)}
