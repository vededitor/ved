module htmlminifier
fn txt(value string) Node {return Node{kind:.text,contents:value}}
fn element(tag string,children []Node) Node {return Node{kind:.element,name:QualName{local:tag},children:children}}
fn render(dom Node,options MinifierOptions) !string {
 mut writer:=Writer{}
 mut minifier:=new(&writer,options)
 minifier.minify_dom(&dom)!
 return writer.text()
}
fn test_whitespace_collapsing_vectors() {
 inputs:=['','  ','   ','   ',' x      y  ',' x      y  ',' x   \n  \t \n   y  ',' x   \n  \t \n   y  ']
 expected:=['',' ',' ','',' x y ','x y ',' x y ','x y ']
 prior:=[false,false,false,true,false,true,false,true]
 for i in 0 .. inputs.len {
  mut writer:=Writer{}
  mut minifier:=new(&writer,MinifierOptions{})
  bytes:=inputs[i].bytes()
  minifier.write_collapse_whitespace(&bytes,false,prior[i]) or {panic(err)}
  assert writer.text()==expected[i]
 }
}
fn test_optional_root_head_body_and_paragraph_tags() {
 dom:=Node{kind:.document,children:[element('html',[element('head',[element('title',[txt(' A ')])]),element('body',[element('p',[txt('  B  ')])])])]}
 assert render(dom,MinifierOptions{omit_doctype:true,collapse_whitespace:true}) or {panic(err)} == '<title>A</title><p>B'
}
fn test_inline_siblings_preserve_paragraph_end_and_spaces() {
 dom:=Node{kind:.document,children:[element('p',[txt('one '),element('b',[txt(' two ')]),txt(' three')]),element('button',[]Node{})]}
 assert render(dom,MinifierOptions{omit_doctype:true,collapse_whitespace:true}) or {panic(err)} == '<p>one <b>two</b> three</p><button></button>'
}
fn test_raw_and_code_elements_do_not_escape_or_collapse() {
 dom:=Node{kind:.document,children:[element('pre',[txt('  <&>\n ')]),element('style',[txt(' \n a  >  b {} \n')]),element('p',[txt('a<&>  b')])]}
 assert render(dom,MinifierOptions{omit_doctype:true,collapse_whitespace:true}) or {panic(err)} == '<pre>  <&>\n </pre><style>a  >  b {}</style><p>a&lt;&#38;&gt; b'
}
fn test_attribute_quote_selection_prefixes_and_void_tags() {
 dom:=Node{kind:.document,children:[Node{kind:.element,name:QualName{local:'img'},attributes:[Attribute{name:QualName{prefix:'XML',local:'DATA'},value:' one "two" \'three\' & '},Attribute{name:QualName{local:'empty'},value:' '}],children:[txt('ignored')]}]}
 assert render(dom,MinifierOptions{collapse_whitespace:true}) or {panic(err)} == '<!doctype html><img xml:data=\'one "two" &#39;three&#39; &#38;\' empty>'
}
fn test_preserved_comments_force_optional_tags() {
 dom:=Node{kind:.document,children:[element('html',[Node{kind:.comment,contents:'x'}]),Node{kind:.comment,contents:'tail'}]}
 assert render(dom,MinifierOptions{omit_doctype:true,collapse_whitespace:true,preserve_comments:true}) or {panic(err)} == '<html><!--x--></html><!--tail-->'
}
fn parser_failure(_ &string) !Node {return error('invalid external parser')}
fn test_parser_and_writer_errors_propagate() {
 mut writer:=Writer{fail_after:2}
 mut minifier:=new(&writer,MinifierOptions{})
 input:='html'
 minifier.minify(&input,parser_failure) or {assert err.msg()=='invalid external parser'}
 minifier.minify_dom(&Node{kind:.document}) or {assert err.msg()=='output write failed';return}
 assert false
}
fn test_non_collapsing_mode_preserves_unescaped_text() {
 assert render(Node{kind:.document,children:[element('p',[txt('  <&>  ')])]},MinifierOptions{omit_doctype:true}) or {panic(err)} == '<p>  <&>  '
 assert !is_ascii_whitespace(`\u00a0`)
 assert !is_ascii_whitespace(`\v`)
}

fn test_vertical_tabs_are_text_not_ascii_whitespace() {
 assert render(Node{kind:.document,children:[element('p',[txt('\vX\v')])]},MinifierOptions{omit_doctype:true,collapse_whitespace:true}) or {panic(err)} == '<p>\vX\v'
 bytes:='A\v\vB'.bytes()
 mut writer:=Writer{}
 mut minifier:=new(&writer,MinifierOptions{})
 minifier.write_collapse_whitespace(&bytes,false,false) or {panic(err)}
 assert writer.text()=='A\v\vB'
}
