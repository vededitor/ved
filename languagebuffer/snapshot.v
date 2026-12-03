// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub fn (snapshot &'a BufferSnapshot) deref['a]() &'a TextSnapshot{return &snapshot.text}
pub fn (snapshot &BufferSnapshot) indent_size_for_line(row u32) IndentSize{return indent_size_for_line(&snapshot.text,row)}
pub fn (snapshot &BufferSnapshot) logical_indent_size_for_line(row u32) IndentSize{return snapshot.block_comment_closing_indent(Point{row:row,column:snapshot.text.line_len(row)}) or{snapshot.indent_size_for_line(row)}}
pub fn (snapshot &BufferSnapshot) language_indent_size_at(offset int) IndentSize {settings:=snapshot.settings_at(offset);return if settings.get().hard_tabs{IndentSize.tab()}else{IndentSize.spaces(settings.get().tab_size)}}
pub fn (snapshot &BufferSnapshot) prev_non_blank_row(input u32) ?u32{mut row:=input;for row>0{row--;if !snapshot.text.is_line_blank(row){return row}};return none}
pub fn (snapshot &BufferSnapshot) modeline() ?arc.Arc[ModelineSettings]{if value:=snapshot.modeline_value{return value.clone()};return none}
pub fn (snapshot &BufferSnapshot) resolved_settings() ?arc.Arc[LanguageSettings]{if value:=snapshot.settings_value{return value.clone()};return none}
pub fn (snapshot &BufferSnapshot) language() ?Language{if value:=snapshot.language_value{return value.clone()};return none}
pub fn (snapshot &BufferSnapshot) settings_at(offset int) arc.Arc[LanguageSettings]{return arc.new(snapshot.adapters.settings(snapshot,offset))}
pub fn (snapshot &BufferSnapshot) char_classifier_at(offset int) CharClassifier{return CharClassifier.new(snapshot.language_scope_at(offset))}
pub fn (snapshot &BufferSnapshot) non_text_state_update_count() u64{return snapshot.non_text_updates}
pub fn (snapshot &BufferSnapshot) syntax_update_count() u64{return snapshot.syntax.update_count}
pub fn (snapshot &BufferSnapshot) file() ?FileHandle{if value:=snapshot.file_value{return value.clone()};return none}
pub fn (snapshot &BufferSnapshot) resolve_file_path(include_root bool) ?string{
	file:=snapshot.file_value or{return none}
	path:=file.path()
	if path.len==0||path.ends_with('/')||include_root{return file.full_path()}
	return if file.path_style(){path.replace('/','\\')}else{path.clone()}
}

// Syntax results own only the selected immutable DTO and retain the native tree
// registration. They do not clone an entire BufferSnapshot per yielded value.
pub struct SyntaxLayerView implements Owned {
 layer_value SyntaxLayer
 resources []SharedResource
}
fn (view &SyntaxLayerView) get() &SyntaxLayer{return &view.layer_value}
fn (syntax &SyntaxSnapshot) resource_owners() []SharedResource{if owner:=syntax.resource{return [owner.clone()]};return []SharedResource{}}
fn retained_layer_view(snapshot &BufferSnapshot,index int) SyntaxLayerView{return SyntaxLayerView{layer_value:snapshot.syntax.layers[index].clone(),resources:snapshot.syntax.resource_owners()}}
pub struct SyntaxLayers['a] {
	snapshot &'a BufferSnapshot
	indices []int
mut:
	index int
}
pub fn (mut layers SyntaxLayers['a]) next['a]() ?SyntaxLayerView{if layers.index>=layers.indices.len{return none};index:=layers.indices[layers.index];layers.index++;return retained_layer_view(layers.snapshot,index)}
pub struct SyntaxNodeView implements Owned {
 node_value SyntaxNode
 resources []SharedResource
}
fn (view &SyntaxNodeView) get() &SyntaxNode{return &view.node_value}
fn retained_node_view(snapshot &BufferSnapshot,layer int,node int) SyntaxNodeView{return SyntaxNodeView{node_value:snapshot.syntax.layers[layer].nodes[node].clone(),resources:snapshot.syntax.resource_owners()}}
pub fn (snapshot &BufferSnapshot) layer_indices(range OffsetRange,include_hidden bool) []int {
	mut indices:=[]int{}
	for i in 0..snapshot.syntax.layers.len{
		layer:=&snapshot.syntax.layers[i]
		if !include_hidden&&layer.hidden{continue}
		if layer.root<0||layer.root>=layer.nodes.len{continue}
		root:=copy_range(&layer.nodes[layer.root].range)
		if root.start<=range.end&&root.end>=range.start{indices<<i}
	}
	return indices
}
pub fn (snapshot &'a BufferSnapshot) syntax_layers['a]() SyntaxLayers['a]{return snapshot.syntax_layers_for_range(OffsetRange{0,snapshot.text.len()},true)}
pub fn (snapshot &'a BufferSnapshot) syntax_layers_for_range['a](range OffsetRange,hidden bool) SyntaxLayers['a]{return SyntaxLayers['a]{snapshot:snapshot,indices:snapshot.layer_indices(range,hidden)}}
pub fn (snapshot &BufferSnapshot) syntax_layer_at(offset int) ?SyntaxLayerView{
	mut result:=-1
	for i in snapshot.layer_indices(OffsetRange{offset,offset},false){
		layer:=&snapshot.syntax.layers[i];mut contains:=false
		if ranges:=layer.included_sub_ranges{for range in ranges{resolved:=range.to_offset(&snapshot.text);if resolved.contains(offset){contains=true;break}}}else{contains=layer.nodes[layer.root].range.contains(offset)}
		if contains{result=i}
	}
	if result<0{return none};return retained_layer_view(snapshot,result)
}
pub fn (snapshot &BufferSnapshot) syntax_layers_languages() []Language{mut values:=[]Language{};for i in snapshot.layer_indices(OffsetRange{0,snapshot.text.len()},true){values<<snapshot.syntax.layers[i].language.clone()};return values}
pub fn (snapshot &BufferSnapshot) has_language_with_wrap_characters() bool{if snapshot.syntax.contains_wrap_characters{return true};if language:=snapshot.language_value{return language.get().wrap_characters};return false}
pub fn (snapshot &BufferSnapshot) smallest_syntax_layer_containing(range OffsetRange) ?SyntaxLayerView{
	mut chosen:=-1
	for i in snapshot.layer_indices(range,false){if chosen<0{chosen=i;continue};a:=&snapshot.syntax.layers[i];b:=&snapshot.syntax.layers[chosen];if a.depth>b.depth||(a.depth==b.depth&&(a.offset>b.offset||(a.offset==b.offset&&a.nodes[a.root].range.end<b.nodes[b.root].range.end))){chosen=i}}
	if chosen<0{return none};return retained_layer_view(snapshot,chosen)
}
pub fn (snapshot &BufferSnapshot) language_at(offset int) ?Language{if view:=snapshot.syntax_layer_at(offset){return view.get().language.clone()};return snapshot.language()}
pub fn (snapshot &BufferSnapshot) language_scope_at(offset int) ?LanguageScope {
	mut chosen:=-1;mut smallest:=OffsetRange{};mut depth:=u32(0)
	for i in snapshot.layer_indices(OffsetRange{offset,offset},false){
		layer:=&snapshot.syntax.layers[i]
		if ranges:=layer.included_sub_ranges{if !offset_in_sub_ranges(&ranges,offset,&snapshot.text){continue}}
		mut node:=layer.root;mut found:=false;mut range:=OffsetRange{}
		for node>=0&&node<layer.nodes.len{
			candidate:=copy_range(&layer.nodes[node].range)
			if !(candidate.contains(offset)||(candidate.end==offset&&offset==snapshot.text.len())){break}
			found=true;range=candidate
			child:=first_child_for_byte(layer,node,offset)
			if child<0{break};node=child
		}
		if found&&(chosen<0||layer.depth>depth||(layer.depth==depth&&range.len()<smallest.len())){chosen=i;smallest=range;depth=layer.depth}
	}
	if chosen>=0{
		layer:=&snapshot.syntax.layers[chosen];mut override_id:=?u32(none)
		for entry in layer.override_ranges{if entry.range.contains(offset){override_id=entry.id}}
		return LanguageScope{language:layer.language.clone(),override_id:override_id}
	}
	if language:=snapshot.language_value{return LanguageScope{language:language.clone()}};return none
}
pub fn (snapshot &BufferSnapshot) surrounding_word(offset int,context ?CharScopeContext) (OffsetRange,?CharKind){
	mut start:=snapshot.text.clip_offset(offset,.left);mut end:=start
	before:=(*snapshot.text.bytes())[..start].runes();after:=(*snapshot.text.bytes())[start..].runes()
	classifier:=snapshot.char_classifier_at(start).scope_context(context)
	mut kind:=?CharKind(none)
	if before.len>0{kind=classifier.kind(before.last())}
	if after.len>0{next:=classifier.kind(after[0]);if previous:=kind{if int(next)>int(previous){kind=next}}else{kind=next}}
	for i:=before.len-1;i>=max(0,before.len-128);i--{ch:=before[i];if (kind or{CharKind.whitespace})==classifier.kind(ch)&&ch!=`\n`{start-=ch.str().len}else{break}}
	for i in 0..min(after.len,128){ch:=after[i];if (kind or{CharKind.whitespace})==classifier.kind(ch)&&ch!=`\n`{end+=ch.str().len}else{break}}
	return OffsetRange{start,end},kind
}
fn first_child_for_byte(layer &SyntaxLayer,node int,offset int) int{for child in layer.nodes[node].children{if layer.nodes[child].range.end>=offset{return child}};return -1}
fn sibling(layer &SyntaxLayer,node int,direction int) int{parent:=layer.nodes[node].parent;if parent<0{return -1};children:=&layer.nodes[parent].children;for i,child in *children{if child==node{next:=i+direction;if next>=0&&next<children.len{return (*children)[next]};return -1}};return -1}
fn goto_node_enclosing_range(layer &SyntaxLayer,start int,query OffsetRange,larger bool) ?int{
	mut node:=start;mut ascending:=false
	for{
		mut range:=layer.nodes[node].range
		if query.len()==0&&range.start>query.start{previous:=sibling(layer,node,-1);if previous>=0{node=previous;range=layer.nodes[node].range}}
		if query.len()>0&&range.end==query.start{next:=sibling(layer,node,1);if next>=0{node=next;range=layer.nodes[node].range}}
		encloses:=range.contains_inclusive(query)&&(!larger||range.len()>query.len())
		if !encloses{ascending=true;parent:=layer.nodes[node].parent;if parent<0{return none};node=parent;continue}
		if ascending{return node}
		child:=first_child_for_byte(layer,node,query.start);if child<0{return node};node=child
	}
	return none
}
pub fn (snapshot &BufferSnapshot) syntax_ancestor(range OffsetRange) ?SyntaxNodeView{
	mut best_layer:=-1;mut best_node:=-1
	for i in snapshot.layer_indices(range,true){
		layer:=&snapshot.syntax.layers[i];mut cursor:=goto_node_enclosing_range(layer,layer.root,range,true) or{continue}
		left:=cursor;mut candidate:=cursor
		if layer.nodes[left].range.end==range.start{
			for{next:=sibling(layer,cursor,1);if next>=0{cursor=next;break};parent:=layer.nodes[cursor].parent;if parent<0{break};cursor=parent}
			mut right:=-1
			for layer.nodes[cursor].range.start==range.start{right=cursor;children:=&layer.nodes[cursor].children;if children.len==0{break};cursor=(*children)[0]}
			if right>=0&&(layer.nodes[right].named||!layer.nodes[left].named){candidate=right}
		}
		if best_layer>=0&&snapshot.syntax.layers[best_layer].nodes[best_node].range.len()<layer.nodes[candidate].range.len(){continue}
		best_layer=i;best_node=candidate
	}
	if best_layer<0{return none};return retained_node_view(snapshot,best_layer,best_node)
}
pub fn (snapshot &BufferSnapshot) syntax_prev_sibling(range OffsetRange) ?SyntaxNodeView{return snapshot.syntax_sibling(range,-1)}
pub fn (snapshot &BufferSnapshot) syntax_next_sibling(range OffsetRange) ?SyntaxNodeView{return snapshot.syntax_sibling(range,1)}
fn (snapshot &BufferSnapshot) syntax_sibling(range OffsetRange,direction int) ?SyntaxNodeView{
	mut best_layer:=-1;mut best_node:=-1
	for i in snapshot.layer_indices(range,true){
		layer:=&snapshot.syntax.layers[i];mut cursor:=goto_node_enclosing_range(layer,layer.root,range,false) or{continue}
		for{
			next:=sibling(layer,cursor,direction)
			if next>=0{
				cursor=next
				if best_layer>=0{previous:=snapshot.syntax.layers[best_layer].nodes[best_node].range;candidate:=copy_range(&layer.nodes[cursor].range);if (direction<0&&previous.end<candidate.end)||(direction>0&&previous.start>candidate.start){continue}}
				best_layer=i;best_node=cursor;break
			}
			parent:=layer.nodes[cursor].parent;if parent<0{break};cursor=parent
		}
	}
	if best_layer<0{return none};return retained_node_view(snapshot,best_layer,best_node)
}
pub fn (snapshot &BufferSnapshot) block_comment_closing_indent(position Point) ?IndentSize{
	row:=position.row;indent:=snapshot.indent_size_for_line(row).len;start:=Point{row:row,column:indent};offset:=snapshot.text.offset(start)
	scope:=snapshot.language_scope_at(offset) or{return none};name:=scope.override_name() or{return none}
	if name !in ['comment','string']{return none}
	line:=snapshot.text.line(row);mut delimiter_len:=-1
	for config in scope.comments(){
		mut trim:=0;for ch in config.end.runes(){if !rust_is_whitespace(ch){break};trim+=ch.str().len}
		delimiter:=config.end[trim..]
		if delimiter.len==0||!line[int(indent)..].starts_with(delimiter){continue}
		mut tail_blank:=true;for ch in line[int(indent)+delimiter.len..].runes(){if !rust_is_whitespace(ch){tail_blank=false;break}}
		if tail_blank{delimiter_len=delimiter.len;break}
	}
	if delimiter_len<0||position.column<indent+u32(delimiter_len){return none}
	end:=Point{row:row,column:indent+u32(delimiter_len)}
	node:=snapshot.syntax_ancestor(OffsetRange{offset,snapshot.text.offset(end)}) or{return none}
	if node.get().end_point!=end||node.get().start_point.row>=row{return none}
	return snapshot.indent_size_for_line(node.get().start_point.row)
}
pub fn (snapshot &BufferSnapshot) captures(range OffsetRange,kind QueryKind) []SyntaxCapture{return snapshot.syntax.captures(&snapshot.syntax,&snapshot.text,range,kind)}
pub fn (snapshot &BufferSnapshot) matches(range OffsetRange,kind QueryKind,options QueryOptions) []SyntaxMatch{return snapshot.syntax.queries(&snapshot.syntax,&snapshot.text,range,kind,options)}
pub fn (snapshot &BufferSnapshot) for_each_line(range PointRange,callback fn(u32,&string)){
	span:=range.to_offset(&snapshot.text);slice:=snapshot.text.view(span);mut start:=0;mut row:=range.start.row
	for i in 0..slice.len{if (*slice)[i]==`\n`{line:=(*slice)[start..i];callback(row,&line);row++;start=i+1}}
	line:=(*slice)[start..];callback(row,&line)
}
pub fn (snapshot &BufferSnapshot) runnable_ranges(range OffsetRange) []RunnableRange{return snapshot.adapters.runnables(snapshot,range)}

// Every reference-counted resource is retained; mutable collections are copied.
pub fn (snapshot &BufferSnapshot) clone() BufferSnapshot {
 return BufferSnapshot{text:snapshot.text.clone(),syntax:snapshot.syntax.clone(),tree_sitter_data:snapshot.tree_sitter_data.clone(),diagnostics:snapshot.diagnostics.clone(),remote_selections:snapshot.remote_selections.clone(),language_value:snapshot.language(),file_value:snapshot.file(),non_text_updates:snapshot.non_text_updates,capability_value:snapshot.capability_value,modeline_value:snapshot.modeline(),settings_value:snapshot.resolved_settings(),adapters:snapshot.adapters}
}

pub fn (view &SyntaxLayerView) copy_value() SyntaxLayer {return view.layer_value.clone()}
pub fn (view &SyntaxNodeView) copy_value() SyntaxNode {return view.node_value.clone()}
