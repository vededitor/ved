// SPDX-License-Identifier: GPL-3.0-or-later
module getcodeactionstool

import sync.arc
import strings
import modules.gpui.gpuiappcontext as context
import modules.editor.inlayhints

pub const name = 'get_code_actions'
pub const kind = 'search'

// Gets the available code actions at a symbol location from the language
// server. Code actions include quick fixes, refactorings and other automated
// transformations (e.g. Add missing import, Extract to function).
//
// Returns a numbered list of actions. Use apply_code_action with the
// corresponding number to apply one. Before calling this tool, use read_file
// or grep to find the exact symbol name and line number.
pub struct SymbolLocator implements IClone {
pub:
 // Relative path containing the symbol.
 file_path string
 // One-based line number from outlines or grep results.
 line u32
 // Name of the symbol (function, type, variable, etc.).
 symbol_name string
}
pub struct GetCodeActionsToolInput implements IClone {
pub:
 // The symbol to get code actions for.
 symbol SymbolLocator
}
pub struct ResolvedSymbol implements Owned {
pub:
 buffer context.Entity
 position inlayhints.Anchor
}
// The LSP code action and edit payload stay in the project-owned handle,
// which must survive until apply_code_action consumes it.
pub struct CodeAction implements Owned {
pub:
 title string
 payload context.Value
}
pub struct PendingCodeActions implements Owned {
pub:
 actions []CodeAction
 buffer context.Entity
}

pub struct GetCodeActionsTool {
 project context.Entity
 code_action_store context.Entity
}
pub fn new(project context.Entity,code_action_store context.Entity) GetCodeActionsTool {
 return GetCodeActionsTool{project:project,code_action_store:code_action_store}
}
pub fn (tool &GetCodeActionsTool) initial_title(input ?GetCodeActionsToolInput) string {
 if value := input { return 'Get code actions for `${value.symbol.symbol_name}`' }
 return 'Get code actions'
}

pub struct CodeActionsResult {
pub:
 actions []CodeAction
}
// AgentTool input, SymbolLocator resolution, Project LSP request and store
// entity update are the typed sibling boundaries. The request is for an
// empty range at the resolved symbol anchor, without a code-action kind filter.
pub interface ToolHost {
 receive_input() !GetCodeActionsToolInput
 resolve_symbol(&context.Entity,&SymbolLocator) !ResolvedSymbol
 code_actions(&context.Entity,&context.Entity,inlayhints.Anchor,inlayhints.Anchor) !CodeActionsResult
 set_pending(&context.Entity,?PendingCodeActions)
}
// The task owns the Arc<Self> and its captured entity handles until it
// finishes. The host performs the actual async receive/request operations.
pub fn run(tool arc.Arc[GetCodeActionsTool],host &ToolHost) !string {
 input := host.receive_input() or { return error('Failed to receive tool input: ${err.msg()}') }
 resolved := host.resolve_symbol(&tool.get().project,&input.symbol)!
 result := host.code_actions(&tool.get().project,&resolved.buffer,resolved.position,resolved.position) or {
  return error('Failed to get code actions: ${err.msg()}')
 }
 if result.actions.len == 0 {
  host.set_pending(&tool.get().code_action_store,none)
  return "No code actions available for '${input.symbol.symbol_name}' at this location."
 }
 mut output := strings.new_builder(256)
 output.writeln('Found ${result.actions.len} code action(s):')
 for i in 0 .. result.actions.len {
  output.writeln('${i+1}. ${result.actions[i].title}')
 }
 output.write_string('\nUse apply_code_action with the number of the action you want to apply.')
 host.set_pending(&tool.get().code_action_store,PendingCodeActions{actions:result.actions,buffer:resolved.buffer})
 return output.str()
}
