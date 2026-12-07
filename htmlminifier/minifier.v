// SPDX-License-Identifier: GPL-3.0-or-later
module htmlminifier

pub struct MinifierOptions { pub: omit_doctype bool preserve_comments bool collapse_whitespace bool }
pub enum NodeKind { document element text comment doctype other }
pub struct QualName { pub: prefix ?string local string }
pub struct Attribute { pub: name QualName value string }
// Immutable, owned DOM boundary for the external html5ever parser. The minifier
// borrows it throughout traversal; it never copies or mutates node storage.
@[heap]
pub struct Node { pub: kind NodeKind name QualName attributes []Attribute contents string children []Node }
pub type HtmlParser = fn (&string) !Node
@[heap]
pub struct Writer {
pub mut:
 bytes []u8
 fail_after ?int
}
pub fn (mut writer Writer) write_all(bytes &[]u8) ! {
 if limit:=writer.fail_after {if writer.bytes.len+bytes.len>limit{return error('output write failed')}}
 writer.bytes << *bytes
}
pub fn (writer &Writer) text() string {return writer.bytes.bytestr()}
pub struct Minifier['a] {
 options MinifierOptions
pub mut:
 writer &'a Writer
 preceding_whitespace bool
}
pub fn new['a](writer &'a Writer, options MinifierOptions) Minifier['a] {return Minifier['a]{writer:writer,options:options}}
pub fn (mut minifier Minifier['a]) minify['a](input &string, parser HtmlParser) ! {
 dom:=parser(input)!
 minifier.minify_dom(&dom)!
}
pub fn (mut minifier Minifier['a]) minify_dom['a](dom &Node) ! {
 if !minifier.options.omit_doctype {minifier.output('<!doctype html>')!}
 minifier.minify_node(none,dom)!
}
pub struct Context['a] {
 parent &'a Node
 index int
 parent_left bool = true
}
pub fn (ctx &Context['a]) trim['a](preceding bool) (bool,bool) {return preceding||ctx.trim_left(),ctx.trim_right()}
pub fn (ctx &Context['a]) trim_left['a]() bool {
 if ctx.index==0{return is_block_element(ctx.parent)||ctx.parent_trim_left()}
 for i:=ctx.index-1;i>=0;i--{if block:=context_is_block_element(&ctx.parent.children[i]){return block}}
 return ctx.parent_trim_left()
}
pub fn (ctx &Context['a]) parent_trim_left['a]() bool{return ctx.parent_left}
pub fn (ctx &Context['a]) trim_right['a]() bool {
 for i in ctx.index+1 .. ctx.parent.children.len {if block:=context_is_block_element(&ctx.parent.children[i]){return block}}
 return true
}
pub fn (ctx &Context['a]) next_element['a]() ?int {
 for i in ctx.index+1 .. ctx.parent.children.len{if ctx.parent.children[i].kind==.element{return i}}
 return none
}
pub fn context_is_block_element(node &Node) ?bool {if node.kind==.element{return is_block_element_name(&node.name.local)};return none}
pub fn (mut minifier Minifier['a]) minify_node['a,'b](context ?Context['b],node &'b Node) ! {
 match node.kind {
  .text {
   if !minifier.options.collapse_whitespace{minifier.output(node.contents.clone())!;return}
   mut skip:=false;mut code:=false
   if ctx:=context {if ctx.parent.kind==.element {skip=preserve_whitespace(&ctx.parent.name.local);code=contains_code(&ctx.parent.name.local)}}
   if skip{minifier.output(node.contents.clone())!;return}
   if code{minifier.output(trim_ascii(&node.contents,true,true))!;return}
   if node.contents.len==0{return}
   mut left:=true;mut right:=true
   if ctx:=context {left,right=ctx.trim(minifier.preceding_whitespace)}
   contents:=trim_ascii(&node.contents,left,right)
   if contents.len>0{
    mut bytes:=contents.bytes()
    for i in 0 .. bytes.len{if bytes[i]==`\n`||bytes[i]==`\r`{bytes[i]=` `}}
    minifier.write_collapse_whitespace(&bytes,false,none)!
    minifier.preceding_whitespace=!right&&ascii_whitespace(bytes.last())
   }
  }
  .comment {if minifier.options.preserve_comments{minifier.output('<!--')!;minifier.output(node.contents.clone())!;minifier.output('-->')!}}
  .document {minifier.minify_children(context,node)!}
  .element {
   if is_self_closing(&node.name.local){minifier.write_start_tag(&node.name,&node.attributes)!;return}
   omit_start,omit_end:=minifier.omit_tags(context,node,&node.name.local,node.attributes.len==0)
   if !omit_start{minifier.write_start_tag(&node.name,&node.attributes)!}
   minifier.minify_children(context,node)!
   if !omit_end{minifier.write_end_tag(&node.name)!}
  }
  else {}
 }
}
pub fn (minifier &Minifier['a]) next_is_comment['a](nodes &[]Node,start int) bool {
 for node in nodes[start..]{
  if node.kind==.text{if minifier.options.collapse_whitespace&&is_whitespace(&node.contents){continue};return false}
  if node.kind==.comment{return minifier.options.preserve_comments}
  return false
 }
 return false
}
pub fn (minifier &Minifier['a]) is_whitespace['a](text &string) ?bool {
 if minifier.options.collapse_whitespace&&is_whitespace(text){return none}
 return text.len==0||!ascii_whitespace((*text)[0])
}
pub fn (minifier &Minifier['a]) first_allows_omit['a](nodes &[]Node,start int,kind string) bool {
 for node in nodes[start..]{
  match node.kind {
   .text{if result:=minifier.is_whitespace(&node.contents){return result}}
   .comment{if minifier.options.preserve_comments{return false}}
   .element{return if kind=='body'{node.name.local!='script'&&node.name.local!='style'}else{true}}
   else{return kind!='head-start'}
  }
 }
 return true
}
pub fn (minifier &Minifier['a]) omit_tags['a,'b](context ?Context['b],node &Node,name &string,empty_attributes bool) (bool,bool) {
 ctx:=context or{return false,false}
 match *name {
  'html'{end:=!minifier.next_is_comment(&ctx.parent.children,ctx.index+1);start:=empty_attributes&&end&&!minifier.next_is_comment(&node.children,0);return start,end}
  'head'{end:=minifier.first_allows_omit(&ctx.parent.children,ctx.index+1,'head-end');start:=empty_attributes&&end&&minifier.first_allows_omit(&node.children,0,'head-start');return start,end}
  'body'{start:=empty_attributes&&minifier.first_allows_omit(&node.children,0,'body');end:=!minifier.next_is_comment(&ctx.parent.children,ctx.index+1);return start&&end,end}
  'p'{
   if index:=ctx.next_element(){tag:=ctx.parent.children[index].name.local.to_lower_ascii();return false,tag in ['address','article','aside','blockquote','div','dl','fieldset','footer','form','h1','h2','h3','h4','h5','h6','header','hr','menu','nav','ol','p','pre','section','table','ul']}
   return false,true
  }
  else{return false,optional_end_tag(name)}
 }
}
pub fn (mut minifier Minifier['a]) minify_children['a,'b](context ?Context['b],node &'b Node) ! {
 mut parent_left:=true
 if ctx:=context{parent_left=ctx.trim_left()}
 for i in 0 .. node.children.len{
  child:=&node.children[i]
  if minifier.preceding_whitespace&&is_block_element(child){minifier.preceding_whitespace=false}
  minifier.minify_node(Context['b]{parent:node,index:i,parent_left:parent_left},child)!
 }
}
pub fn (mut minifier Minifier['a]) output['a](text string) ! {bytes:=text.bytes();minifier.writer.write_all(&bytes)!}
pub fn (mut minifier Minifier['a]) write_qualified_name['a](name &QualName) ! {
 if prefix:=name.prefix{minifier.output(prefix.to_lower_ascii())!;minifier.output(':')!}
 minifier.output(name.local.to_lower_ascii())!
}
pub fn (mut minifier Minifier['a]) write_start_tag['a](name &QualName,attrs &[]Attribute) ! {
 minifier.output('<')!;minifier.write_qualified_name(name)!
 for attr in attrs{minifier.write_attribute(attr)!}
 minifier.output('>')!
}
pub fn (mut minifier Minifier['a]) write_end_tag['a](name &QualName) ! {minifier.output('</')!;minifier.write_qualified_name(name)!;minifier.output('>')!}
pub fn (mut minifier Minifier['a]) write_attribute['a](attr &Attribute) ! {
 minifier.output(' ')!;minifier.write_qualified_name(&attr.name)!
 value:=if minifier.options.collapse_whitespace{trim_ascii(&attr.value,true,true)}else{attr.value.clone()}
 if value.len==0{return}
 minifier.output('=')!
 bytes:=value.bytes()
 mut unquoted:=true;mut double:=false;mut single:=false
 for c in bytes{double=double||c==`"`;single=single||c==`'`;unquoted=unquoted&&!double&&!single&&c!=`=`&&!ascii_whitespace(c)}
 if unquoted{minifier.writer.write_all(&bytes)!}
 else if double{minifier.write_attribute_value(&bytes,"'",true)!}
 else{minifier.write_attribute_value(&bytes,'"',false)!}
}
pub fn (mut minifier Minifier['a]) write_attribute_value['a](bytes &[]u8,quote string,apos bool) ! {
 minifier.output(quote.clone())!
 if minifier.options.collapse_whitespace{minifier.write_collapse_whitespace(bytes,apos,false)!}else{minifier.writer.write_all(bytes)!}
 minifier.output(quote)!
}
pub fn (mut minifier Minifier['a]) write_collapse_whitespace['a](bytes &[]u8,apos bool,previous ?bool) ! {
 mut preceding:=previous or{minifier.preceding_whitespace}
 mut position:=0
 for i in 0 .. bytes.len{
  whitespace:=ascii_whitespace(bytes[i])
  if whitespace&&preceding{if i!=position{part:=bytes[position..i];minifier.write(&part,apos)!};position=i+1;preceding=true}
  else{preceding=whitespace}
 }
 if position<bytes.len{part:=bytes[position..];minifier.write(&part,apos)!}
}
pub fn (mut minifier Minifier['a]) write['a](bytes &[]u8,apos bool) ! {
 mut position:=0
 for i in 0 .. bytes.len{
  entity:=if apos{reserved_entity_with_apos(bytes[i])}else{reserved_entity(bytes[i])}
  if replacement:=entity{
   part:=bytes[position..i];minifier.writer.write_all(&part)!;minifier.output(replacement)!;position=i+1
  }
 }
 if position<bytes.len{part:=bytes[position..];minifier.writer.write_all(&part)!}
}
pub fn reserved_entity(value u8) ?string {return match value{`<`{'&lt;'} `>`{'&gt;'} `&`{'&#38;'} else{none}}}
pub fn reserved_entity_with_apos(value u8) ?string {if value==`'`{return '&#39;'};return reserved_entity(value)}
pub fn is_whitespace(text &string) bool{for c in text.bytes(){if !ascii_whitespace(c){return false}};return true}
pub fn is_block_element_name(name &string) bool{return *name in ['address','article','aside','blockquote','body','br','details','dialog','dd','div','dl','dt','fieldset','figcaption','figure','footer','form','h1','h2','h3','h4','h5','h6','head','header','hgroup','hr','html','li','link','main','meta','nav','ol','option','p','pre','script','section','source','table','td','th','title','tr','ul']}
pub fn is_block_element(node &Node) bool{return node.kind==.document||(node.kind==.element&&is_block_element_name(&node.name.local))}
pub fn is_ascii_whitespace(value rune) bool{return value<=127&&ascii_whitespace(u8(value))}
fn ascii_whitespace(value u8) bool{return value in [u8(9),10,11,12,13,32]}
pub fn preserve_whitespace(name &string) bool{return *name in ['pre','textarea']}
pub fn contains_code(name &string) bool{return *name in ['script','style']}
pub fn is_self_closing(name &string) bool{return *name in ['area','base','br','col','embed','hr','img','input','link','meta','param','source','track','wbr','command','keygen','menuitem']}
pub fn optional_end_tag(name &string) bool{return *name in ['basefont','colgroup','dd','dt','frame','isindex','li','option','p','tbody','td','tfoot','th','thead','tr']}
fn trim_ascii(text &string,left bool,right bool) string{
 mut start:=0;mut end:=text.len
 if left{for start<end&&ascii_whitespace((*text)[start]){start++}}
 if right{for end>start&&ascii_whitespace((*text)[end-1]){end--}}
 return (*text)[start..end]
}
