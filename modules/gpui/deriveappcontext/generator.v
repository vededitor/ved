// SPDX-License-Identifier: Apache-2.0
module deriveappcontext

import modules.gpui.gpuimacros
import strings

// The source's procedural macro detects a field tagged app, then forwards
// all AppContext operations through it. V has no Rust proc_macro pipeline;
// this generator emits ordinary V methods using the port's Context API.
// The caller's V AST adapter provides the parsed name and generic clauses.
pub struct DeriveInput {
pub:
 ast gpuimacros.DeriveInput
 type_name string
 // Type arguments in V syntax, e.g. "['a]"; empty for non-generic types.
 type_generics string
 // Method parameters in V syntax, e.g. "'a"; empty for non-generic types.
 method_generics string
}
struct Forward {
 name string
 args string
 output string
 call_args string
}
fn forwarders() []Forward {
 return [
  Forward{'new_entity','kind context.TypeId, callback context.Callback','!context.Value','kind, callback'},
  Forward{'reserve_entity','kind context.TypeId','!context.Value','kind'},
  Forward{'insert_entity','reservation context.Value, callback context.Callback','!context.Value','reservation, callback'},
  Forward{'update_entity','handle &context.Entity, callback context.Callback','!context.Value','handle, callback'},
  Forward{'read_entity','handle &context.Entity, callback context.Callback','!context.Value','handle, callback'},
  Forward{'update_window','window context.WindowId, callback context.Callback','!context.Value','window, callback'},
  Forward{'with_window','entity_id context.EntityId, callback context.Callback','?context.Value','entity_id, callback'},
  Forward{'read_window','window context.WindowId, callback context.Callback','!context.Value','window, callback'},
  Forward{'background_spawn','future context.Value','context.Task','future'},
  Forward{'read_global','kind context.TypeId, callback context.Callback','!context.Value','kind, callback'},
 ]
}
pub fn derive_app_context(input &DeriveInput) !gpuimacros.TokenStream {
 field := gpuimacros.get_simple_attribute_field(&input.ast,'app') or {
  return error('Derive must have an @[app] attribute to detect the borrowed App field')
 }
 if input.type_name.len == 0 { return error('missing context type name') }
 receiver := input.type_name + input.type_generics
 method_generics := if input.method_generics.len == 0 { '' } else { '[' + input.method_generics + ']' }
 mut out := strings.new_builder(4096)
 out.writeln('// Generated V AppContext forwarding methods.')
 out.writeln('// Import modules.gpui.gpuiappcontext as context in the destination module.')
 for f in forwarders() {
  out.writeln('pub fn (cx &${receiver}) ${f.name}${method_generics}(${f.args}) ${f.output} {')
  out.writeln('    return cx.${field.name}.${f.name}(${f.call_args})')
  out.writeln('}')
 }
 // as_mut returns a lease bound to the lifetime of the context receiver,
 // not to the separately borrowed entity handle. The reservation and
 // callback arguments above move their owners exactly once.
 borrow_generics := if input.method_generics.len == 0 { "['borrow]" } else { '[' + input.method_generics + ", 'borrow]" }
 out.writeln("pub fn (cx &'borrow ${receiver}) as_mut${borrow_generics}(handle &context.Entity) !context.Borrow['borrow] {")
 out.writeln('    return cx.${field.name}.as_mut(handle)')
 out.writeln('}')
 return gpuimacros.tokens(out.str())
}
