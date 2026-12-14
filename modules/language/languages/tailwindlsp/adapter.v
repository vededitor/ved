// SPDX-License-Identifier: GPL-3.0-or-later
module tailwindlsp

import os
import json2
import sync.arc
import modules.language.languages.tailwindcsslsp as sibling

pub const server_name='tailwindcss-language-server'
pub const package_name='@tailwindcss/language-server'
pub fn server_path() string {
 $if windows {return 'node_modules/@tailwindcss/language-server/bin/tailwindcss-language-server'}
 $else {return 'node_modules/.bin/tailwindcss-language-server'}
}
pub struct TailwindLspAdapter {
 node arc.Arc[sibling.Runtime]
}
pub fn new(node arc.Arc[sibling.Runtime]) TailwindLspAdapter {return TailwindLspAdapter{node:node}}
pub fn (adapter &TailwindLspAdapter) name() string {return server_name}
pub fn (adapter &TailwindLspAdapter) fetch_latest_server_version() !string {
 return adapter.node.get().npm_package_latest_version(&package_name)
}
pub fn server_binary_arguments(path &string) []string {return [path.clone(),'--stdio']}
pub fn (adapter &TailwindLspAdapter) check_if_user_installed() ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=host.which(&server_name) or {return none}
 return sibling.LanguageServerBinary{path:path,env:host.shell_env(),arguments:['--stdio']}
}
// An async caller retains the shared node owner for the operation.
pub fn (adapter &TailwindLspAdapter) fetch_server_binary(dir &string) !sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path())
 packages:=[package_name]
 host.npm_install_latest_packages(dir,&packages)!
 return sibling.LanguageServerBinary{path:host.binary_path()!,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &TailwindLspAdapter) check_if_version_installed(version &string,dir &string) ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path())
 if host.should_install_npm_package(&package_name,&path,dir,version) {return none}
 node:=host.binary_path() or {return none}
 return sibling.LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &TailwindLspAdapter) cached_server_binary(dir &string) ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path())
 if !host.exists(&path) {message:='missing executable in directory ${path}';host.log_error(&message);return none}
 node:=host.binary_path() or {message:=err.msg();host.log_error(&message);return none}
 return sibling.LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub fn initialization_options() string {return '{"provideFormatter":true}'}
pub fn workspace_configuration(settings &string) !string {
 parsed:=json2.raw_decode(*settings)!
 mut values:=parsed.as_map()
 // Only missing keys receive defaults; existing false/null values are preserved.
 if 'emmetCompletions' !in values {values['emmetCompletions']=json2.Any(true)}
 if 'includeLanguages' !in values {
  values['includeLanguages']=json2.raw_decode('{"html":"html","css":"css","javascript":"javascript","typescript":"typescript","typescriptreact":"typescriptreact"}')!
 }
 return '{"tailwindCSS":'+json2.encode(values)+'}'
}
pub fn (adapter &TailwindLspAdapter) configuration() !string {
 settings:=adapter.node.get().settings(&server_name) or {'{}'}
 return workspace_configuration(&settings)
}
pub fn language_ids() map[string]string {
 return {'Astro':'astro','HTML':'html','Gleam':'html','CSS':'css','JavaScript':'javascript','TypeScript':'typescript','TSX':'typescriptreact','Svelte':'svelte','Elixir':'elixir','HEEx':'heex','ERB':'erb','HTML+ERB':'erb','PHP':'php','Vue.js':'vue'}
}
