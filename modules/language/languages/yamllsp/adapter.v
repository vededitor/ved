// SPDX-License-Identifier: GPL-3.0-or-later
module yamllsp

import os
import json2
import sync.arc
import modules.language.languages.tailwindcsslsp as sibling

pub const server_name='yaml-language-server'
pub const package_name='yaml-language-server'
pub const server_path='node_modules/yaml-language-server/bin/yaml-language-server'
pub struct YamlLspAdapter {node arc.Arc[sibling.Runtime]}
pub fn new(node arc.Arc[sibling.Runtime]) YamlLspAdapter {return YamlLspAdapter{node:node}}
pub fn (adapter &YamlLspAdapter) name() string {return server_name}
pub fn (adapter &YamlLspAdapter) fetch_latest_server_version() !string {return adapter.node.get().npm_package_latest_version(&package_name)}
pub fn server_binary_arguments(path &string) []string {return [path.clone(),'--stdio']}
pub fn (adapter &YamlLspAdapter) check_if_user_installed() ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=host.which(&server_name) or {return none}
 return sibling.LanguageServerBinary{path:path,env:host.shell_env(),arguments:['--stdio']}
}
pub fn (adapter &YamlLspAdapter) fetch_server_binary(dir &string) !sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path)
 packages:=[package_name]
 host.npm_install_latest_packages(dir,&packages)!
 return sibling.LanguageServerBinary{path:host.binary_path()!,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &YamlLspAdapter) check_if_version_installed(version &string,dir &string) ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path)
 if host.should_install_npm_package(&package_name,&path,dir,version){return none}
 node:=host.binary_path() or {return none}
 return sibling.LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub fn (adapter &YamlLspAdapter) cached_server_binary(dir &string) ?sibling.LanguageServerBinary {
 host:=adapter.node.get()
 path:=os.join_path(dir.clone(),server_path)
 if !host.exists(&path){message:='missing executable in directory ${path}';host.log_error(&message);return none}
 node:=host.binary_path() or {message:=err.msg();host.log_error(&message);return none}
 return sibling.LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub interface SettingsHost {
 // Tab size uses YAML language settings at the empty path in the worktree.
 yaml_tab_size() int
 resolve_relative_path(&string) string
}
// Rewrite only schema keys beginning with '.' or '~'; other URL/path keys
// remain unchanged. Non-object yaml settings are passed through.
pub fn worktree_root(settings json2.Any,host &SettingsHost) json2.Any {
 if settings is map[string]json2.Any {
  mut root:=settings.as_map()
  if yaml:=root['yaml'] {
   if yaml is map[string]json2.Any {
    mut config:=yaml.as_map()
    if schemas:=config['schemas'] {
     config.delete('schemas')
     if schemas is map[string]json2.Any {
      values:=schemas.as_map()
      mut mapped:=map[string]json2.Any{}
      for key,value in values {
       resolved:=if key.starts_with('.') || key.starts_with('~'){host.resolve_relative_path(&key)}else{key.clone()}
       mapped[resolved]=value
      }
      config['schemas']=json2.Any(mapped)
     }
    }
    root['yaml']=json2.Any(config)
   }
  }
  return json2.Any(root)
 }
 return settings
}
pub fn (adapter &YamlLspAdapter) workspace_configuration(host &SettingsHost) !string {
 runtime:=adapter.node.get()
 defaults:='{"[yaml]":{"editor.tabSize":${host.yaml_tab_size()}},"yaml":{"format":{"enable":true}}}'
 if overrides:=runtime.settings(&server_name) {
  parsed:=json2.raw_decode(overrides)!
  resolved:=worktree_root(parsed,host)
  encoded:=json2.encode(resolved)
  return runtime.merge_json(&defaults,&encoded)
 }
 return defaults
}
