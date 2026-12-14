// SPDX-License-Identifier: GPL-3.0-or-later
module renametool

import sync.arc
import strings
import modules.agent.symbollocator

pub const name='rename_symbol'
pub const kind='other'
// Semantic project rename through the language server. Resolve the exact
// symbol and source line first; the language server determines the occurrences.
pub struct RenameToolInput implements IClone {
pub:
 symbol symbollocator.SymbolLocator
 new_name string
}
pub struct RenameTool {
 project arc.Arc[symbollocator.Project]
}
pub fn new(project arc.Arc[symbollocator.Project]) RenameTool{return RenameTool{project:project}}
pub interface Host {
 receive_input() !RenameToolInput
 // Performs the editor's LSP rename and returns changed buffer handles.
 perform_rename(&symbollocator.Project,arc.Arc[symbollocator.Buffer],symbollocator.Anchor,string) ![]arc.Arc[symbollocator.Buffer]
 save_buffers(&symbollocator.Project,[]arc.Arc[symbollocator.Buffer]) !
}
pub fn initial_title(input ?RenameToolInput) string{
 if value:=input{return 'Rename `${value.symbol.symbol_name}` to `${value.new_name}`'}
 return 'Rename symbol'
}
pub fn run(tool arc.Arc[RenameTool],host &Host) !string{
 input:=host.receive_input() or {return error('Failed to receive tool input: ${err.msg()}')}
 project:=tool.get().project.get()
 resolved:=input.symbol.resolve(project)!
 transaction:=host.perform_rename(project,resolved.buffer,resolved.position,input.new_name.clone()) or {return error('Rename failed: ${err.msg()}')}
 if transaction.len==0{return "No changes were made. The language server could not rename '${input.symbol.symbol_name}'."}
 // A unique set of changed buffers is saved, with a retained reference
 // for each save operation. The transaction remains available for reporting.
 mut seen:=map[u64]bool{}
 mut buffers:=[]arc.Arc[symbollocator.Buffer]{}
 for i in 0 .. transaction.len{
  id:=transaction[i].get().id()
  if id in seen{continue}
  seen[id]=true
  buffers<<transaction[i].clone()
 }
 host.save_buffers(project,buffers) or {return error('Rename succeeded, but failed to save renamed files: ${err.msg()}')}
 mut output:=strings.new_builder(128)
 output.writeln('Renamed `${input.symbol.symbol_name}` to `${input.new_name}` in ${transaction.len} file(s):')
 for i in 0 .. transaction.len{
  path:=transaction[i].get().file_path() or {'<untitled>'}
  output.writeln('- ${path}')
 }
 return output.str()
}
