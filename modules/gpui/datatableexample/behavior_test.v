// vtest vflags: -ownership
module datatableexample
import sync.arc

struct FixedRandom {numeric bool}
fn (_ &FixedRandom) number(min f64,max f64) f64 {return (min+max)/2}
fn (_ &FixedRandom) integer(min i64,max i64) i64 {return (min+max)/2}
fn (rng &FixedRandom) boolean(_ f64) bool {return rng.numeric}
struct MockScroll {bounds_value Bounds height f32 offset_y arc.Atomic[int]}
fn (scroll &MockScroll) bounds() Bounds {return scroll.bounds_value}
fn (scroll &MockScroll) offset() Point {return Point{y:f32(scroll.offset_y.load())}}
fn (scroll &MockScroll) content_height() f32 {return scroll.height}
fn (scroll &MockScroll) set_offset(point Point) {scroll.offset_y.store(int(point.y))}
struct Notifier {mut: calls int}
fn (mut notifier Notifier) notify() {notifier.calls++}
fn sample_scroll(height f32,viewport f32,offset int) arc.Arc[ScrollHandle] {
 return arc.new(ScrollHandle(MockScroll{bounds_value:Bounds{origin:Point{x:5,y:8},width:500,height:viewport},height:height,offset_y:arc.new_atomic(offset)}))
}
fn test_random_quote_ranges_and_symbol_formats() {
 mut rng:=FixedRandom{numeric:true}
 quote:=random_quote(mut rng)
 assert quote.prev_close==150 && quote.last_done==150
 assert quote.open<=quote.high && quote.open>=quote.low
 assert quote.timestamp==43200 && quote.volume==50500000
 assert quote.turnover==quote.last_done*f64(quote.volume)
 assert quote.pb==quote.pe && quote.pe==quote.eps
 assert quote.symbol=='550.5.N'
 assert quote.name=='550.5.N 50 - #55000'
 assert quote.dividend_date=='2011-6-14'
 mut alpha:=FixedRandom{}
 other:=random_quote(mut alpha)
 assert other.symbol=='NN.N'
}
fn test_row_fields_formats_color_and_alternating_background() {
 quote:=arc.new(Quote{name:'Acme',symbol:'AC.M',last_done:123.4567,prev_close:100,volume:1000000,turnover:2000000,market_cap:3500000,dividend_yield:2.5,dividend_date:'2022-1-2',timestamp:45})
 row:=new_row(7,quote)
 key:='last_done';cell:=row.render_cell(&key,80,0x00ff00)
 assert cell.text=='123.457' && cell.color==?u32(0x00ff00)
 change_key:='change';assert row.render_cell(&change_key,80,0x00ff00).text=='23.46%'
 market_key:='market_cap';market:=row.render_cell(&market_key,96,0x00ff00);assert market.text=='3.50 M' && market.color==none
 unknown:='unknown';assert row.render_cell(&unknown,10,0).text=='--'
 rendered:=row.render()
 assert rendered.background==0xfafafa && rendered.cells.len==24
 assert rendered.cells[0].text=='7' && rendered.cells[23].text=='45'
 zero:=Quote{last_done:100,prev_close:100};assert zero.change_color()==0xff0000
}
fn test_generate_virtualized_rows_share_same_quote_and_bounds() {
 mut table:=new_table(sample_scroll(5000,500,0))
 mut rng:=FixedRandom{}
 table.generate(mut rng)
 assert table.quote_count()==total_items
 rows:=table.visible_rows(Range{start:9998,end:10003})
 assert rows.len==2
 assert arc.ptr_eq(&rows[0].quote,&table.quotes[9998])
 view:=table.render()
 assert view.item_count==10000
 assert view.summary=='Total 10000 items, visible range: 9998..10003'
 assert view.headers.len==24 && view.headers[3].text=='LAST DONE'
 assert view.headers[2].width==180
}
fn test_scrollbar_drag_mapping_capture_and_release() {
 mut table:=new_table(sample_scroll(5000,500,-100))
 bar:=table.render_scrollbar()
 assert !bar.empty && bar.top==10
 mut notify:=Notifier{}
 thumb:=Bounds{origin:Point{x:480,y:10},width:8,height:100}
 bar.mouse_down(mut table,Point{x:100,y:20},thumb)
 bar.mouse_move(mut table,Point{x:482,y:258},true,mut notify)
 assert notify.calls==0
 bar.mouse_down(mut table,Point{x:482,y:20},thumb)
 bar.mouse_move(mut table,Point{x:482,y:258},false,mut notify)
 assert notify.calls==0
 bar.mouse_move(mut table,Point{x:482,y:258},true,mut notify)
 assert table.scroll_top()==-2268 && notify.calls==1
 bar.mouse_up(mut table)
 bar.mouse_move(mut table,Point{x:482,y:10},true,mut notify)
 assert notify.calls==1
 empty:=new_table(sample_scroll(0,0,0)).render_scrollbar()
 assert empty.empty
}
struct MockApp {mut: calls []string}
fn (mut app MockApp) run(_ ExampleSetup) ! {app.calls<<'run'}
fn (mut app MockApp) web_init() ! {app.calls<<'web_init'}
fn test_native_and_wasm_entrypoint_order() {
 mut native:=MockApp{};main_entry(mut native) or {panic(err)};assert native.calls==['run']
 mut web:=MockApp{};start(mut web) or {panic(err)};assert web.calls==['web_init','run']
}
fn row_lifetime() arc.Weak[Quote] {
 mut quote:=arc.new(Quote{name:'test',last_done:2,prev_close:1})
 weak:=quote.downgrade()
 row:=new_row(1,quote.clone())
 quote.drop()
 assert row.quote.strong_count()==1
 _=row.render()
 return weak
}
fn test_shared_quote_is_released_after_render() {weak:=row_lifetime();assert weak.upgrade()==none}
fn table_lifetime() arc.Weak[ScrollHandle] {
 mut scroll:=sample_scroll(1000,400,0)
 weak:=scroll.downgrade()
 table:=new_table(scroll.clone())
 scroll.drop()
 view:=table.render()
 assert view.scroll_handle.strong_count()==3
 return weak
}
fn test_table_view_retains_and_releases_scroll_owner() {weak:=table_lifetime();assert weak.upgrade()==none}
