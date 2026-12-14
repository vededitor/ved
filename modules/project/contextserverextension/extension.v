// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverextension

import sync.arc
import json2
import modules.project.contextserverstore
import modules.gpui.gpuiappcontext as context

pub struct ExtensionProject implements IClone {
pub:
 ids []u64
}
pub fn (project &ExtensionProject) worktree_ids() []u64 { return project.ids.clone() }
pub struct ExtensionCommand implements IClone {
pub:
 command string
 args []string
 env map[string]string
}
// Configuration is a typed optional wire value until the extension schema
// adapter is available. The command path is resolved by the extension.
pub struct ConfigurationResult {
pub:
 configuration ?json2.Any
}
pub interface Extension {
 context_server_command(arc.Arc[string],arc.Arc[ExtensionProject]) !ExtensionCommand
 context_server_configuration(arc.Arc[string],arc.Arc[ExtensionProject]) !ConfigurationResult
 path_from_extension(&string) string
}
pub interface WorktreeHost {
 visible_worktree_ids(&context.Entity) ![]u64
 log_debug(string)
}
pub fn extension_project(worktree_store &context.Entity,host &WorktreeHost) !arc.Arc[ExtensionProject] {
 ids := host.visible_worktree_ids(worktree_store)!
 return arc.new(ExtensionProject{ids:ids})
}
pub struct ContextServerDescriptor {
pub:
 id arc.Arc[string]
 extension arc.Arc[Extension]
}
pub fn (descriptor &ContextServerDescriptor) clone() ContextServerDescriptor {
 return ContextServerDescriptor{id:descriptor.id.clone(),extension:descriptor.extension.clone()}
}
pub fn (descriptor &ContextServerDescriptor) command(worktree_store context.Entity,host &WorktreeHost) !contextserverstore.Command {
 project := extension_project(&worktree_store,host)!
 command := descriptor.extension.get().context_server_command(descriptor.id.clone(),project)!
 path := descriptor.extension.get().path_from_extension(&command.command)
 // Log the server identity without copying environment secrets into logs.
 host.log_debug('loaded command for context server ${*descriptor.id.get()}')
 return contextserverstore.Command{path:path,args:command.args,env:contextserverstore.Environment{present:true,values:command.env},timeout:none}
}
pub fn (descriptor &ContextServerDescriptor) configuration(worktree_store context.Entity,host &WorktreeHost) !ConfigurationResult {
 project := extension_project(&worktree_store,host)!
 result := descriptor.extension.get().context_server_configuration(descriptor.id.clone(),project)!
 host.log_debug('loaded configuration for context server ${*descriptor.id.get()}')
 return result
}

// The registry entity and extension-host proxy are application-owned.
// The host performs the actual entity update and async task scheduling;
// descriptors and captured IDs are shared, retained owners.
pub interface RegistryHost {
 default_global_registry() context.Entity
 register_context_server_proxy(ContextServerDescriptorRegistryProxy)
 register_descriptor(&context.Entity,arc.Arc[string],arc.Arc[ContextServerDescriptor])
 unregister_descriptor(&context.Entity,&string)
}
pub struct ContextServerDescriptorRegistryProxy {
 registry context.Entity
}
pub fn init(host &RegistryHost) {
 proxy := ContextServerDescriptorRegistryProxy{registry:host.default_global_registry()}
 host.register_context_server_proxy(proxy)
}
pub fn (proxy &ContextServerDescriptorRegistryProxy) register_context_server(extension arc.Arc[Extension],id arc.Arc[string],host &RegistryHost) {
 descriptor := arc.new(ContextServerDescriptor{id:id.clone(),extension:extension})
 host.register_descriptor(&proxy.registry,id,descriptor)
}
pub fn (proxy &ContextServerDescriptorRegistryProxy) unregister_context_server(id arc.Arc[string],host &RegistryHost) {
 host.unregister_descriptor(&proxy.registry,id.get())
}
