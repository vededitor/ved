// Translation of crates/language_tools/src/syntax_tree_view.rs.
module syntaxtreeview

import sync.arc

pub struct Range {pub:start int end int}
pub struct Point {pub:row int column int}
pub struct Node implements IClone {pub:kind string named bool field_name ?string range Range start_position Point end_position Point parent int=-1}
pub struct SyntaxLayer {pub:language string nodes []Node}
pub struct BufferSnapshot implements IClone {pub:id u64 layers []arc.Arc[SyntaxLayer]}
pub struct Excerpt {pub:buffer_id u64 buffer_start int buffer_end int multibuffer_start int}
pub struct Highlight {pub:key u64 ranges []Range}
pub struct EditorData {
pub mut:
 title string
 buffers []BufferSnapshot
 excerpts []Excerpt
 selection Range
 selection_reversed bool
 highlights []Highlight
 selection_autoscroll bool
 notifications int
}
pub struct EditorCell {id u64 mut:data shared EditorData}
pub struct Editor implements Owned {core arc.Arc[EditorCell]}
pub fn new_editor(id u64,data EditorData) Editor {return Editor{core:arc.new(EditorCell{id:id,data:data})}}
pub fn (editor &Editor) clone() Editor {return Editor{core:editor.core.clone()}}
pub fn (editor &Editor) id() u64 {return editor.core.get().id}
pub fn (editor &Editor) title() string {cell:=editor.core.get();rlock cell.data {return cell.data.title.clone()}}
pub fn (editor &Editor) replace_snapshot(buffers []BufferSnapshot,excerpts []Excerpt,selection Range) {cell:=editor.core.get();lock cell.data {cell.data.buffers=buffers;cell.data.excerpts=excerpts;cell.data.selection=selection}}
pub fn (editor &Editor) select(range Range,reversed bool) {cell:=editor.core.get();lock cell.data {cell.data.selection=range;cell.data.selection_reversed=reversed;cell.data.selection_autoscroll=true;cell.data.notifications++}}
pub fn (editor &Editor) selected() (Range,bool) {cell:=editor.core.get();rlock cell.data {return cell.data.selection,cell.data.selection_reversed}}
pub fn (editor &Editor) highlights() []Highlight {cell:=editor.core.get();rlock cell.data {mut result:=[]Highlight{};for h in cell.data.highlights {result<<Highlight{key:h.key,ranges:h.ranges.clone()}};return result}}
pub struct WorkspaceData {mut:view_count int action_visible bool registered bool}
pub struct Workspace {mut:data shared WorkspaceData}
pub fn new_workspace() arc.Arc[Workspace] {return arc.new(Workspace{})}
pub fn init(workspace &arc.Arc[Workspace]) {cell:=workspace.get();lock cell.data {cell.data.action_visible=false;cell.data.registered=true}}
pub fn workspace_action_visible(workspace &arc.Arc[Workspace]) bool {cell:=workspace.get();rlock cell.data {return cell.data.action_visible}}
pub struct BufferState {pub:buffer_id u64 active_layer ?arc.Arc[SyntaxLayer]}
pub fn (state &BufferState) clone() BufferState {return BufferState{buffer_id:state.buffer_id,active_layer:if layer:=state.active_layer {?arc.Arc[SyntaxLayer](layer.clone())} else {none}}}
pub struct EditorState {pub:editor Editor active_buffer ?BufferState subscription_active bool=true}
pub fn (state &EditorState) clone() EditorState {return EditorState{editor:state.editor.clone(),active_buffer:if buffer:=state.active_buffer {?BufferState(buffer.clone())} else {none},subscription_active:state.subscription_active}}
pub fn (state &EditorState) has_language() bool {if buffer:=state.active_buffer {return buffer.active_layer!=none};return false}
struct ViewData {mut:editor ?EditorState last_active_editor ?Editor selected_descendant_ix ?int hovered_descendant_ix ?int scroll_to ?int focus_requested bool notifications int}
pub struct ViewCell implements Drop {id u64 workspace arc.Weak[Workspace] mut:data shared ViewData}
fn (mut cell ViewCell) drop() {
 if workspace:=cell.workspace.upgrade() {state:=workspace.get();lock state.data {state.data.view_count--;if state.data.view_count<=0 {state.data.action_visible=false}}}
 lock cell.data {cell.data.editor=none;cell.data.last_active_editor=none}
 cell.workspace.drop()
}
pub struct SyntaxTreeView implements Owned {core arc.Arc[ViewCell]}
pub fn (view &SyntaxTreeView) clone() SyntaxTreeView {return SyntaxTreeView{core:view.core.clone()}}
pub fn (view &SyntaxTreeView) downgrade() arc.Weak[ViewCell] {return view.core.downgrade()}
pub fn new(workspace &arc.Arc[Workspace],id u64,active ?Editor) SyntaxTreeView {
 state:=workspace.get();lock state.data {state.data.view_count++;state.data.action_visible=true}
 view:=SyntaxTreeView{core:arc.new(ViewCell{id:id,workspace:workspace.downgrade()})}
 view.handle_item_updated(active)
 return view
}
pub fn (view &SyntaxTreeView) handle_item_updated(active ?Editor) {
 editor:=active or {return}
 if editor.id()==view.core.get().id {return}
 cell:=view.core.get()
 mut retain:=false
 lock cell.data {
  if state:=cell.data.editor {if state.has_language() {cell.data.last_active_editor=if state.editor.id()!=editor.id() {?Editor(editor.clone())} else {none};retain=true}}
 }
 if !retain {view.set_editor(editor)}
}
pub fn (view &SyntaxTreeView) handle_item_removed(item_id u64) {
 if view.active_editor_id()!=?u64(item_id) {return}
 cell:=view.core.get()
 lock cell.data {cell.data.editor=none;cell.data.notifications++}
 view.update_active_editor()
}
pub fn (view &SyntaxTreeView) update_active_editor() {
 cell:=view.core.get();mut next:=?Editor(none)
 lock cell.data {if editor:=cell.data.last_active_editor {next=editor.clone()};cell.data.last_active_editor=none}
 if editor:=next {view.set_editor(editor)}
}
pub fn (view &SyntaxTreeView) set_editor(editor Editor) {
 cell:=view.core.get();mut same:=false;mut had_editor:=false
 rlock cell.data {if state:=cell.data.editor {same=state.editor.id()==editor.id();had_editor=true}}
 if same {return}
 // The source clears this key on the incoming editor before replacing state.
 if had_editor {clear_editor_highlights(&editor,cell.id)}
 lock cell.data {cell.data.editor=EditorState{editor:editor}}
 view.editor_updated(true)
}
struct ActiveSelection {buffer BufferSnapshot range Range}
fn active_selection(editor &Editor) ?ActiveSelection {
 cell:=editor.core.get()
 rlock cell.data {
  mut chosen:=?ActiveSelection(none)
  for excerpt in cell.data.excerpts {
   length:=excerpt.buffer_end-excerpt.buffer_start
   lo:=max_int(cell.data.selection.start,excerpt.multibuffer_start)
   hi:=min_int(cell.data.selection.end,excerpt.multibuffer_start+length)
   if lo>hi {continue}
   for buffer in cell.data.buffers {if buffer.id==excerpt.buffer_id {chosen=ActiveSelection{buffer:buffer.clone(),range:Range{start:excerpt.buffer_start+lo-excerpt.multibuffer_start,end:excerpt.buffer_start+hi-excerpt.multibuffer_start}};break}}
  }
  return chosen
 }
}
pub fn (view &SyntaxTreeView) editor_updated(did_reparse bool) bool {
 cell:=view.core.get()
 mut state:=?EditorState(none)
 rlock cell.data {if existing:=cell.data.editor {state=existing.clone()}}
 mut current:=state or {return false}
 active:=active_selection(&current.editor) or {return false}
 mut chosen:=?arc.Arc[SyntaxLayer](none)
 mut previous:=?arc.Arc[SyntaxLayer](none)
 if buffer:=current.active_buffer {
  if layer:=buffer.active_layer {if did_reparse {previous=layer.clone()} else if buffer.buffer_id==active.buffer.id {chosen=layer.clone()}}
 }
 if chosen==none {
  if prev:=previous {
   root:=prev.get();if root.nodes.len==0 {return false}
   mut best_distance:=i64(0x7fffffffffffffff)
   for layer in active.buffer.layers {candidate:=layer.get();if candidate.language!=root.language || candidate.nodes.len==0 {continue};distance:=abs_i64(i64(candidate.nodes[0].range.start)-root.nodes[0].range.start)+abs_i64(i64(candidate.nodes[0].range.end)-root.nodes[0].range.end);if distance<best_distance {best_distance=distance;chosen=layer.clone()}}
  } else if active.buffer.layers.len>0 {chosen=active.buffer.layers[0].clone()}
 }
 layer:=chosen or {
  lock cell.data {cell.data.editor=EditorState{editor:current.editor.clone(),active_buffer:BufferState{buffer_id:active.buffer.id}}}
  return false
 }
 node_index:=node_for_range(layer.get(),active.range)
 current=EditorState{editor:current.editor.clone(),active_buffer:BufferState{buffer_id:active.buffer.id,active_layer:layer}}
 lock cell.data {cell.data.editor=current;cell.data.selected_descendant_ix=if node_index>=0 {?int(node_index)} else {none};cell.data.scroll_to=cell.data.selected_descendant_ix;cell.data.notifications++}
 return node_index>=0
}
fn node_for_range(layer &SyntaxLayer,range Range) int {
 if layer.nodes.len==0 {return -1}
 mut cursor:=0
 for {
  mut child:=-1
  for i,node in layer.nodes {if node.parent==cursor && node.range.end>=range.start {child=i;break}}
  if child<0 {break}
  cursor=child
  if range.start!=range.end && layer.nodes[cursor].range.end==range.start {for i:=cursor+1;i<layer.nodes.len;i++ {if layer.nodes[i].parent==layer.nodes[cursor].parent {cursor=i;break}}}
 }
 for {node:=&layer.nodes[cursor];if node.range.start<=range.start && node.range.end>=range.end {break};if node.parent<0 {break};cursor=node.parent}
 return cursor
}
fn min_int(a int,b int) int {return if a<b {a} else {b}}
fn max_int(a int,b int) int {return if a>b {a} else {b}}
fn abs_i64(x i64) i64 {return if x<0 {-x} else {x}}
pub type EditorRangeUpdate = fn (editor &Editor,range Range,key u64)
pub fn (view &SyntaxTreeView) update_editor_with_range_for_descendant_ix(index int,update EditorRangeUpdate) bool {
 cell:=view.core.get();mut state:=?EditorState(none)
 rlock cell.data {if s:=cell.data.editor {state=s.clone()}}
 current:=state or {return false};buffer:=current.active_buffer or {return false};layer:=buffer.active_layer or {return false}
 nodes:=layer.get();if index<0 || index>=nodes.nodes.len {return false};range:=nodes.nodes[index].range
 editor:=current.editor.core.get();mut mapped:=?Range(none)
 rlock editor.data {for excerpt in editor.data.excerpts {if excerpt.buffer_id==buffer.buffer_id && range.start>=excerpt.buffer_start && range.end<=excerpt.buffer_end {mapped=Range{start:excerpt.multibuffer_start+range.start-excerpt.buffer_start,end:excerpt.multibuffer_start+range.end-excerpt.buffer_start};break}}}
 result:=mapped or {return false};update(&current.editor,result,cell.id);return true
}
pub fn set_editor_highlights(editor &Editor,key u64,ranges &[]Range) {
 cell:=editor.core.get();lock cell.data {mut found:=false;for i,h in cell.data.highlights {if h.key==key {cell.data.highlights[i]=Highlight{key:key,ranges:ranges.clone()};found=true;break}};if !found {cell.data.highlights<<Highlight{key:key,ranges:ranges.clone()}};cell.data.notifications++}
}
pub fn clear_editor_highlights(editor &Editor,key u64) {cell:=editor.core.get();lock cell.data {for i:=cell.data.highlights.len-1;i>=0;i-- {if cell.data.highlights[i].key==key {cell.data.highlights.delete(i)}}}}
fn select_node(editor &Editor,range Range,key u64) {_=key;editor.select(range,true)}
fn highlight_node(editor &Editor,range Range,key u64) {ranges:=[range];set_editor_highlights(editor,key,&ranges)}
pub fn (view &SyntaxTreeView) click_node(index int) bool {return view.update_editor_with_range_for_descendant_ix(index,select_node)}
pub fn (view &SyntaxTreeView) hover_node(index int) bool {
 cell:=view.core.get();lock cell.data {if cell.data.hovered_descendant_ix==?int(index) {return false};cell.data.hovered_descendant_ix=index;cell.data.notifications++}
 return view.update_editor_with_range_for_descendant_ix(index,highlight_node)
}
pub struct RenderedNode {pub:index int field_name ?string kind string named bool range_text string depth int selected bool indentation_rems f32}
pub fn render_node(node &Node,index int,depth int,selected bool) RenderedNode {return RenderedNode{index:index,field_name:node.field_name,kind:if node.named {node.kind.clone()} else {format_anonymous_node_kind(&node.kind)},named:node.named,range_text:format_node_range(node),depth:depth,selected:selected,indentation_rems:f32(depth)}}
pub fn (view &SyntaxTreeView) compute_items(layer &SyntaxLayer,range Range) []RenderedNode {
 cell:=view.core.get();mut selected:=?int(none);rlock cell.data {selected=cell.data.selected_descendant_ix}
 mut items:=[]RenderedNode{}
 for index in max_int(0,range.start)..min_int(range.end,layer.nodes.len) {mut depth:=0;mut parent:=layer.nodes[index].parent;for parent>=0 {depth++;parent=layer.nodes[parent].parent};items<<render_node(&layer.nodes[index],index,depth,selected==?int(index))}
 return items
}
pub struct RenderedView {pub:rows []RenderedNode total_count int empty_title string empty_help string has_scrollbar bool}
pub fn (view &SyntaxTreeView) render(visible Range) RenderedView {
 cell:=view.core.get();mut state:=?EditorState(none);rlock cell.data {if s:=cell.data.editor {state=s.clone()}}
 if s:=state {if buffer:=s.active_buffer {if layer:=buffer.active_layer {return RenderedView{rows:view.compute_items(layer.get(),visible),total_count:layer.get().nodes.len,has_scrollbar:true}}};return RenderedView{empty_title:'Current editor has no associated language',empty_help:'Try assigning a language orswitching to a different buffer'}}
 return RenderedView{empty_title:'Not attached to an editor',empty_help:'Focus an editor to show a new tree view'}
}
pub fn (view &SyntaxTreeView) focus_handle() u64 {return view.core.get().id}
pub fn to_item_events() []string {return []string{}}
pub fn (view &SyntaxTreeView) tab_content_text() string {return 'Syntax Tree'}
pub fn (view &SyntaxTreeView) telemetry_event_text() ?string {return none}
pub fn (view &SyntaxTreeView) can_split() bool {return true}
pub fn (view &SyntaxTreeView) clone_on_split(id u64) ?SyntaxTreeView {
 cell:=view.core.get();workspace:=cell.workspace.upgrade() or {return none};mut editor:=?Editor(none)
 rlock cell.data {if state:=cell.data.editor {editor=state.editor.clone()}}
 return new(&workspace,id,editor)
}
pub fn (view &SyntaxTreeView) on_removed() {cell:=view.core.get();rlock cell.data {if state:=cell.data.editor {clear_editor_highlights(&state.editor,cell.id)}}}
pub fn (view &SyntaxTreeView) selected_descendant() ?int {cell:=view.core.get();rlock cell.data {return cell.data.selected_descendant_ix}}
pub fn (view &SyntaxTreeView) active_editor_id() ?u64 {cell:=view.core.get();rlock cell.data {if state:=cell.data.editor {return state.editor.id()}};return none}
pub fn (view &SyntaxTreeView) active_layer() ?arc.Arc[SyntaxLayer] {cell:=view.core.get();rlock cell.data {if state:=cell.data.editor {if buffer:=state.active_buffer {if layer:=buffer.active_layer {return layer.clone()}}}};return none}
pub struct SyntaxTreeToolbarItemView {pub mut:tree_view ?SyntaxTreeView subscription_active bool notifications int}
pub fn new_toolbar() SyntaxTreeToolbarItemView {return SyntaxTreeToolbarItemView{}}
pub fn default_toolbar() SyntaxTreeToolbarItemView {return new_toolbar()}
pub struct LayerMenu {pub:header string labels []string}
pub fn (toolbar &SyntaxTreeToolbarItemView) render_menu() ?LayerMenu {
 view:=toolbar.tree_view or {return none};cell:=view.core.get();mut state:=?EditorState(none);rlock cell.data {if s:=cell.data.editor {state=s.clone()}}
 editor:=state or {return none};buffer:=editor.active_buffer or {return none};layer:=buffer.active_layer or {return none}
 mut labels:=[]string{};ecell:=editor.editor.core.get();rlock ecell.data {for b in ecell.data.buffers {if b.id==buffer.buffer_id {for candidate in b.layers {if candidate.get().nodes.len>0 {labels<<candidate.get().language+' '+format_node_range(&candidate.get().nodes[0])}};break}}}
 return LayerMenu{header:render_header(layer.get()),labels:labels}
}
pub fn (toolbar &SyntaxTreeToolbarItemView) select_layer(index int) bool {
 view:=toolbar.tree_view or {return false};cell:=view.core.get();mut state:=?EditorState(none);rlock cell.data {if s:=cell.data.editor {state=s.clone()}}
 editor:=state or {return false};buffer:=editor.active_buffer or {return false};mut layer:=?arc.Arc[SyntaxLayer](none)
 ecell:=editor.editor.core.get();rlock ecell.data {for b in ecell.data.buffers {if b.id==buffer.buffer_id && index>=0 && index<b.layers.len {layer=b.layers[index].clone();break}}}
 chosen:=layer or {return false}
 lock cell.data {cell.data.editor=EditorState{editor:editor.editor.clone(),active_buffer:BufferState{buffer_id:buffer.buffer_id,active_layer:chosen}};cell.data.selected_descendant_ix=none;cell.data.notifications++;cell.data.focus_requested=true}
 return true
}
pub fn render_header(layer &SyntaxLayer) string {return if layer.nodes.len>0 {layer.language+' '+format_node_range(&layer.nodes[0])} else {layer.language.clone()}}
pub fn (toolbar &SyntaxTreeToolbarItemView) render_update_button() ?string {if view:=toolbar.tree_view {cell:=view.core.get();rlock cell.data {if editor:=cell.data.last_active_editor {return "Update view to '${editor.title()}'"}}};return none}
pub fn format_node_range(node &Node) string {return '[${node.start_position.row+1}:${node.start_position.column+1} - ${node.end_position.row+1}:${node.end_position.column+1}]'}
pub fn format_anonymous_node_kind(kind &string) string {
 mut escaped:=''
 for c in kind.runes() {escaped+=match c {`\n` {'\\n'} `\r` {'\\r'} `\t` {'\\t'} `\\` {'\\\\'} `"` {'\\"'} `'` {"\\'"} `\0` {'\\0'} else {if c<0x20 || (c>=0x7f && c<=0x9f) {'\\u{${u32(c):x}}'} else {c.str()}}}}
 return '"'+escaped+'"'
}
pub struct RenderedToolbar {pub:menu ?LayerMenu update_tooltip ?string gap_rems f32=0.25}
pub fn (toolbar &SyntaxTreeToolbarItemView) render() RenderedToolbar {return RenderedToolbar{menu:toolbar.render_menu(),update_tooltip:toolbar.render_update_button()}}
pub enum ToolbarItemLocation {primary_left hidden}
pub fn (mut toolbar SyntaxTreeToolbarItemView) set_active_pane_item(view ?SyntaxTreeView) ToolbarItemLocation {
 if tree:=view {toolbar.tree_view=tree;toolbar.subscription_active=true;return .primary_left}
 toolbar.tree_view=none;toolbar.subscription_active=false;return .hidden
}
