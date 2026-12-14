// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverconfiguration

import sync.arc
import modules.extensions.extensionmanifest as manifest

pub enum Event {uninstalled installed configure_requested changed}
pub struct Workspace {pub: id u64}
pub struct LanguageRegistry {pub: id u64}
pub struct Fs {pub: id u64}
pub interface Host {
mut:
 extension_events_available() bool
 subscribe_extension_events()
 log_info(string)
 log_error(string)
 remove_context_server_settings(arc.Arc[Fs],[]string)
 active_workspace() ?arc.Weak[Workspace]
 show_modal_for_existing_server(string,arc.Arc[LanguageRegistry],arc.Weak[Workspace]) !
}
pub struct Wizard {
 registry arc.Arc[LanguageRegistry]
 fs arc.Arc[Fs]
}
pub fn init(registry arc.Arc[LanguageRegistry],fs arc.Arc[Fs],mut host Host) ?Wizard {
 if !host.extension_events_available(){
  host.log_info('No extension events global found. Skipping context server configuration wizard')
  return none
 }
 host.subscribe_extension_events()
 return Wizard{registry:registry,fs:fs}
}
// Remove settings for uninstalled extension servers; retain unrelated entries.
pub fn remove_settings[T](mut settings map[string]T,ids &[]string){
 for id in ids{settings.delete(*id)}
}
pub fn (wizard &Wizard) on_event(event Event,extension &manifest.ExtensionManifest,mut host Host) {
 if event==.changed{return}
 ids:=extension.context_servers.keys()
 if event==.uninstalled{host.remove_context_server_settings(wizard.fs.clone(),ids);return}
 if ids.len==0{return}
 workspace:=host.active_workspace() or {return}
 // The window executor awaits each modal before opening the next.
 // Weak workspace ownership allows the sequence to stop if it closes.
 for i in 0 .. ids.len{
  if workspace.upgrade()==none{return}
  host.show_modal_for_existing_server(ids[i].clone(),wizard.registry.clone(),workspace.clone()) or {host.log_error(err.msg())}
 }
}
