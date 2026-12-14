// SPDX-License-Identifier: GPL-3.0-or-later
module agentoutline

import strings
import sync.arc

// For large files, provide the symbol outline with line numbers.
pub const auto_outline_size=16384
pub struct BufferContent {
pub:
 text string
 // Synthetic headers or truncated text must not be assigned file line numbers.
 is_synthetic bool
}
pub struct OutlineItem implements IClone {
pub:
 text string
 depth int
 start_row int
 end_row int
}
pub interface Buffer {
 len() int
 parsing_idle() !
 outline() []OutlineItem
 text() string
}
pub interface Pattern {matches(&string) bool}
pub fn first_kb(text &string) string {
 mut end:=min(text.len,1024)
 // UTF-8 boundaries, never split a multibyte character.
 for end>0&&end<text.len&&text[end]&0xc0==0x80{end--}
 return (*text)[..end].clone()
}
fn render_entry(item &OutlineItem,mut output strings.Builder){
 // Indent by depth, then convert row indices to one-based line numbers.
 output.write_string(' '.repeat(max(0,item.depth)))
 output.write_string(item.text)
 start:=item.start_row+1
 end:=item.end_row+1
 if start==end{output.writeln(' [L${start}]')}else{output.writeln(' [L${start}-${end}]')}
}
pub fn render_outline(items &[]OutlineItem,pattern ?arc.Arc[Pattern],offset int,page_size int) string {
 mut output:=strings.new_builder(1024)
 mut cursor:=min(max(0,offset),items.len)
 mut rendered:=0
 for cursor<items.len&&rendered<page_size{
  item:=&items[cursor]
  cursor++
  if pattern!=none&&!pattern.get().matches(&item.text){continue}
  render_entry(item,mut output)
  rendered++
 }
 // Pagination follows the original iterator's remaining unfiltered entries.
 page_start:=offset+1
 page_end:=offset+rendered
 if cursor<items.len {
  output.writeln('\nShowing symbols ${page_start}-${page_end} (there were more symbols found; use offset: ${page_end} to see next page)')
 }else{output.writeln('\nShowing symbols ${page_start}-${page_end} (total symbols: ${page_end})')}
 return output.str()
}
pub fn get_buffer_content_or_outline(buffer arc.Arc[Buffer],path ?string) !BufferContent {
 owner:=buffer.get()
 if owner.len()<=auto_outline_size{return BufferContent{text:owner.text()}}
 // Wait until parsed before taking the outline.
 owner.parsing_idle()!
 items:=owner.outline()
 if items.len==0 {
  // Fall back to first 1KB, with a synthetic header.
  text:=owner.text()
  content:=first_kb(&text)
  label:=path or {'file'}
  return BufferContent{text:'# First 1KB of ${label} (file too large to show full content, and no outline available)\n\n${content}',is_synthetic:true}
 }
 outline:=render_outline(&items,none,0,items.len)
 header:=if value:=path{'# File outline for ${value}'}else{'# File outline'}
 return BufferContent{text:'${header}\n\n${outline}',is_synthetic:true}
}
