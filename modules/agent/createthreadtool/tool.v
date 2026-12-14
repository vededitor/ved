// SPDX-License-Identifier: GPL-3.0-or-later
module createthreadtool

import sync.arc
import json

pub const name = 'create_thread'

// Only after explicit user approval. A sibling has no access to this thread's
// history; its prompt must contain all necessary context. No session control
// or results are returned to the parent. Optional worktrees are detached.
pub struct CreateThreadToolInput implements IClone {
pub:
 title string
 prompt string
 agent ?string
 model ?string
 use_new_worktree bool
 worktree_name ?string
 base_ref ?string
}
pub struct SiblingThreadRequest implements Owned {
pub:
 title string
 prompt string
 agent_id ?string
 model ?string
 use_new_worktree bool
 worktree_name ?string
 base_ref ?string
}
pub struct Success implements IClone {
pub:
 title string
 agent_id string
 model ?string
 warning ?string
}
pub struct Failure implements IClone {pub: error string}
pub type CreateThreadToolOutput = Success | Failure
pub interface ThreadEnvironment {
 // Host enforces the user's explicit approval and project/worktree policy.
 create_sibling_thread(SiblingThreadRequest) !Success
}
pub interface ToolInput {
 receive() !CreateThreadToolInput
}
pub struct CreateThreadTool {
 environment arc.Arc[ThreadEnvironment]
}
pub fn new(environment arc.Arc[ThreadEnvironment]) CreateThreadTool {
 return CreateThreadTool{environment:environment}
}
pub fn kind() string {return 'other'}
pub fn initial_title(input ?CreateThreadToolInput,fallback_title ?string) string {
 if value:=input {return 'Create thread: ${value.title}'}
 if title:=fallback_title {return 'Create thread: ${title}'}
 return 'Create thread'
}
pub fn serialize_output(output &CreateThreadToolOutput) string {
 return match output {
  Success {json.encode(output)}
  Failure {json.encode(output)}
 }
}
// The scheduled task owns this Arc and the input; environment lifetime is
// independent of the originating view. No implicit thread creation occurs.
pub fn run(tool arc.Arc[CreateThreadTool],input &ToolInput,approved bool) CreateThreadToolOutput {
 if !approved {return Failure{error:'Creating another thread requires explicit user approval'}}
 value:=input.receive() or {return Failure{error:'Failed to receive tool input: ${err.msg()}'}}
 request:=SiblingThreadRequest{title:value.title,prompt:value.prompt,agent_id:value.agent,model:value.model,use_new_worktree:value.use_new_worktree,worktree_name:value.worktree_name,base_ref:value.base_ref}
 info:=tool.get().environment.get().create_sibling_thread(request) or {return Failure{error:err.msg()}}
 return info
}
