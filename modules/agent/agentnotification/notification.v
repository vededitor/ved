// SPDX-License-Identifier: GPL-3.0-or-later
module agentnotification

import ui
import sync.arc
import modules.ui.iconnames

pub struct AgentNotification {
 title arc.Arc[string]
 caption ?arc.Arc[string]
 icon iconnames.IconName
 project_name ?arc.Arc[string]
}
pub fn new(title string,caption ?string,icon iconnames.IconName,project_name ?string) AgentNotification {
 mut cap:=?arc.Arc[string](none)
 mut project:=?arc.Arc[string](none)
 if value:=caption {cap=arc.new(value)}
 if value:=project_name {project=arc.new(value)}
 return AgentNotification{title:arc.new(title),caption:cap,icon:icon,project_name:project}
}
pub fn (notification &'a AgentNotification) title['a]() &'a string {return notification.title.get()}
pub struct WindowOptions {
pub:
 bounds ui.Rect
 display_id u64
 app_id string
 focus bool
 show bool=true
 popup bool=true
 movable bool
 transparent bool=true
 client_decorations bool=true
}
pub fn window_options(screen ui.Rect,display_id u64,app_id string) WindowOptions {
 return WindowOptions{bounds:ui.rect(screen.x+screen.width-450-16,screen.y+48,450,72),display_id:display_id,app_id:app_id}
}
pub enum AgentNotificationEvent { accepted dismissed }
pub interface EventHost {
mut:
 emit(AgentNotificationEvent)
}
pub fn (notification &AgentNotification) accept(mut host EventHost) {host.emit(.accepted)}
pub fn (notification &AgentNotification) dismiss(mut host EventHost) {host.emit(.dismissed)}
pub struct Theme {pub: bg u32; border u32; text u32; muted u32; accent u32}
// V UI icon renderer owns its returned element. Theme/font setup, clipping
// and right-edge gradient overlays are host responsibilities.
pub interface IconHost {
 render_icon(iconnames.IconName,ui.Rect,u32) ui.Element
 fade_overflow(ui.Rect,u32) ui.Element
}
pub fn (notification &AgentNotification) render(frame ui.Rect,theme Theme,host &IconHost) ui.Element {
 mut children:=[]ui.Element{}
 children << host.render_icon(notification.icon,ui.rect(12,12,16,18),theme.muted)
 children << ui.label('notification-title',notification.title.get().clone(),ui.rect(36,10,300,24),ui.TextStyle{color:theme.text,size:14})
 mut description:=''
 if project:=notification.project_name {description=project.get().clone()}
 if caption:=notification.caption {
  if description.len>0 {description+=' · '}
  description+=caption.get().clone()
 }
 children << ui.label('notification-description',description,ui.rect(36,36,300,20),ui.TextStyle{color:theme.muted,size:12})
 children << host.fade_overflow(ui.rect(304,10,32,46),theme.bg)
 children << ui.Element{kind:.button,id:'open',action_id:'open',text:'View',frame:ui.rect(frame.width-104,8,92,26),enabled:true}
 children << ui.Element{kind:.button,id:'dismiss',action_id:'dismiss',text:'Dismiss',frame:ui.rect(frame.width-104,38,92,26),enabled:true}
 return ui.view('agent-notification',frame,ui.BoxStyle{bg:theme.bg,border_color:theme.border,radius:12,border_left:1,border_right:1,border_top:1,border_bottom:1},children)
}
