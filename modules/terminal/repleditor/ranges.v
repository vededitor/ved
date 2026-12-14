module repleditor

pub struct Point {
pub:
 row int
 column int
}
pub struct Range {
pub:
 start Point
 end Point
}
pub struct Language implements IClone {
pub:
 name string
 kernel_languages []string
 comment_prefixes []string
}
pub struct Injection implements IClone {
pub:
 range Range
 language Language
}
pub struct BufferSnapshot implements IClone {
pub:
 lines []string
 language ?Language
 injections []Injection
}
pub fn new_buffer(text &string,language Language) BufferSnapshot {
 return BufferSnapshot{lines:text.split('\n'),language:language}
}
fn point_compare(a Point,b Point) int {
 if a.row<b.row {return -1};if a.row>b.row {return 1}
 if a.column<b.column {return -1};if a.column>b.column {return 1};return 0
}
fn contains(range Range,point Point) bool {return point_compare(range.start,point)<=0 && point_compare(point,range.end)<=0}
fn intersects(a Range,b Range) bool {return point_compare(a.start,b.end)<=0 && point_compare(b.start,a.end)<=0}
fn (buffer &BufferSnapshot) blank(row int) bool { return row>=0 && row<buffer.lines.len && buffer.lines[row].trim_space().len==0 }
pub fn (buffer &BufferSnapshot) language_at(point Point) ?Language {
 for injection in buffer.injections { if contains(injection.range,point) { return injection.language.clone() } }
 if language:=buffer.language { return language.clone() }
 return none
}
pub fn (buffer &BufferSnapshot) text(range Range) string {
 if range.start.row<0 || range.end.row>=buffer.lines.len || point_compare(range.start,range.end)>0 { return '' }
 mut parts:=[]string{}
 for row in range.start.row..range.end.row+1 {
  start:=if row==range.start.row {range.start.column}else{0}
  end:=if row==range.end.row {range.end.column}else{buffer.lines[row].len}
  if start<0 || start>end || end>buffer.lines[row].len { return '' }
  parts << buffer.lines[row][start..end].clone()
 }
 return parts.join('\n')
}
pub fn cell_range(buffer &BufferSnapshot,start_row int,end_row int) Range {
 mut end:=end_row
 for buffer.blank(end) && end>start_row {end--}
 return Range{start:Point{row:start_row},end:Point{row:end,column:buffer.lines[end].len}}
}
pub struct RunnableRanges {
pub:
 ranges []Range
 next_cursor ?Point
}
fn is_cell_start(buffer &BufferSnapshot,row int,prefixes &[]string) bool {
 for prefix in prefixes { if buffer.lines[row].starts_with(prefix) {return true} }
 return false
}
// Returns the ranges of snippets and the next point for moving the cursor to.
pub fn jupytext_cells(buffer &BufferSnapshot,range Range) RunnableRanges {
 language:=buffer.language or {return RunnableRanges{}}
 if language.comment_prefixes.len==0 || buffer.lines.len==0 { return RunnableRanges{} }
 mut prefixes:=[]string{}
 for prefix in language.comment_prefixes { prefixes << '${prefix}%%' }
 mut row:=range.start.row
 mut start:=-1
 for {
  if is_cell_start(buffer,row,&prefixes) {start=row;break}
  if row>0 {row--}else{break}
 }
 mut snippets:=[]Range{}
 if start>=0 {
  for current in range.start.row+1..buffer.lines.len {
   if is_cell_start(buffer,current,&prefixes) {
    snippets << cell_range(buffer,start,current-1)
    if current<=range.end.row {start=current}
    else { // Return snippets and the next cell's starting point.
     return RunnableRanges{ranges:snippets,next_cursor:Point{row:current}}
    }
   }
  }
  // Go to the end of the buffer; no more Jupytext cells were found.
  snippets << cell_range(buffer,start,buffer.lines.len-1)
 }
 return RunnableRanges{ranges:snippets}
}
fn same_endpoint_language(buffer &BufferSnapshot,range Range) bool {
 start:=buffer.language_at(range.start) or {return false}
 end:=buffer.language_at(range.end) or {return false}
 return start==end
}
pub fn runnable_ranges(buffer &BufferSnapshot,range Range,store &ReplStore) RunnableRanges {
 if buffer.lines.len==0 || range.start.row<0 || range.end.row>=buffer.lines.len {return RunnableRanges{}}
 if language:=buffer.language {if language.name=='Markdown' {return RunnableRanges{ranges:markdown_code_blocks(buffer,range,store)}}}
 jupytext:=jupytext_cells(buffer,range)
 if jupytext.ranges.len>0 {return jupytext}
 snippet:=cell_range(buffer,range.start.row,range.end.row)
 mut blank:=true
 for row in snippet.start.row..snippet.end.row+1 {if !buffer.blank(row) {blank=false;break}}
 // Entirely blank selections search forward for the next line of code.
 if blank {
  mut next:=snippet.end.row+1
  for next<buffer.lines.len && buffer.blank(next) {next++}
  if next<buffer.lines.len {
   found:=cell_range(buffer,next,next)
   if same_endpoint_language(buffer,found) {return RunnableRanges{ranges:[found]}}
  }
  return RunnableRanges{}
 }
 if same_endpoint_language(buffer,snippet) {return RunnableRanges{ranges:[snippet]}}
 return RunnableRanges{}
}
// Markdown code blocks may end in a newline so output is rendered below the
// final fence, unlike ordinary selections and Jupytext cells. Syntax injection
// ranges come from the missing language parser and are retained without trimming.
pub fn markdown_code_blocks(buffer &BufferSnapshot,range Range,store &ReplStore) []Range {
 mut ranges:=[]Range{}
 for injection in buffer.injections {
  if intersects(injection.range,range) && language_supported(&injection.language,store) {ranges << injection.range}
 }
 return ranges
}
pub fn language_supported(language &Language,store &ReplStore) bool {
 for spec in store.kernels {
  if spec.kind!=.jupyter {continue}
  if language.matches_kernel(&spec.language) {return true}
 }
 return false
}
fn (language &Language) matches_kernel(kernel &string) bool {
 if language.name.to_lower()==kernel.to_lower() {return true}
 for alias in language.kernel_languages {if alias.to_lower()==kernel.to_lower() {return true}}
 return false
}
