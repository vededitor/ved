// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/examples/data_table.rs.
module datatableexample
import math
import rand
import sync.arc

pub const total_items=10000
pub const scrollbar_thumb_width=f32(8)
pub const scrollbar_thumb_height=f32(100)
pub interface Random {
mut:
 number(min f64,max f64) f64
 integer(min i64,max i64) i64
 boolean(probability f64) bool
}
pub struct SystemRandom {}
pub fn (_ &SystemRandom) number(min f64,max f64) f64 {return rand.f64_in_range(min,max) or {panic(err)}}
pub fn (_ &SystemRandom) integer(min i64,max i64) i64 {return rand.i64_in_range(min,max) or {panic(err)}}
pub fn (_ &SystemRandom) boolean(probability f64) bool {return rand.f64()<probability}
pub struct Quote {
pub:
 name string
 symbol string
 last_done f64
 prev_close f64
 open f64
 high f64
 low f64
 timestamp u64
 volume i64
 turnover f64
 ttm f64
 market_cap f64
 float_cap f64
 shares f64
 pb f64
 pe f64
 eps f64
 dividend f64
 dividend_yield f64
 dividend_per_share f64
 dividend_date string
 dividend_payment f64
}
pub fn random_quote(mut rng Random) Quote {
 // simulate a base price in a realistic range
 prev_close:=rng.number(100,200)
 change:=rng.number(-5,5)
 last_done:=prev_close+change
 open:=prev_close+rng.number(-3,3)
 high:=math.max(prev_close+rng.number(0,10),open)
 low:=math.min(prev_close-rng.number(0,10),open)
 timestamp:=u64(rng.integer(0,86400))
 volume:=rng.integer(1000000,100000000)
 turnover:=last_done*f64(volume)
 mut symbol:=''
 if rng.boolean(0.5) {symbol='${rng.integer(100,1000):03}.${rng.integer(0,10)}'}
 else {symbol=rune(rng.integer(65,91)).str()+rune(rng.integer(65,91)).str()}
 symbol+='.'+rune(rng.integer(65,91)).str()
 name:='${symbol} ${rng.integer(1,100)} - #${rng.integer(10000,100000)}'
 ttm:=rng.number(0,10)
 market_cap:=rng.number(1000000,10000000)
 float_cap:=market_cap+rng.number(1000,10000)
 shares:=rng.number(100,1000)
 pb:=market_cap/shares
 pe:=market_cap/shares
 eps:=market_cap/shares
 dividend:=rng.number(0,10)
 dividend_yield:=rng.number(0,10)
 dividend_per_share:=rng.number(0,10)
 dividend_date:='${rng.integer(2000,2023)}-${rng.integer(1,12)}-${rng.integer(1,28)}'
 dividend_payment:=rng.number(0,10)
 return Quote{name:name,symbol:symbol,last_done:last_done,prev_close:prev_close,open:open,high:high,low:low,timestamp:timestamp,volume:volume,turnover:turnover,ttm:ttm,market_cap:market_cap,float_cap:float_cap,shares:shares,pb:pb,pe:pe,eps:eps,dividend:dividend,dividend_yield:dividend_yield,dividend_per_share:dividend_per_share,dividend_date:dividend_date,dividend_payment:dividend_payment}
}
pub fn (quote &Quote) change() f64 {return (quote.last_done-quote.prev_close)/quote.prev_close*100}
pub fn (quote &Quote) change_color() u32 {return if quote.change()>0 {u32(0x00ff00)}else{u32(0xff0000)}}
pub fn (quote &Quote) turnover_ratio() f64 {return f64(quote.volume)/quote.turnover*100}
pub struct Field {pub: key string width f32}
pub const field_keys=['id','symbol','name','last_done','prev_close','open','low','high','ttm','market_cap','float_cap','turnover','volume','turnover_ratio','pe','pb','eps','shares','dividend','yield','dividend_per_share','dividend_date','dividend_payment','timestamp']
pub const field_widths=[f32(64),64,180,80,80,80,80,80,50,96,96,120,100,96,64,64,64,96,64,64,64,96,64,120]
pub struct TableRow implements Owned, Drop {pub: ix int quote arc.Arc[Quote]}
pub fn (mut row TableRow) drop() {row.quote.drop()}
pub fn new_row(ix int,quote arc.Arc[Quote]) TableRow {return TableRow{ix:ix,quote:quote}}
pub struct Cell {pub: text string width f32 color ?u32 styles []string=['whitespace_nowrap','truncate','px_1']}
pub fn (row &TableRow) render_cell(key &string,width f32,color u32) Cell {
 quote:=row.quote.get()
 text:=match *key {
  'id' {row.ix.str()} 'symbol' {quote.symbol.clone()} 'name' {quote.name.clone()}
  'last_done' {'${quote.last_done:.3f}'} 'prev_close' {'${quote.prev_close:.3f}'} 'change' {'${quote.change():.2f}%'}
  'timestamp' {quote.timestamp.str()} 'open' {'${quote.open:.2f}'} 'low' {'${quote.low:.2f}'} 'high' {'${quote.high:.2f}'}
  'ttm' {'${quote.ttm:.2f}'} 'eps' {'${quote.eps:.2f}'}
  'market_cap' {'${quote.market_cap/1000000:.2f} M'} 'float_cap' {'${quote.float_cap/1000000:.2f} M'}
  'turnover' {'${quote.turnover/1000000:.2f} M'} 'volume' {'${f64(quote.volume)/1000000:.2f} M'}
  'turnover_ratio' {'${quote.turnover_ratio():.2f}%'} 'pe' {'${quote.pe:.2f}'} 'pb' {'${quote.pb:.2f}'} 'shares' {'${quote.shares:.2f}'}
  'dividend' {'${quote.dividend:.2f}'} 'yield' {'${quote.dividend_yield:.2f}%'} 'dividend_per_share' {'${quote.dividend_per_share:.2f}'}
  'dividend_date' {quote.dividend_date.clone()} 'dividend_payment' {'${quote.dividend_payment:.2f}'} else {'--'.to_owned()}
 }
 colored:=*key in ['last_done','prev_close','change','timestamp','open','low','high','ttm','eps']
 return Cell{text:text,width:width,color:if colored {?u32(color)}else{none}}
}
pub struct RowView {pub: cells []Cell background u32 border_color u32=0xe0e0e0 styles []string=['flex','flex_row','border_b_1','py_0p5','px_2']}
pub fn (row TableRow) render() RowView {
 mut owned:=row
 defer {owned.drop()}
 color:=owned.quote.get().change_color()
 mut cells:=[]Cell{}
 for i in 0..field_keys.len {cells<<owned.render_cell(&field_keys[i],field_widths[i],color)}
 return RowView{cells:cells,background:if owned.ix%2==0 {u32(0xffffff)}else{u32(0xfafafa)}}
}
