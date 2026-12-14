// SPDX-License-Identifier: GPL-3.0-or-later
module symbollocator

import sync.arc
import strings

// Identifies a declaration or usage using the relative file, one-based
// line number, and symbol name reported by an outline or search.
pub struct SymbolLocator implements IClone {
pub:
 file_path string
 line u32
 symbol_name string
}
pub const max_line_display_len=200
pub struct Anchor {pub: buffer_id u64; identity u64}
pub interface Buffer {
 id() u64
 file_path() ?string
 line_count() int
 line_text(int) string
 anchor_before(int,int) Anchor
}
pub interface Project {
 find_project_path(&string) ?string
 open_buffer(&string) !arc.Arc[Buffer]
}
pub struct ResolvedSymbol {
pub:
 buffer arc.Arc[Buffer]
 position Anchor
}
pub struct LocationDisplay implements IClone {
pub:
 path string
 start_line u32
 end_line u32
 snippet string
 truncated bool
}
fn snippet(text &string) string {
 chars:=text.trim_space().runes()
 mut out:=strings.new_builder(200)
 for i in 0 .. min(chars.len,max_line_display_len){out.write_string(chars[i].str())}
 return out.str().trim_space()
}
pub fn from_location(buffer &Buffer,start_row int,end_row int) LocationDisplay {
 text:=buffer.line_text(start_row)
 return LocationDisplay{path:buffer.file_path() or {'<untitled>'},start_line:u32(start_row+1),end_line:u32(end_row+1),snippet:snippet(&text),truncated:text.len>max_line_display_len}
}
pub fn (location &LocationDisplay) str() string {
 suffix:=if location.truncated{' (truncated)'}else{''}
 lines:=if location.start_line==location.end_line{location.start_line.str()}else{'${location.start_line}-${location.end_line}'}
 return '${location.path}#L${lines}${suffix}\n```\n${location.snippet}\n```'
}
// Find the first byte offset using a bounded window of characters.
pub fn find_in_char_iter(chars &[]rune,needle &string) ?int {
 target:=needle.runes()
 if target.len==0{return 0}
 mut offsets:=[]int{len:target.len}
 mut byte_offset:=0
 for i in 0 .. chars.len{
  offsets[i%target.len]=byte_offset
  byte_offset+=chars[i].str().len
  if i+1<target.len{continue}
  start:=i+1-target.len
  mut equal:=true
  for j in 0 .. target.len{if chars[start+j]!=target[j]{equal=false;break}}
  if equal{return offsets[start%target.len]}
 }
 return none
}
// Open the file, then resolve the first occurrence on the given line.
// Buffer anchors come from the host snapshot rather than fabricated offsets.
pub fn (locator &SymbolLocator) resolve(project &Project) !ResolvedSymbol {
 path:=project.find_project_path(&locator.file_path) or {return error("Could not find path '${locator.file_path}' in project")}
 buffer:=project.open_buffer(&path) or {return error("Failed to open '${locator.file_path}': ${err.msg()}")}
 row:=max(0,int(locator.line)-1)
 snapshot:=buffer.get()
 count:=snapshot.line_count()
 if row>=count{return error("Line ${locator.line} is beyond the end of '${locator.file_path}' (file has ${count} lines)")}
 line:=snapshot.line_text(row)
 chars:=line.runes()
 offset:=find_in_char_iter(&chars,&locator.symbol_name) or {
  return error("Symbol '${locator.symbol_name}' not found on line ${locator.line} of '${locator.file_path}'. Line content: '${snippet(&line)}'")
 }
 position:=snapshot.anchor_before(row,offset)
 return ResolvedSymbol{buffer:buffer,position:position}
}
