// SPDX-License-Identifier: GPL-3.0-or-later
module htmlrendering

pub struct SourceRange { pub: start int end int }
pub struct HtmlSourceAllocator {
 range SourceRange
pub mut:
 next int
}
pub fn new(source_range SourceRange) HtmlSourceAllocator { return HtmlSourceAllocator{range:source_range,next:source_range.start} }
pub fn (mut allocator HtmlSourceAllocator) allocate(requested_len int) SourceRange {
 remaining := imax(0,allocator.range.end-allocator.next)
 count := imin(imax(0,requested_len),remaining)
 start := allocator.next
 allocator.next += count
 return SourceRange{start:start,end:allocator.next}
}
pub enum Alignment { none left center right }
pub enum FontStyle { normal italic oblique }
pub struct TextStyleRefinement {
pub mut:
 weight ?f32
 style ?FontStyle
 underline bool
 strikethrough bool
 thickness f32 = 1
 align ?Alignment
}
pub struct HtmlHighlightStyle {
pub:
 weight f32 = 400
 oblique bool
 italic bool
 underline bool
 strikethrough bool
}
pub struct Highlight { pub: range SourceRange style HtmlHighlightStyle }
pub struct Link { pub: range SourceRange destination string }
pub struct ParsedHtmlText { pub: contents string highlights []Highlight links []Link }
pub enum LengthUnit { pixels rems relative }
pub struct DefiniteLength { pub: unit LengthUnit value f32 }
pub struct HtmlImage { pub: source_range SourceRange dest_url string alt_text string width ?DefiniteLength height ?DefiniteLength }
pub enum ChunkKind { text image }
pub struct HtmlParagraphChunk { pub: kind ChunkKind text ParsedHtmlText image HtmlImage }
pub enum ElementKind { paragraph heading list block_quote table image }
pub struct ParsedHtmlListItem { pub: ordered bool order int source_range SourceRange content []ParsedHtmlElement }
pub struct ParsedHtmlList { pub: source_range SourceRange ordered bool depth int items []ParsedHtmlListItem }
pub struct ParsedHtmlTableCell { pub: col_span int = 1 row_span int = 1 alignment Alignment is_header bool children []HtmlParagraphChunk }
pub struct ParsedHtmlTableRow { pub: columns []ParsedHtmlTableCell }
pub struct ParsedHtmlTable { pub: source_range SourceRange caption ?[]HtmlParagraphChunk header []ParsedHtmlTableRow body []ParsedHtmlTableRow }
pub struct ParsedHtmlElement {
pub:
 kind ElementKind
 source_range ?SourceRange
 text_align Alignment
 level int
 contents []HtmlParagraphChunk
 children []ParsedHtmlElement
 list ParsedHtmlList
 table ParsedHtmlTable
 image HtmlImage
}
pub struct ParsedHtmlBlock { pub: source_range SourceRange children []ParsedHtmlElement }
pub enum CommandKind { push_div pop_div paragraph_start paragraph_end heading_start heading_end quote_start quote_end item_start item_end push_style pop_style text link image }
// The output is a typed GPUI/MarkdownElementBuilder command stream. Every
// branch and layout choice is computed here; a native renderer consumes it.
pub struct RenderCommand {
pub:
 kind CommandKind
 source SourceRange
 markdown_end int
 text string
 destination string
 level int
 alignment Alignment
 style TextStyleRefinement
 width ?DefiniteLength
 height ?DefiniteLength
 columns int
 col_span int = 1
 row_span int = 1
 row int
 column int
 table_grid bool
 min_content bool
 full_width bool
 full_height bool
 flex bool
 flex_column bool
 flex_one bool
 justify_center bool
 min_width_zero bool
 overflow_hidden bool
 rounded_small bool
 margin_bottom f32
 line_height ?f32
 padding_left f32
 padding_x f32
 padding_y f32
 border_color string
 border_width f32
 border_left bool
 border_top bool
 background string
}
pub struct MarkdownElementBuilder { pub mut: commands []RenderCommand }
pub fn (mut builder MarkdownElementBuilder) emit(command RenderCommand) { builder.commands << command }
pub struct MarkdownElement {
pub:
 height_is_multiple_of_line_height bool
 table_columns_min_size bool
 base_alignment Alignment = .left
 link_style TextStyleRefinement
 link_callback ?fn (&string) ?TextStyleRefinement
 image_resolver ?fn (&string) ?string
}
pub fn (renderer &MarkdownElement) render_html_block(block &ParsedHtmlBlock, mut builder MarkdownElementBuilder, markdown_end int) {
 mut allocator := new(block.source_range)
 renderer.render_html_elements(&block.children,mut allocator,mut builder,markdown_end)
}
pub fn (renderer &MarkdownElement) render_html_elements(elements &[]ParsedHtmlElement, mut allocator HtmlSourceAllocator, mut builder MarkdownElementBuilder, markdown_end int) {
 for element in elements { renderer.render_html_element(element,mut allocator,mut builder,markdown_end) }
}
pub fn (renderer &MarkdownElement) render_html_element(element &ParsedHtmlElement, mut allocator HtmlSourceAllocator, mut builder MarkdownElementBuilder, markdown_end int) {
 range := element.source_range or { return }
 match element.kind {
  .paragraph,.heading {
   builder.emit(RenderCommand{kind:if element.kind==.paragraph {.paragraph_start}else{.heading_start},source:range,markdown_end:markdown_end,level:element.level,alignment:element.text_align})
   renderer.render_html_paragraph(&element.contents,mut allocator,mut builder,markdown_end)
   builder.emit(RenderCommand{kind:if element.kind==.paragraph {.paragraph_end}else{.heading_end}})
  }
  .list { renderer.render_html_list(&element.list,mut allocator,mut builder,markdown_end) }
  .block_quote {
   builder.emit(RenderCommand{kind:.quote_start,source:range,markdown_end:markdown_end})
   renderer.render_html_elements(&element.children,mut allocator,mut builder,markdown_end)
   builder.emit(RenderCommand{kind:.quote_end})
  }
  .table { renderer.render_html_table(&element.table,mut allocator,mut builder,markdown_end) }
  .image { renderer.render_html_image(&element.image,mut builder) }
 }
}
pub fn (renderer &MarkdownElement) render_html_list(list &ParsedHtmlList, mut allocator HtmlSourceAllocator, mut builder MarkdownElementBuilder, markdown_end int) {
 builder.emit(RenderCommand{kind:.push_div,source:list.source_range,markdown_end:markdown_end,padding_left:2.5})
 for index in 0 .. list.items.len {
  item := &list.items[index]
  bullet := html_list_item_prefix(if item.ordered {item.order}else{1},if item.ordered {list.ordered}else{false},imax(0,list.depth-1))
  builder.emit(RenderCommand{kind:.item_start,source:item.source_range,markdown_end:markdown_end,text:bullet})
  renderer.render_html_elements(&item.content,mut allocator,mut builder,markdown_end)
  builder.emit(RenderCommand{kind:.item_end})
 }
 builder.emit(RenderCommand{kind:.pop_div})
}
pub fn (renderer &MarkdownElement) render_html_table(table &ParsedHtmlTable, mut allocator HtmlSourceAllocator, mut builder MarkdownElementBuilder, markdown_end int) {
 if caption := table.caption {
  builder.emit(RenderCommand{kind:.push_div,source:table.source_range,markdown_end:markdown_end,margin_bottom:if renderer.height_is_multiple_of_line_height {f32(0)}else{f32(2)},line_height:if renderer.height_is_multiple_of_line_height {?f32(none)}else{?f32(1.3)}})
  renderer.render_html_paragraph(&caption,mut allocator,mut builder,markdown_end)
  builder.emit(RenderCommand{kind:.pop_div})
 }
 max_columns := imax(html_table_columns_count(&table.header),html_table_columns_count(&table.body))
 if max_columns==0 { return }
 total_rows := table.header.len+table.body.len
 mut occupied := [][]bool{len:total_rows,init:[]bool{len:max_columns}}
 builder.emit(RenderCommand{kind:.push_div,source:table.source_range,markdown_end:markdown_end,flex:true})
 builder.emit(RenderCommand{kind:.push_div,source:table.source_range,markdown_end:markdown_end,text:'html-table',table_grid:true,columns:max_columns,min_content:renderer.table_columns_min_size,full_width:renderer.table_columns_min_size,min_width_zero:true,margin_bottom:2,border_color:'border',border_width:1.5,rounded_small:true,overflow_hidden:true})
 for row_index in 0 .. total_rows {
  row := if row_index<table.header.len { &table.header[row_index] } else { &table.body[row_index-table.header.len] }
  mut column_index := 0
  for ci in 0 .. row.columns.len {
   cell := &row.columns[ci]
   for column_index<max_columns && occupied[row_index][column_index] { column_index++ }
   if column_index>=max_columns { break }
   text_align := if cell.alignment==.none {renderer.base_alignment}else{cell.alignment}
   builder.emit(RenderCommand{kind:.push_style,style:TextStyleRefinement{align:text_align}})
   builder.emit(RenderCommand{kind:.push_div,source:table.source_range,markdown_end:markdown_end,row:row_index,column:column_index,col_span:imin(cell.col_span,max_columns-column_index),row_span:imin(cell.row_span,total_rows-row_index),flex:true,flex_column:true,border_left:column_index>0,border_top:row_index>0,border_color:'border',padding_x:2,padding_y:1,full_height:true,alignment:cell.alignment,background:if cell.is_header {'title_bar_background'}else if row_index%2==1 {'panel_background'}else{''}})
   builder.emit(RenderCommand{kind:.push_div,source:table.source_range,markdown_end:markdown_end,flex:true,flex_column:true,flex_one:true,full_width:true,justify_center:true,alignment:text_align})
   renderer.render_html_paragraph(&cell.children,mut allocator,mut builder,markdown_end)
   builder.emit(RenderCommand{kind:.pop_div});builder.emit(RenderCommand{kind:.pop_div});builder.emit(RenderCommand{kind:.pop_style})
   for r in 0 .. imin(cell.row_span,total_rows-row_index) { for c in 0 .. imin(cell.col_span,max_columns-column_index) { occupied[row_index+r][column_index+c]=true } }
   column_index+=cell.col_span
  }
  for column_index<max_columns {
   if occupied[row_index][column_index] { column_index++;continue }
   builder.emit(RenderCommand{kind:.push_div,source:table.source_range,markdown_end:markdown_end,row:row_index,column:column_index,border_left:column_index>0,border_top:row_index>0,border_color:'border',background:if row_index%2==1{'panel_background'}else{''}})
   builder.emit(RenderCommand{kind:.pop_div});column_index++
  }
 }
 builder.emit(RenderCommand{kind:.pop_div});builder.emit(RenderCommand{kind:.pop_div})
}
pub fn (renderer &MarkdownElement) render_html_paragraph(paragraph &[]HtmlParagraphChunk, mut allocator HtmlSourceAllocator, mut builder MarkdownElementBuilder, markdown_end int) {
 _=markdown_end
 for chunk in paragraph {
  if chunk.kind==.text {renderer.render_html_text(&chunk.text,mut allocator,mut builder)} else {renderer.render_html_image(&chunk.image,mut builder)}
 }
}
pub fn (renderer &MarkdownElement) render_html_text(text &ParsedHtmlText, mut allocator HtmlSourceAllocator, mut builder MarkdownElementBuilder) {
 if text.contents.len==0{return}
 allocated:=allocator.allocate(text.contents.len)
 allocated_len:=imax(0,allocated.end-allocated.start)
 mut boundaries:=[0,text.contents.len]
 for range in text.highlights {boundaries<<range.range.start;boundaries<<range.range.end}
 for range in text.links {boundaries<<range.range.start;boundaries<<range.range.end}
 boundaries.sort()
 mut unique:=[]int{cap:boundaries.len}
 for boundary in boundaries {if unique.len==0||unique.last()!=boundary{unique<<boundary}}
 for i in 0 .. unique.len-1 {
  start:=unique[i];end:=unique[i+1]
  if start>=end{continue}
  source_start:=allocated.start+imin(start,allocated_len);source_end:=allocated.start+imin(end,allocated_len)
  if source_start>=source_end{continue}
  mut refinement:=TextStyleRefinement{}
  mut has_refinement:=false
  for highlight in text.highlights {if highlight.range.start<end&&highlight.range.end>start{apply_html_highlight_style(mut refinement,&highlight.style);has_refinement=true}}
  mut link_index:=-1
  for j,link in text.links {if link.range.start<end&&link.range.end>start{link_index=j;break}}
  if link_index>=0 {
   destination:=text.links[link_index].destination.clone()
   builder.emit(RenderCommand{kind:.link,source:SourceRange{start:source_start,end:source_end},destination:destination.clone()})
   mut style:=renderer.link_style
   if callback:=renderer.link_callback{if custom:=callback(&destination){style=custom}}
   builder.emit(RenderCommand{kind:.push_style,style:style})
  }
  if has_refinement{builder.emit(RenderCommand{kind:.push_style,style:refinement})}
  builder.emit(RenderCommand{kind:.text,source:SourceRange{start:source_start,end:source_end},text:text.contents[start..end]})
  if has_refinement{builder.emit(RenderCommand{kind:.pop_style})}
  if link_index>=0{builder.emit(RenderCommand{kind:.pop_style})}
 }
}
pub fn (renderer &MarkdownElement) render_html_image(image &HtmlImage, mut builder MarkdownElementBuilder) {
 resolve:=renderer.image_resolver or{return}
 source:=resolve(&image.dest_url) or{return}
 builder.emit(RenderCommand{kind:.image,source:image.source_range,text:image.alt_text.clone(),destination:image.dest_url.clone(),background:source,width:image.width,height:image.height})
}
pub fn apply_html_highlight_style(mut refinement TextStyleRefinement, style &HtmlHighlightStyle) {
 if style.weight!=400{refinement.weight=style.weight}
 if style.oblique{refinement.style=.oblique}else if style.italic{refinement.style=.italic}
 if style.underline{refinement.underline=true;refinement.thickness=1}
 if style.strikethrough{refinement.strikethrough=true;refinement.thickness=1}
}
pub fn html_list_item_prefix(order int, ordered bool, depth int) string {
 index:=imax(0,order-1)
 if ordered {
  if depth==0{return '${order}. '}
  alphabet:=if depth==1{'ABCDEFGHIJKLMNOPQRSTUVWXYZ'}else{'abcdefghijklmnopqrstuvwxyz'}
  return '${alphabet[index%26].ascii_str()}. '
 }
 bullets:=['•','◦','▪','‣','⁃']
 return '${bullets[imin(imax(0,depth),4)]} '
}
pub fn html_table_columns_count(rows &[]ParsedHtmlTableRow) int {
 mut count:=0
 for i in 0 .. rows.len{mut total:=0;for cell in rows[i].columns{total+=cell.col_span};count=imax(count,total)}
 return count
}
fn imin(a int,b int) int{return if a<b{a}else{b}}
fn imax(a int,b int) int{return if a>b{a}else{b}}
