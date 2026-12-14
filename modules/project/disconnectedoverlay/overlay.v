// SPDX-License-Identifier: GPL-3.0-or-later
module disconnectedoverlay

import ui
import sync.arc

// Remote connection details belong to the remote subsystem. The connection
// handle retains its options until the reconnect task consumes it.
pub struct RemoteConnectionOptions {
pub:
 display_name string
 host_id u64
}
pub struct Workspace {
pub:
 id u64
 root_paths []string
 app_state_id u64
}
pub struct ReconnectRequest {
pub:
 connection arc.Arc[RemoteConnectionOptions]
 paths []string
 app_state_id u64
 requesting_window u64
}
pub struct DisconnectedOverlay {
 workspace arc.Weak[Workspace]
 connection ?arc.Arc[RemoteConnectionOptions]
 server_not_running bool
pub mut:
 finished bool
}

pub enum ProjectEvent { other disconnected_from_host disconnected_from_remote }
pub interface Host {
mut:
 subscribe_project(u64,u64)
 dismiss()
 requesting_multi_workspace_window() ?u64
 reconnect(ReconnectRequest) !
 prompt_error(string,string)
 close_window()
}
pub fn register(workspace_id u64,window ?u64,mut host Host) {
 if id:=window {host.subscribe_project(workspace_id,id)}
}
pub fn from_event(workspace &arc.Arc[Workspace],event ProjectEvent,options ?arc.Arc[RemoteConnectionOptions],server_not_running bool) ?DisconnectedOverlay {
 if event==.other {return none}
 return DisconnectedOverlay{workspace:workspace.downgrade(),connection:options,server_not_running:event==.disconnected_from_remote && server_not_running}
}
pub fn (overlay &DisconnectedOverlay) on_before_dismiss() bool {return overlay.finished}
pub fn (overlay &DisconnectedOverlay) fade_out_background() bool {return true}
pub fn (overlay &DisconnectedOverlay) can_reconnect() bool {return overlay.connection!=none}
pub fn (overlay &DisconnectedOverlay) message(restore_unsaved bool) string {
 if overlay.connection==none {return 'Your connection to the remote project has been lost.'}
 options:=overlay.connection or {return 'Your connection to the remote project has been lost.'}
 reason:=if overlay.server_not_running {'process exiting unexpectedly'} else {'not responding'}
 autosave:=if restore_unsaved {'\nUnsaved changes are stored locally.'} else {''}
 return 'Your connection to ${options.get().display_name} has been lost due to the server ${reason}.${autosave}'
}
pub fn (mut overlay DisconnectedOverlay) cancel(mut host Host) {overlay.finished=true;host.dismiss()}
pub fn (mut overlay DisconnectedOverlay) handle_reconnect(mut host Host) {
 overlay.finished=true
 host.dismiss()
 if overlay.connection!=none {
  connection:=overlay.connection or {return}
  overlay.reconnect_to_remote_project(connection.clone(),mut host)
 }
}
pub fn (overlay &DisconnectedOverlay) reconnect_to_remote_project(connection arc.Arc[RemoteConnectionOptions],mut host Host) {
 workspace:=overlay.workspace.upgrade() or {return}
 window:=host.requesting_multi_workspace_window() or {return}
 ws:=workspace.get()
 request:=ReconnectRequest{connection:connection,paths:ws.root_paths.clone(),app_state_id:ws.app_state_id,requesting_window:window}
 host.reconnect(request) or {host.prompt_error('Failed to reconnect',err.msg())}
}
pub struct Theme {pub: bg u32; text u32; border u32; accent u32}
pub fn (overlay &DisconnectedOverlay) render(frame ui.Rect,restore_unsaved bool,theme Theme) ui.Element {
 width:=f64(384)
 height:=f64(196)
 mut children:=[]ui.Element{}
 children << ui.label('','Disconnected',ui.rect(16,12,width-32,28),ui.TextStyle{color:theme.text,size:18})
 children << ui.Element{kind:.button,id:'cancel',action_id:'cancel',text:'×',frame:ui.rect(width-42,8,32,32),enabled:true}
 children << ui.label('',overlay.message(restore_unsaved),ui.rect(16,48,width-32,90),ui.TextStyle{color:theme.text,size:13,lines:0})
 x:=if overlay.can_reconnect(){width-244}else{width-132}
 children << ui.Element{kind:.button,id:'close-window',action_id:'close-window',text:'Close Window',frame:ui.rect(x,height-44,116,32),enabled:true}
 if overlay.can_reconnect(){children << ui.Element{kind:.button,id:'reconnect',action_id:'reconnect',text:'Reconnect',frame:ui.rect(width-120,height-44,104,32),enabled:true}}
 return ui.view('disconnected-overlay',frame,ui.BoxStyle{transparent:true},[
  ui.view('disconnected',ui.rect((frame.width-width)/2,(frame.height-height)/2,width,height),ui.BoxStyle{bg:theme.bg,border_color:theme.border,radius:8,border_left:1,border_right:1,border_top:1,border_bottom:1},children)
 ])
}
