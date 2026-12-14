// SPDX-License-Identifier: Apache-2.0
module datatableexample
import math
import sync.arc

pub struct Point implements Copy {pub: x f32 y f32}
pub struct Bounds implements Copy {pub: origin Point width f32 height f32}
pub fn (bounds Bounds) contains(point Point) bool {return point.x>=bounds.origin.x && point.x<=bounds.origin.x+bounds.width && point.y>=bounds.origin.y && point.y<=bounds.origin.y+bounds.height}
pub struct Range implements Copy {pub: start int end int}
pub interface ScrollHandle {
 bounds() Bounds
 offset() Point
 content_height() f32
 set_offset(Point)
}
pub struct MissingScrollHandle {}
pub fn (_ MissingScrollHandle) bounds() Bounds {return Bounds{}}
pub fn (_ MissingScrollHandle) offset() Point {return Point{}}
pub fn (_ MissingScrollHandle) content_height() f32 {return 0}
pub fn (_ MissingScrollHandle) set_offset(_ Point) {panic('GPUI scroll handle adapter unavailable')}
pub interface Notify {mut: notify()}
pub struct DataTable {
mut:
 /// Use `Rc` to share the same quote data across multiple items, avoid cloning.
 // V Arc retains that same data sharing; its stronger synchronization is not
 // observable by this single-threaded UI.
 quotes []arc.Arc[Quote]
 visible_range Range
 scroll_handle arc.Arc[ScrollHandle]
 /// The position in thumb bounds when dragging start mouse down.
 drag_position ?Point
}
pub fn new_table(scroll_handle arc.Arc[ScrollHandle]) DataTable {return DataTable{scroll_handle:scroll_handle}}
pub fn (mut table DataTable) generate(mut rng Random) {
 mut quotes:=[]arc.Arc[Quote]{cap:total_items}
 for _ in 0..total_items {quotes<<arc.new(random_quote(mut rng))}
 table.quotes=quotes
}
pub fn (table &DataTable) quote_count() int {return table.quotes.len}
pub fn (table &DataTable) table_bounds() Bounds {return table.scroll_handle.get().bounds()}
pub fn (table &DataTable) scroll_top() f32 {return table.scroll_handle.get().offset().y}
pub fn (table &DataTable) scroll_height() f32 {return table.scroll_handle.get().content_height()}
fn clamp(value f32,min f32,max f32) f32 {
 assert min<=max,'invalid source clamp range'
 return if value<min {min}else if value>max {max}else{value}
}
pub struct Scrollbar {
pub:
 id string='scrollbar'
 empty bool
 top f32
 width f32=scrollbar_thumb_width
 height f32=scrollbar_thumb_height
 background u32=0xc0c0c0
 hover_background u32=0xa0a0a0
 styles []string=['absolute','right_1','rounded_lg','canvas:size_full']
 table_bounds Bounds
 scroll_height f32
 scroll_handle arc.Arc[ScrollHandle]
}
pub fn (table &DataTable) render_scrollbar() Scrollbar {
 scroll_height:=table.scroll_height()
 table_bounds:=table.table_bounds()
 if table_bounds.height==0 {return Scrollbar{empty:true,table_bounds:table_bounds,scroll_handle:table.scroll_handle.clone()}}
 percentage:=-table.scroll_top()/scroll_height
 offset_top:=clamp(table_bounds.height*percentage,4,f32(math.max(table_bounds.height-scrollbar_thumb_height-4,4)))
 return Scrollbar{top:offset_top,table_bounds:table_bounds,scroll_height:scroll_height,scroll_handle:table.scroll_handle.clone()}
}
pub fn (bar &Scrollbar) mouse_down(mut table DataTable,mouse Point,thumb_bounds Bounds) {
 if !thumb_bounds.contains(mouse) {return}
 table.drag_position=Point{x:mouse.x-thumb_bounds.origin.x-bar.table_bounds.origin.x,y:mouse.y-thumb_bounds.origin.y-bar.table_bounds.origin.y}
}
pub fn (_ &Scrollbar) mouse_up(mut table DataTable) {table.drag_position=none}
pub fn (bar &Scrollbar) mouse_move(mut table DataTable,mouse Point,dragging bool,mut notify Notify) {
 if !dragging {return}
 drag:=table.drag_position or {return}
 percentage:=clamp((mouse.y-bar.table_bounds.origin.y+drag.y)/bar.table_bounds.height,0,1)
 offset_y:=clamp((bar.scroll_height-bar.table_bounds.height)*percentage,0,bar.scroll_height-scrollbar_thumb_height)
 bar.scroll_handle.get().set_offset(Point{x:0,y:-offset_y})
 notify.notify()
}
pub fn (mut table DataTable) visible_rows(range Range) []TableRow {
 table.visible_range=range
 mut rows:=[]TableRow{cap:range.end-range.start}
 for i in range.start..range.end {if i>=0 && i<table.quotes.len {rows<<new_row(i,table.quotes[i].clone())}}
 return rows
}
pub struct TableView {
pub:
 summary string
 root_styles []string=['background:white','text_sm','size_full','p_4','gap_2','flex','flex_col']
 container_styles []string=['flex','flex_col','flex_1','overflow_hidden','border_1','border_color:e0e0e0','rounded_sm']
 header_styles []string=['flex','flex_row','w_full','overflow_hidden','border_b_1','border_color:e0e0e0','text_color:555555','background:f0f0f0','py_1','px_2','text_xs']
 headers []Cell
 list_id string='items'
 item_count int
 list_styles []string=['relative','size_full','uniform_list:size_full']
 scroll_handle arc.Arc[ScrollHandle]
 scrollbar Scrollbar
}
pub fn (table &DataTable) render() TableView {
 mut headers:=[]Cell{}
 for i in 0..field_keys.len {headers<<Cell{text:field_keys[i].replace('_',' ').to_upper(),width:field_widths[i],styles:['whitespace_nowrap','flex_shrink_0','truncate','px_1']}}
 return TableView{summary:'Total ${table.quotes.len} items, visible range: ${table.visible_range.start}..${table.visible_range.end}',headers:headers,item_count:table.quotes.len,scroll_handle:table.scroll_handle.clone(),scrollbar:table.render_scrollbar()}
}
pub struct WindowOptions implements Copy {pub: focus bool=true centered bool=true width f32=1280 height f32=1000}
pub struct ExampleSetup implements Owned {}
pub interface AppContext {
mut:
 load_fonts() bool
 new_scroll_handle() !arc.Arc[ScrollHandle]
 open_window(WindowOptions,DataTable) !
 activate(bool)
}
pub fn (_ ExampleSetup) run(mut cx AppContext) ! {
 if !cx.load_fonts() {return}
 mut table:=new_table(cx.new_scroll_handle()!)
 mut rng:=SystemRandom{}
 table.generate(mut rng)
 cx.open_window(WindowOptions{},table)!
 cx.activate(true)
}
pub interface Application {
mut:
 run(ExampleSetup) !
 web_init() !
}
pub struct MissingApplication {}
pub fn (_ MissingApplication) run(_ ExampleSetup) ! {return error('GPUI application adapter unavailable')}
pub fn (_ MissingApplication) web_init() ! {return error('GPUI web initialization adapter unavailable')}
pub fn run_example(mut application Application) ! {application.run(ExampleSetup{})!}
pub fn main_entry(mut application Application) ! {run_example(mut application)!}
pub fn start(mut application Application) ! {application.web_init()!;run_example(mut application)!}
