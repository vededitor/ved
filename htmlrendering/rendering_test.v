module htmlrendering
fn test_source_allocator_saturates_without_overlap() {
 mut allocator:=new(SourceRange{start:10,end:15})
 assert allocator.allocate(3)==SourceRange{start:10,end:13}
 assert allocator.allocate(99)==SourceRange{start:13,end:15}
 assert allocator.allocate(1)==SourceRange{start:15,end:15}
}
fn test_prefix_levels_and_wrapping() {
 assert html_list_item_prefix(12,true,0)=='12. '
 assert html_list_item_prefix(27,true,1)=='A. '
 assert html_list_item_prefix(0,true,2)=='a. '
 assert html_list_item_prefix(1,false,100)=='⁃ '
}
fn test_text_boundaries_merge_styles_and_preserve_source() {
 renderer:=MarkdownElement{}
 text:=ParsedHtmlText{contents:'abcd',highlights:[Highlight{range:SourceRange{start:0,end:3},style:HtmlHighlightStyle{weight:700,italic:true}},Highlight{range:SourceRange{start:1,end:4},style:HtmlHighlightStyle{oblique:true,underline:true}}],links:[Link{range:SourceRange{start:2,end:4},destination:'https://example.test'}]}
 mut allocator:=new(SourceRange{start:20,end:23})
 mut builder:=MarkdownElementBuilder{}
 renderer.render_html_text(&text,mut allocator,mut builder)
 mut contents:=''
 mut links:=0
 mut combined:=false
 for command in builder.commands {
  if command.kind==.text {contents+=command.text;assert command.source.start>=20&&command.source.end<=23}
  if command.kind==.link {links++;assert command.destination=='https://example.test'}
  if command.kind==.push_style && command.style.weight==?f32(700)&&command.style.style==?FontStyle(.oblique){combined=true}
 }
 assert contents=='abc'
 assert links==1 && combined
 assert text.contents=='abcd'
}
fn image_resolver(destination &string) ?string {if *destination=='missing'{return none};return 'native:'+*destination}
fn test_image_resolution_is_optional_and_preserves_dimensions() {
 renderer:=MarkdownElement{image_resolver:image_resolver}
 mut builder:=MarkdownElementBuilder{}
 renderer.render_html_image(&HtmlImage{dest_url:'missing'},mut builder)
 assert builder.commands.len==0
 renderer.render_html_image(&HtmlImage{dest_url:'img.png',alt_text:'alt',width:DefiniteLength{unit:.relative,value:0.32},height:DefiniteLength{unit:.pixels,value:16}},mut builder)
 assert builder.commands.len==1
 assert builder.commands[0].width==?DefiniteLength(DefiniteLength{unit:.relative,value:0.32})&&builder.commands[0].height==?DefiniteLength(DefiniteLength{unit:.pixels,value:16})
 assert builder.commands[0].background=='native:img.png'
}
fn test_table_rowspans_occupy_cells_and_fill_short_rows() {
 table:=ParsedHtmlTable{source_range:SourceRange{start:0,end:100},header:[ParsedHtmlTableRow{columns:[ParsedHtmlTableCell{row_span:2,is_header:true},ParsedHtmlTableCell{col_span:2,is_header:true}]}],body:[ParsedHtmlTableRow{columns:[ParsedHtmlTableCell{}]}]}
 renderer:=MarkdownElement{table_columns_min_size:true}
 mut allocator:=new(table.source_range)
 mut builder:=MarkdownElementBuilder{}
 renderer.render_html_table(&table,mut allocator,mut builder,100)
 mut filled:=false
 mut row_span:=false
 mut grid:=false
 mut bordered:=0
 for command in builder.commands {
  if command.border_color=='border'{bordered++}
  if command.table_grid {grid=true;assert command.columns==3&&command.min_content&&command.full_width}
  if command.kind==.push_div&&command.row==1&&command.column==2&&command.border_top&&command.border_left {filled=true}
  if command.row_span==2 {row_span=true}
 }
 assert grid&&row_span&&filled&&bordered==5
 assert html_table_columns_count(&table.header)==3
}
fn test_block_traversal_skips_missing_ranges_and_keeps_order() {
 block:=ParsedHtmlBlock{source_range:SourceRange{start:0,end:20},children:[ParsedHtmlElement{kind:.paragraph},ParsedHtmlElement{kind:.heading,source_range:SourceRange{start:0,end:5},level:1,contents:[HtmlParagraphChunk{text:ParsedHtmlText{contents:'hello'}}]}]}
 renderer:=MarkdownElement{}
 mut builder:=MarkdownElementBuilder{}
 renderer.render_html_block(&block,mut builder,20)
 assert builder.commands[0].kind==.heading_start
 assert builder.commands[1].kind==.text && builder.commands[1].text=='hello'
 assert builder.commands[2].kind==.heading_end
}

fn test_fractional_font_weight_survives_refinement() {
 mut refinement:=TextStyleRefinement{}
 apply_html_highlight_style(mut refinement,&HtmlHighlightStyle{weight:450.5})
 assert refinement.weight==?f32(450.5)
 apply_html_highlight_style(mut refinement,&HtmlHighlightStyle{weight:400})
 assert refinement.weight==?f32(450.5)
}
