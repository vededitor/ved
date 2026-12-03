// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

pub fn (capability Capability) editable() bool { return capability == .read_write }
pub fn (source BufferEditSource) is_local() bool { return source != .remote }
pub fn cursor_shape_from_settings(shape CursorShape) CursorShape { return shape }
pub fn (state DiskState) mtime() ?i64 { if state.kind == .present { return state.modified_ns }; return none }
pub fn (state DiskState) size() ?u64 { if state.kind == .present { return state.byte_size }; return none }
pub fn (state DiskState) exists() bool { return state.kind == .present }
pub fn (state DiskState) is_deleted() bool { return state.kind == .deleted || (state.kind == .historic && state.was_deleted) }
pub fn (file &FileHandle) as_local() ?FileHandle { if file.get().local { return file.clone() }; return none }
pub fn (file &FileHandle) is_local() bool { return file.get().local }
pub fn (file &FileHandle) disk_state() DiskState { return file.get().state }
pub fn (file &'a FileHandle) path['a]() &'a string { return &file.get().path }
pub fn (file &FileHandle) full_path() string { return file.get().full_path_value.clone() }
pub fn (file &FileHandle) file_system_abs_path() ?string { if path := file.get().absolute_path { return path.clone() }; return none }
pub fn (file &FileHandle) path_style() bool { return file.get().windows_paths }
pub fn (file &'a FileHandle) file_name['a]() &'a string { return &file.get().name }
pub fn (file &FileHandle) worktree_id() u64 { return file.get().worktree }
pub fn (file &FileHandle) to_proto() []u8 { return file.get().proto_value.clone() }
pub fn (file &FileHandle) is_private() bool { return file.get().private }
pub fn (file &FileHandle) can_open() bool { return !file.is_local() }
pub fn (file &FileHandle) abs_path() !string { return file.file_system_abs_path() or { return error('languagebuffer: file has no local absolute path') } }
pub fn (file &FileHandle) load() !string { return file.get().load_text(file.get()) }
pub fn (file &FileHandle) load_bytes() ![]u8 { return file.get().load_bytes(file.get()) }

pub fn (a Timestamp) cmp(b Timestamp) int {
	if a.value != b.value { return if a.value < b.value { -1 } else { 1 } }
	return if a.replica_id < b.replica_id { -1 } else if a.replica_id > b.replica_id { 1 } else { 0 }
}
pub fn (version &Version) observed(timestamp Timestamp) bool { return (version.entries[timestamp.replica_id] or { u64(0) }) >= timestamp.value }
pub fn (version &Version) changed_since(other &Version) bool {
	for replica,value in version.entries { if value > (other.entries[replica] or { u64(0) }) { return true } }
	return false
}
pub fn (a &Version) equals(b &Version) bool { return !a.changed_since(b) && !b.changed_since(a) }
pub fn (mut state TextState) tick() Timestamp { state.lamport++; return Timestamp{value:state.lamport,replica_id:state.snapshot.replica_id} }
pub fn (mut state TextState) observe(timestamp Timestamp) { state.lamport = max(state.lamport,timestamp.value) }
pub fn (point Point) cmp(other Point) int {
	if point.row != other.row { return if point.row < other.row { -1 } else { 1 } }
	return if point.column < other.column { -1 } else if point.column > other.column { 1 } else { 0 }
}
pub fn (point Point) min(other Point) Point { return if point.cmp(other)<0 { point } else { other } }
pub fn (point Point) max(other Point) Point { return if point.cmp(other)>0 { point } else { other } }
pub fn (range OffsetRange) len() int { return max(0,range.end-range.start) }
pub fn (range OffsetRange) contains(offset int) bool { return range.start <= offset && offset < range.end }
pub fn (range OffsetRange) contains_inclusive(other OffsetRange) bool { return range.start<=other.start && range.end>=other.end }
pub fn (range OffsetRange) overlaps(other OffsetRange) bool { return range.start < other.end && other.start < range.end }
pub fn (range PointRange) contains(point Point) bool { return range.start.cmp(point)<=0 && range.end.cmp(point)>0 }

fn (text &'a TextSnapshot) bytes['a]() &'a string { return text.content.get() }
pub fn (text &TextSnapshot) len() int { return text.bytes().len }
pub fn (text &TextSnapshot) clip_offset(offset int, bias Bias) int {
	mut at:=max(0,min(offset,text.len()))
	for at>0 && at<text.len() && ((*text.bytes())[at]&0xc0)==0x80 { if bias==.left { at-- } else { at++ } }
	return at
}
pub fn (text &TextSnapshot) point(offset int) Point {
	end:=text.clip_offset(offset,.left)
	mut point:=Point{}
	for i in 0..end { if (*text.bytes())[i]==`\n` { point.row++;point.column=0 } else { point.column++ } }
	return point
}
pub fn (text &TextSnapshot) offset(point Point) int {
	mut row:=u32(0);mut start:=0
	for row<point.row && start<text.len() { if (*text.bytes())[start]==`\n` { row++ };start++ }
	mut end:=start
	for end<text.len() && (*text.bytes())[end]!=`\n` { end++ }
	return text.clip_offset(min(end,start+int(point.column)),.left)
}
pub fn (text &TextSnapshot) max_point() Point { return text.point(text.len()) }
pub fn (text &TextSnapshot) line_len(row u32) u32 { start:=text.offset(Point{row:row}); mut end:=start;for end<text.len()&&(*text.bytes())[end]!=`\n` {end++};return u32(end-start) }
fn (text &'a TextSnapshot) view['a](range OffsetRange) &'a string { start:=text.clip_offset(range.start,.left);end:=text.clip_offset(max(start,range.end),.right);return &(*text.bytes())[start..end] }
pub fn (text &TextSnapshot) line(row u32) string { start:=text.offset(Point{row:row});return (*text.bytes())[start..start+int(text.line_len(row))].clone() }
pub fn (text &TextSnapshot) is_line_blank(row u32) bool { line:=text.line(row);for c in line.runes(){if !rust_is_whitespace(c){return false}};return true }
pub fn (text &TextSnapshot) anchor_before(offset int) Anchor { return text.make_anchor(text,offset,.left) }
pub fn (text &TextSnapshot) anchor_after(offset int) Anchor { return text.make_anchor(text,offset,.right) }
pub fn (anchor Anchor) to_offset(text &TextSnapshot) int { return text.anchor_offset(text,anchor) }
pub fn (anchor Anchor) to_point(text &TextSnapshot) Point { return text.point(anchor.to_offset(text)) }
pub fn (anchor Anchor) cmp(other Anchor,text &TextSnapshot) int {
	a:=anchor.to_offset(text);b:=other.to_offset(text)
	if a!=b{return if a<b{-1}else{1}}
	return if anchor.bias==other.bias{0}else if anchor.bias==.left{-1}else{1}
}
pub fn (range AnchorRange) to_offset(text &TextSnapshot) OffsetRange { return OffsetRange{range.start.to_offset(text),range.end.to_offset(text)} }
pub fn (range OffsetRange) to_point(text &TextSnapshot) PointRange { return PointRange{text.point(range.start),text.point(range.end)} }
pub fn (range PointRange) to_offset(text &TextSnapshot) OffsetRange { return OffsetRange{text.offset(range.start),text.offset(range.end)} }
pub fn offset_in_sub_ranges(ranges &[]AnchorRange,offset int,text &TextSnapshot) bool {
	start:=text.anchor_before(offset);end:=text.anchor_after(offset)
	for range in ranges { if range.end.cmp(start,text)>=0 && range.start.cmp(end,text)<=0 { return true } }
	return false
}
pub fn indent_size_for_text(text &string) IndentSize {
	mut size:=IndentSize.spaces(0)
	for c in text.runes() { if c!=` `&&c!=`\t`{break};if size.len==0{size.kind=if c==` ` {IndentKind.space}else{IndentKind.tab}};size.len++ }
	return size
}
pub fn indent_size_for_line(text &TextSnapshot,row u32) IndentSize { line:=text.line(row);return indent_size_for_text(&line) }

fn (scope &LanguageScope) override_index() int {
	if id:=scope.override_id { for i in 0..scope.language.get().overrides.len { if scope.language.get().overrides[i].id==id {return i} } }
	return -1
}
pub fn (scope &'a LanguageScope) word_characters['a]() &'a []rune {
	index:=scope.override_index();if index>=0 { return &scope.language.get().overrides[index].word_characters };return &scope.language.get().word_characters
}
pub fn (scope &'a LanguageScope) completion_query_characters['a]() &'a []rune {
	index:=scope.override_index();if index>=0 { return &scope.language.get().overrides[index].completion_word_characters };return &scope.language.get().completion_word_characters
}
pub fn (scope &'a LanguageScope) linked_edit_characters['a]() &'a []rune {
	index:=scope.override_index();if index>=0 { return &scope.language.get().overrides[index].linked_word_characters };return &scope.language.get().linked_word_characters
}
pub fn (scope &LanguageScope) override_name() ?string {index:=scope.override_index();if index>=0{return scope.language.get().overrides[index].name.clone()};return none}
pub fn (scope &LanguageScope) comments() []CommentConfig {
	mut result:=[]CommentConfig{}
	index:=scope.override_index()
	if index>=0 { if config:=scope.language.get().overrides[index].documentation_comment {result<<config.clone()};if config:=scope.language.get().overrides[index].block_comment {result<<config.clone()} }
	else { if config:=scope.language.get().documentation_comment {result<<config.clone()};if config:=scope.language.get().block_comment {result<<config.clone()} }
	return result
}

// A native registry retains its real shared resource and reads the current
// version at completion, so changes during a background parse remain visible.
pub fn (registry &LanguageRegistry) current_version() u64 {return registry.read_version(registry)}
fn registry_static_version(registry &LanguageRegistry) u64 {
 if registry.resource!=none{panic('languagebuffer: missing live LanguageRegistry.version adapter')}
 return registry.version
}

// Explicit cloning keeps Arc contents alive across replacement of a snapshot.
pub fn (text &TextSnapshot) clone() TextSnapshot {
 return TextSnapshot{id:text.id,replica_id:text.replica_id,content:text.content.clone(),base_text:text.base_text.clone(),version:text.version.clone(),line_ending:text.line_ending,anchor_offset:text.anchor_offset,make_anchor:text.make_anchor,can_resolve:text.can_resolve,edits_since:text.edits_since}
}
fn (text &TextSnapshot) with_line_ending(ending LineEnding) TextSnapshot {
 return TextSnapshot{id:text.id,replica_id:text.replica_id,content:text.content.clone(),base_text:text.base_text.clone(),version:text.version.clone(),line_ending:ending,anchor_offset:text.anchor_offset,make_anchor:text.make_anchor,can_resolve:text.can_resolve,edits_since:text.edits_since}
}
