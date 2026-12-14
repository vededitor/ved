// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/languages/src/css.rs; the node runtime remains a shared owner.
module csslsp

import os
import sync.arc
import modules.language.languages.tailwindcsslsp as sibling

pub const server_name='vscode-css-language-server'
pub const package_name='vscode-langservers-extracted'
pub const server_path='node_modules/vscode-langservers-extracted/bin/vscode-css-language-server'

pub struct CssLspAdapter {
 node arc.Arc[sibling.Runtime]
}
pub fn new(node arc.Arc[sibling.Runtime]) CssLspAdapter {
 return CssLspAdapter{node:node}
}
pub fn (adapter &CssLspAdapter) name() string {return server_name}
pub fn (adapter &CssLspAdapter) fetch_latest_server_version() !string {
 return adapter.node.get().npm_package_latest_version(&package_name)
}
pub fn server_binary_arguments(path &string) []string {return [path.clone(),'--stdio']}
pub fn (adapter &CssLspAdapter) check_if_user_installed() ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=host.which(&server_name) or {return none}
 return sibling.LanguageServerBinary{path:path,env:host.shell_env(),arguments:['--stdio']}
}
// The caller's asynchronous job retains the node owner until installation
// or cached-binary inspection completes.
pub fn (adapter &CssLspAdapter) fetch_server_binary(dir &string) !sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path)
 packages:=[package_name]
 host.npm_install_latest_packages(dir,&packages)!
 return sibling.LanguageServerBinary{path:host.binary_path()!,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &CssLspAdapter) check_if_version_installed(version &string,dir &string) ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path)
 if host.should_install_npm_package(&package_name,&path,dir,version){return none}
 node:=host.binary_path() or {return none}
 return sibling.LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &CssLspAdapter) cached_server_binary(dir &string) ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path)
 if !host.exists(&path){message:='missing executable in directory ${path}';host.log_error(&message);return none}
 node:=host.binary_path() or {message:=err.msg();host.log_error(&message);return none}
 return sibling.LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &CssLspAdapter) initialization_options() string {return '{"provideFormatter":true}'}
pub fn (adapter &CssLspAdapter) workspace_configuration() !string {
 host:=adapter.node.get()
 defaults:='{"css":{"lint":{}},"less":{"lint":{}},"scss":{"lint":{}}}'
 if overrides:=host.settings(&server_name){return host.merge_json(&defaults,&overrides)}
 return defaults
}
