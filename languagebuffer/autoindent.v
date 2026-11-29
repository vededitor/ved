// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

import sync.arc

pub struct IndentChoice {
pub:
	value ?IndentSuggestion
}
struct IndentStart implements IClone {
	point Point
	suffix string
	language Language
}
struct IndentChange {
	row u32
	delta Ordering
}
pub fn (snapshot &BufferSnapshot) suggested_indents(rows &[]u32,unit IndentSize) map[u32]IndentSize {
	mut result:=map[u32]IndentSize{}
	for range in contiguous_ranges(rows,10){
		choices:=snapshot.suggest_autoindents(range) or{break}
		for i,choice in choices{row:=range.start+u32(i);if suggestion:=choice.value{base:=result[suggestion.basis_row] or{snapshot.logical_indent_size_for_line(suggestion.basis_row)};result[row]=base.with_delta(suggestion.delta,unit)}else{result[row]=snapshot.indent_size_for_line(row)}}
	}
	return result
}
pub fn (snapshot &BufferSnapshot) suggest_autoindents(rows RowRange) ?[]IndentChoice {
	primary:=snapshot.language_value or{return none};config:=primary.get()
	previous_nonblank:=snapshot.prev_non_blank_row(rows.start)
	start:=Point{row:previous_nonblank or{rows.start}}
	span:=PointRange{start,Point{row:rows.end}}.to_offset(&snapshot.text)
	mut indent_ranges:=[]PointRange{};mut starts:=[]IndentStart{};mut outdents:=[]Point{}
	for mat in snapshot.matches(span,.indents,QueryOptions{max_bytes_to_query:snapshot.tree_sitter_data.get().max_bytes_per_chunk/4}){
		layer:=&snapshot.syntax.layers[mat.layer];indent_config:=layer.language.get().indent_config or{continue}
		mut from:=?Point(none);mut to:=?Point(none)
		for capture in mat.captures{
			node:=&snapshot.syntax.layers[capture.layer].nodes[capture.node]
			if capture.index==indent_config.indent_capture{if from==none{from=Point{row:node.start_point.row,column:node.start_point.column}};if to==none{to=Point{row:node.end_point.row,column:node.end_point.column}}}
			else if option_is_u32(indent_config.start_capture,capture.index){from=Point{row:node.end_point.row,column:node.end_point.column}}
			else if option_is_u32(indent_config.end_capture,capture.index){to=Point{row:node.start_point.row,column:node.start_point.column}}
			else if option_is_u32(indent_config.outdent_capture,capture.index){outdents<<node.start_point}
			else if suffix:=indent_config.suffixed_start_captures[capture.index]{starts<<IndentStart{point:node.start_point,suffix:suffix.clone(),language:layer.language.clone()}}
		}
		if a:=from{if b:=to{if a.row!=b.row{mut index:=0;for index<indent_ranges.len&&indent_ranges[index].start.cmp(a)<0{index++};if index<indent_ranges.len&&indent_ranges[index].start==a{indent_ranges[index].end=indent_ranges[index].end.max(b)}else{indent_ranges.insert(index,PointRange{a,b})}}}}
	}
	mut errors:=[]PointRange{}
	for mat in snapshot.matches(span,.errors,QueryOptions{}){
		if mat.captures.len==0{continue};cap:=mat.captures[0];node:=&snapshot.syntax.layers[cap.layer].nodes[cap.node]
		range:=PointRange{node.start_point,node.end_point};mut index:=0;for index<errors.len&&errors[index].start.cmp(range.start)<0{index++};mut end:=index;for end<errors.len&&errors[end].end.cmp(range.end)<0{end++};if end>index{errors.delete_many(index,end-index)};errors.insert(index,range)
	}
	outdents.sort_with_compare(fn(a &Point,b &Point)int{return a.cmp(*b)})
	for position in outdents{for i:=indent_ranges.len-1;i>=0;i--{if indent_ranges[i].contains(position){indent_ranges[i].end=position;break}}}
	starts.sort_with_compare(fn(a &IndentStart,b &IndentStart)int{return a.point.cmp(b.point)})
	mut regex_outdent:=map[u32]u32{};mut seen_suffix:=map[string][]IndentStart{};mut position_index:=0;mut changes:=[]IndentChange{}
	// Regex queries run for every logical line, including the final empty line
	// produced by the sentinel newline in the source's for_each_line iterator.
	for row in start.row..rows.end+1{
		line:=snapshot.text.line(row);offset:=snapshot.text.offset(Point{row:row,column:snapshot.indent_size_for_line(row).len})
		row_language:=snapshot.language_at(offset) or{primary.clone()};row_config:=row_language.get()
		if row_config.decrease_indent_pattern.len>0&&snapshot.adapters.regex_match(&row_config.decrease_indent_pattern,&line){changes<<IndentChange{row:row,delta:.less}}
		if row_config.increase_indent_pattern.len>0&&snapshot.adapters.regex_match(&row_config.increase_indent_pattern,&line){changes<<IndentChange{row:row+1,delta:.greater}}
		for position_index<starts.len&&starts[position_index].point.row<row{
			position:=starts[position_index].clone();mut values:=seen_suffix[position.suffix] or{[]IndentStart{}};values<<position.clone();seen_suffix[position.suffix]=values;position_index++
		}
		for rule in row_config.decrease_indent_patterns{
			if rule.pattern.len==0||!snapshot.adapters.regex_match(&rule.pattern,&line){continue}
			column:=snapshot.indent_size_for_line(row).len;mut basis:=?u32(none)
			for suffix in rule.valid_after{if values:=seen_suffix[suffix]{for i in 0..values.len{position:=&values[i];if same_language(&row_language,&position.language)&&position.point.column<=column{if old:=basis{if position.point.row>old{basis=position.point.row+u32(0)}}else{basis=position.point.row+u32(0)}}}}}
			if value:=basis{regex_outdent[row]=value};break
		}
	}
	mut result:=[]IndentChoice{};mut change_index:=0
	mut previous:=if config.auto_indent_using_last_non_empty_line{previous_nonblank or{u32(0)}}else{if rows.start>0{rows.start-1}else{u32(0)}}
	mut previous_start:=Point{row:previous,column:snapshot.indent_size_for_line(previous).len}
	for row in rows.start..rows.end{
		row_start:=Point{row:row,column:snapshot.indent_size_for_line(row).len};mut indent:=false;mut outdent:=false;mut to_row:=u32(0xffffffff);mut from_regex:=false
		for change_index<changes.len{
			change:=changes[change_index];if change.row>row{break};if change.row==row{if change.delta==.less{outdent=true;from_regex=true}else if change.delta==.greater{indent=true;from_regex=true}};change_index++
		}
		for range in indent_ranges{
			if range.start.row>=row{break}
			if range.start.row==previous&&range.end.cmp(row_start)>0{indent=true}
			if range.end.cmp(previous_start)>0&&range.end.cmp(row_start)<=0{to_row=min(to_row,range.start.row)}
		}
		if basis:=regex_outdent[row]{indent=false;to_row=basis;from_regex=true}
		mut within:=false;for range in errors{if range.start.row<row&&range.end.cmp(row_start)>0{within=true;break}}
		mut choice:=?IndentSuggestion(none)
		if to_row==previous||(outdent&&indent){choice=IndentSuggestion{basis_row:previous,delta:.equal,within_error:within&&!from_regex,explicit_outdent:true}}
		else if indent{choice=IndentSuggestion{basis_row:previous,delta:.greater,within_error:within&&!from_regex}}
		else if to_row<previous{choice=IndentSuggestion{basis_row:to_row,delta:.equal,within_error:within&&!from_regex,explicit_outdent:true}}
		else if outdent{choice=IndentSuggestion{basis_row:previous,delta:.less,within_error:within&&!from_regex,explicit_outdent:true}}
		else if config.auto_indent_using_last_non_empty_line||!snapshot.text.is_line_blank(previous){choice=IndentSuggestion{basis_row:previous,delta:.equal,within_error:within&&!from_regex}}
		result<<IndentChoice{value:choice};previous=row;previous_start=row_start
	}
	return result
}

pub struct AutoindentPlan implements IClone {
pub:
	snapshot BufferSnapshot
	requests []arc.Arc[AutoindentRequest]
}
struct RowIndent {
	size IndentSize
	ignore_empty bool
}
struct OldIndent {
	size IndentSize
	within_error bool
}
struct RequestedRows {
	range RowRange
	original ?u32
	only_outdent bool
}
struct LanguageIndent {
	row u32
	size IndentSize
}
pub fn (buffer &Buffer) compute_autoindents() ?AutoindentPlan{
	snapshot:=buffer.snapshot();if snapshot.syntax.layers.len==0||buffer.autoindent_requests.len==0{return none}
	return AutoindentPlan{snapshot:snapshot,requests:buffer.autoindent_requests.clone()}
}
pub fn (plan &AutoindentPlan) run() map[u32]IndentSize {
	snapshot:=&plan.snapshot;mut sizes:=map[u32]RowIndent{}
	for request_index in 0..plan.requests.len{
		request:=plan.requests[request_index].get();mut row_ranges:=[]RequestedRows{};mut old_to_new:=map[u32]u32{};mut units:=[]LanguageIndent{}
		for entry in request.entries{
			row:=entry.range.start.to_point(&snapshot.text).row;end:=entry.range.end.to_point(&snapshot.text).row+1
			units<<LanguageIndent{row:row,size:entry.indent_size};if old:=entry.old_row{old_to_new[old]=row}
			row_ranges<<RequestedRows{range:RowRange{row,end},original:entry.original_indent_column,only_outdent:entry.only_explicit_outdents}
		}
		mut old_rows:=old_to_new.keys();old_rows.sort();mut old_suggestions:=map[u32]OldIndent{};mut unit_index:=0;mut unit:=IndentSize{}
		for range in contiguous_ranges(&old_rows,100){
			if choices:=request.before_edit.suggest_autoindents(range){for i,choice in choices{if suggestion:=choice.value{
				old_row:=range.start+u32(i);new_row:=old_to_new[old_row]
				for unit_index<units.len&&units[unit_index].row<=new_row{unit=units[unit_index].size;unit_index++}
				mut basis:=request.before_edit.logical_indent_size_for_line(suggestion.basis_row)
				if new_basis:=old_to_new[suggestion.basis_row]{if previous:=old_suggestions[new_basis]{basis=previous.size}}
				old_suggestions[new_row]=OldIndent{size:basis.with_delta(suggestion.delta,unit),within_error:suggestion.within_error}
			}}}
			snapshot.adapters.yield_now()
		}
		unit_index=0;unit=IndentSize{}
		for requested in row_ranges{
			range:=if request.is_block_mode{RowRange{requested.range.start,requested.range.start+1}}else{requested.range}
			if choices:=snapshot.suggest_autoindents(range){for i,choice in choices{if suggestion:=choice.value{
				row:=range.start+u32(i);for unit_index<units.len&&units[unit_index].row<=row{unit=units[unit_index].size;unit_index++}
				basis:=if existing:=sizes[suggestion.basis_row]{existing.size}else{snapshot.logical_indent_size_for_line(suggestion.basis_row)}
				indent:=basis.with_delta(suggestion.delta,unit);mut changed:=true
				if old:=old_suggestions[row]{changed=indent!=old.size&&(!suggestion.within_error||old.within_error)}
				if changed&&(!requested.only_outdent||suggestion.explicit_outdent){sizes[row]=RowIndent{size:indent,ignore_empty:request.ignore_empty_lines}}
			}}}
			if request.is_block_mode{if original:=requested.original{
				new_indent:=if existing:=sizes[requested.range.start]{existing.size}else{snapshot.indent_size_for_line(requested.range.start)}
				delta:=i64(new_indent.len)-i64(original)
				if delta!=0{for row in requested.range.start+1..requested.range.end{if row in sizes{continue};mut size:=snapshot.indent_size_for_line(row);if size.len==0{size.kind=new_indent.kind};if size.kind==new_indent.kind{size.len=u32(max(i64(0),i64(size.len)+delta))};sizes[row]=RowIndent{size:size,ignore_empty:request.ignore_empty_lines}}}
			}}
			snapshot.adapters.yield_now()
		}
	}
	mut result:=map[u32]IndentSize{}
	for row,value in sizes{if value.ignore_empty&&snapshot.text.line_len(row)==0{continue};result[row]=value.size}
	return result
}
pub fn (work &AutoindentWork) run() !map[u32]IndentSize {if !work.ticket.is_alive(){return error('languagebuffer: cancelled autoindent')};plan:=AutoindentPlan{snapshot:work.snapshot.clone(),requests:work.requests.clone()};return plan.run()}
fn (mut buffer Buffer) request_autoindent(budget ?u64,mut cx Context){
	if plan:=buffer.compute_autoindents(){
		// Host work owns its immutable snapshot. A dropped/replaced task makes
		// its weak ticket unusable before an asynchronous result is applied.
		if limit:=budget{if sizes:=cx.adapters.try_autoindent(&plan,limit){buffer.apply_autoindents(sizes,mut cx);return}}
		task:=cx.task();ticket:=task.ticket();buffer.pending_autoindent.clear();buffer.pending_autoindent<<task;cx.autoindent_jobs<<AutoindentWork{ticket:ticket,snapshot:plan.snapshot,requests:plan.requests}
	}else{buffer.autoindent_requests.clear();mut pending:=[]CompletionSender{};for buffer.wait_for_autoindent_txs.len>0{pending<<buffer.wait_for_autoindent_txs.pop_left()};for i in 0..pending.len{pending[i].complete(none,none,'')}}
}
fn (buffer &Buffer) autoindent_id() ?u64{if buffer.pending_autoindent.len>0{return buffer.pending_autoindent[0].lease.get().id};return none}
pub fn (mut buffer Buffer) complete_autoindent(id u64,sizes map[u32]IndentSize,mut cx Context) bool{
	if (buffer.autoindent_id() or{return false})!=id{return false};if buffer.pending_autoindent.len==0{return false};task:=buffer.pending_autoindent.pop();task.finish();buffer.apply_autoindents(sizes,mut cx);return true
}
fn (mut buffer Buffer) apply_autoindents(sizes map[u32]IndentSize,mut cx Context){
	buffer.autoindent_requests.clear();mut pending:=[]CompletionSender{};for buffer.wait_for_autoindent_txs.len>0{pending<<buffer.wait_for_autoindent_txs.pop_left()}
	mut rows:=sizes.keys();rows.sort();mut edits:=[]TextEdit{}
	for row in rows{if edit:=edit_for_indent_size_adjustment(row,indent_size_for_line(&buffer.text.snapshot,row),sizes[row]){edits<<TextEdit{range:edit.range.to_offset(&buffer.text.snapshot),text:edit.text}}}
	preserve:=buffer.preserve_preview();id:=buffer.edit(edits,none,mut cx);if preserve{buffer.refresh_preview()}
	for i in 0..pending.len{pending[i].complete(id,none,'')}
}
