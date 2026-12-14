// SPDX-License-Identifier: GPL-3.0-or-later
module applycodeactiontool

import sync.arc
import strings
import modules.agent.getcodeactionstool as actions
import modules.gpui.gpuiappcontext as context

pub const name='apply_code_action'
pub const kind='other'
// Apply a code action from the list returned by get_code_actions. The list
// is consumed after a request; the next application needs a fresh list.
pub struct ApplyCodeActionToolInput implements IClone {
pub:
 // One-based action index.
 index u32
}
pub struct ApplyCodeActionTool {
 project context.Entity
 code_action_store context.Entity
}
pub fn new(project context.Entity,store context.Entity) ApplyCodeActionTool{
 return ApplyCodeActionTool{project:project,code_action_store:store}
}
pub interface Host {
 receive_input() !ApplyCodeActionToolInput
 action_title(&context.Entity,u32) ?string
 // Atomically take the pending actions out of the shared entity.
 take_pending(&context.Entity) ?actions.PendingCodeActions
 // Apply in the project and return owned paths for changed buffers.
 apply_code_action(&context.Entity,context.Entity,actions.CodeAction,bool) ![]string
}
pub fn (tool &ApplyCodeActionTool) initial_title(input ?ApplyCodeActionToolInput,host &Host) string{
 if value:=input{
  if value.index>0{
   if title:=host.action_title(&tool.code_action_store,value.index-1){return 'Apply code action: ${title}'}
  }
  return 'Apply code action #${value.index}'
 }
 return 'Apply code action'
}
pub fn checked_index(index u32,count int) !int{
 if index==0{return error('Index must be 1 or greater.')}
 if u64(index)>u64(count){return error('Index ${index} is out of range. There were ${count} code action(s) available.')}
 return int(index-1)
}
// The asynchronous task owns its Arc. Taking the store transfers ownership
// of its buffer and actions. Unused actions are dropped, not retained.
pub fn run(tool arc.Arc[ApplyCodeActionTool],host &Host) !string{
 input:=host.receive_input() or {return error('Failed to receive tool input: ${err.msg()}')}
 pending:=host.take_pending(&tool.get().code_action_store) or {return error('No code actions available. Call get_code_actions first.')}
 index:=checked_index(input.index,pending.actions.len)!
 mut list:=pending.actions
 list.reverse_in_place()
 for _ in 0 .. index{drop_owned(list.pop())}
 action:=list.pop()
 title:=action.title.clone()
 paths:=host.apply_code_action(&tool.get().project,pending.buffer,action,true) or {return error("Failed to apply code action '${title}': ${err.msg()}")}
 if paths.len==0{return "Code action '${title}' was applied but made no changes."}
 mut output:=strings.new_builder(128)
 output.writeln("Applied code action '${title}'. Modified ${paths.len} file(s):")
 for path in paths{
  display:=if path.len>0{path.clone()}else{'<untitled>'}
  output.writeln('- ${display}')
 }
 return output.str()
}
