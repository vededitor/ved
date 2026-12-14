// SPDX-License-Identifier: GPL-3.0-or-later
module settingsfacade

import modules.settings.settingscontent

pub struct CopilotSettings implements IClone {pub: enterprise_uri ?string}
// SettingsContent's Copilot adapter supplies the optional enterprise URI.
pub fn copilot_settings(uri ?string) CopilotSettings {return CopilotSettings{enterprise_uri:uri}}
pub struct ActiveSettingsProfileName implements IClone {pub: name string}
pub type WorktreeId = usize
pub fn from_usize(id usize) WorktreeId{return WorktreeId(id)}
pub fn from_proto(id u64) WorktreeId{return WorktreeId(usize(id))}
pub fn (id WorktreeId) to_proto() u64{return u64(id)}
pub fn (id WorktreeId) to_usize() usize{return usize(id)}
pub fn (id WorktreeId) str() string{return usize(id).str()}

pub interface UserSettingsContentExt {
 profile(&string) ?settingscontent.SettingsProfile
 release_override(&string) ?settingscontent.SettingsContent
 platform_override(&string) ?settingscontent.SettingsContent
}
pub fn for_profile(content &UserSettingsContentExt,active ?ActiveSettingsProfileName) ?settingscontent.SettingsProfile{
 name:=active or {return none}
 return content.profile(&name.name)
}
pub fn for_release_channel(content &UserSettingsContentExt,channel &string) ?settingscontent.SettingsContent{return content.release_override(channel)}
pub fn for_os(content &UserSettingsContentExt,platform &string) ?settingscontent.SettingsContent{return content.platform_override(platform)}

// Dev builds read assets from the checkout at runtime rather than embedding.
// The asset host handles both development and embedded distribution assets.
pub interface SettingsAssets {read_asset(&string) !string}
pub interface Host {
mut:
 install_settings(string) !
 observe_active_profile()
}
pub fn init(assets &SettingsAssets,mut host Host) ! {
 host.install_settings(default_settings(assets)!)!
 host.observe_active_profile()
}
pub fn default_settings(assets &SettingsAssets) !string{return assets.read_asset(&'settings/default.json')}
pub fn default_semantic_token_rules(assets &SettingsAssets) !string{return assets.read_asset(&'settings/default_semantic_token_rules.json')}
pub fn default_keymap_path() string{
 $if macos {return 'keymaps/default-macos.json'}
 $else $if windows {return 'keymaps/default-windows.json'}
 $else {return 'keymaps/default-linux.json'}
}
pub fn default_keymap(assets &SettingsAssets) !string {path:=default_keymap_path();return assets.read_asset(&path)}
pub const vim_keymap_path='keymaps/vim.json'
pub fn vim_keymap(assets &SettingsAssets) !string{return assets.read_asset(&vim_keymap_path)}
// Specific overrides load after base keymaps and before user bindings.
pub fn specific_overrides_keymap_path() string{
 $if macos {return 'keymaps/specific-overrides-macos.json'}
 $else {return 'keymaps/specific-overrides.json'}
}
pub fn initial_user_settings_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_user_settings.json')}
pub fn initial_server_settings_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_server_settings.json')}
pub fn initial_project_settings_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_local_settings.json')}
pub fn initial_keymap_content(assets &SettingsAssets) !string{return assets.read_asset(&'keymaps/initial.json')}
pub fn initial_tasks_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_tasks.json')}
pub fn initial_worktree_setup_tasks_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_worktree_setup_tasks.json')}
pub fn initial_debug_tasks_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_debug_tasks.json')}
pub fn initial_local_debug_tasks_content(assets &SettingsAssets) !string{return assets.read_asset(&'settings/initial_local_debug_tasks.json')}
