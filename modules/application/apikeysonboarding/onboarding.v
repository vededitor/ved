// SPDX-License-Identifier: GPL-3.0-or-later
module apikeysonboarding

import ui
import modules.ui.iconnames
import modules.ui.uidivider

pub enum IconKind {icon svg}
pub struct IconOrSvg implements IClone {
pub:
 kind IconKind
 icon iconnames.IconName
 svg_path string
}
pub struct ProviderInfo implements IClone {
pub:
 id string
 name string
 icon IconOrSvg
 authenticated bool
}
pub struct ConfiguredProvider implements IClone {
pub:
 icon IconOrSvg
 name string
}
pub enum RegistryEvent {provider_state_changed added_provider removed_provider providers_changed other}
pub interface Registry {
 visible_providers() []ProviderInfo
 zed_cloud_provider_id() string
mut:
 // The subscription is detached and scoped to the host view's lifetime.
 subscribe_provider_events()
}
pub struct ApiKeysWithProviders {
mut:
 configured_providers []ConfiguredProvider
}
pub fn compute_configured_providers(registry &Registry) []ConfiguredProvider {
 providers:=registry.visible_providers()
 cloud:=registry.zed_cloud_provider_id()
 mut result:=[]ConfiguredProvider{}
 for i in 0 .. providers.len {
  provider:=&providers[i]
  if provider.authenticated&&provider.id!=cloud {
   result << ConfiguredProvider{icon:provider.icon.clone(),name:provider.name.clone()}
  }
 }
 return result
}
pub fn new(mut registry Registry) ApiKeysWithProviders {
 registry.subscribe_provider_events()
 return ApiKeysWithProviders{configured_providers:compute_configured_providers(registry)}
}
pub fn (mut view ApiKeysWithProviders) on_registry_event(event RegistryEvent,registry &Registry) {
 if event!=.other {view.configured_providers=compute_configured_providers(registry)}
}
pub struct Theme {pub: background u32; panel u32; border u32; muted u32; text u32}
pub interface IconHost {
 render_icon(&IconOrSvg,ui.Rect,u32) ui.Element
 measure_label(&string) f64
}
pub fn (view &ApiKeysWithProviders) render(frame ui.Rect,theme Theme,host &IconHost) ui.Element {
 mut children:=[]ui.Element{}
 message:='Start now using API keys from your environment for the following providers:'
 info:=IconOrSvg{icon:.info}
 children << host.render_icon(&info,ui.rect(8,8,12,12),theme.muted)
 children << ui.label('',message,ui.rect(26,4,frame.width-42,44),ui.TextStyle{color:theme.muted,lines:0})
 mut x:=f64(10)
 mut y:=f64(52)
 for i in 0 .. view.configured_providers.len {
  provider:=&view.configured_providers[i]
  width:=host.measure_label(&provider.name)+26
  if x+width>frame.width-10&&x>10{x=10;y+=24}
  children << host.render_icon(&provider.icon,ui.rect(x,y+4,12,12),theme.muted)
  children << ui.label('',provider.name.clone(),ui.rect(x+18,y,width-18,20),ui.TextStyle{color:theme.text})
  x+=width+8
 }
 return ui.view('api-keys-with-providers',ui.rect(frame.x+10,frame.y,frame.width-20,y+26),ui.BoxStyle{bg:theme.panel,border_color:theme.border,border_top:1,border_left:1,border_right:1,radius:5},children)
}
pub struct ApiKeysWithoutProviders {}
pub fn without_providers() ApiKeysWithoutProviders {return ApiKeysWithoutProviders{}}
pub fn (_ &ApiKeysWithoutProviders) render(frame ui.Rect,theme Theme) ui.Element {
 return ui.view('api-keys-without-providers',frame,ui.BoxStyle{transparent:true},[
  ui.label('','API Keys',ui.rect(0,4,70,22),ui.TextStyle{color:theme.muted,size:12}),
  uidivider.horizontal().render('api-key-divider',78,15,frame.width-78,1,16,uidivider.Theme{border:theme.border,border_variant:theme.border,background:theme.background}),
  ui.label('','• Add your own keys to use AI without signing in.',ui.rect(0,30,frame.width,26),ui.TextStyle{color:theme.text}),
  ui.Element{kind:.button,id:'configure-providers',action_id:'configure-providers',text:'Configure Providers',frame:ui.rect(0,62,frame.width,32),enabled:true},
 ])
}
pub interface ActionHost {mut: dispatch_action(string)}
pub fn configure_providers(mut host ActionHost) {host.dispatch_action('agent::OpenSettings')}
