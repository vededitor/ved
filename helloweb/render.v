// SPDX-License-Identifier: Apache-2.0
module helloweb

// ---------------------------------------------------------------------------
// Render
// ---------------------------------------------------------------------------
pub const bg_base=u32(0x1e1e2e)
pub const bg_surface=u32(0x313244)
pub const bg_overlay=u32(0x45475a)
pub const text_primary=u32(0xcdd6f4)
pub const text_secondary=u32(0xa6adc8)
pub const text_dim=u32(0x6c7086)
pub const accent_yellow=u32(0xf9e2af)
pub const accent_green=u32(0xa6e3a1)
pub const accent_blue=u32(0x89b4fa)
pub const accent_mauve=u32(0xcba6f7)

// Exact declarative GPUI render data; a platform renderer consumes this tree.
pub struct Style {
pub:
 direction string
 width f32
 height f32
 relative_width ?f32
 full_width bool
 full_height bool
 center bool
 gap int
 padding int
 padding_x int
 padding_y f32
 margin_top int
 rounded string
 font_size string
 background u32
 color u32
 pointer bool
}
pub enum ActionKind { none select_preset start_search }
pub struct Action {pub: kind ActionKind preset Preset enabled bool}
pub struct Node implements IClone {
pub:
 id string
 text string
 style Style
 action Action
 children []Node
}
fn label(text string,color u32,font string) Node {return Node{text:text,style:Style{color:color,font_size:font}}}
pub fn (app &HelloWeb) render(parallelism ?int) Node {
 running:=app.is_running()
 // -- Preset buttons --
 mut presets:=[]Node{}
 for i,preset in all_presets {
  selected:=preset==app.selected_preset
  presets << Node{id:'preset:${i}',text:preset.label(),style:Style{padding_x:3,padding_y:1,rounded:'md',font_size:'sm',pointer:true,background:if selected {accent_blue} else {bg_overlay},color:if selected {bg_base} else {text_secondary}},action:Action{kind:.select_preset,preset:preset,enabled:!running}}
 }
 preset_row:=Node{style:Style{direction:'row',gap:2},children:presets}
 // -- Go button --
 go_button:=Node{id:'go',text:if running {'Running…'} else {'Count Primes'},style:Style{padding_x:4,padding_y:6,rounded:'md',pointer:true,background:if running {bg_overlay} else {accent_green},color:if running {text_dim} else {bg_base}},action:Action{kind:.start_search,enabled:!running}}
 // -- Progress / result area --
 mut status:=Node{}
 if app.has_run {
  fraction:=f32(app.current_run.chunks_done)/f32(num_chunks)
  pct:=u32(fraction*100.0)
  message:=if total:=app.current_run.total {
   'Found ${format_number(total)} primes below ${format_number(app.current_run.limit)} in ${app.current_run.elapsed or {0.0}:.0f} ms'
  } else {'Searching up to ${format_number(app.current_run.limit)} … ${app.current_run.chunks_done}/${num_chunks} chunks  (${pct}%)'}
  color:=if app.current_run.total!=none {accent_green} else {accent_blue}
  mut dots:=[]Node{}
  for i:=u64(0);i<num_chunks;i++ {dots << Node{style:Style{width:10,height:10,rounded:'sm',background:if i<app.current_run.chunks_done {accent_mauve} else {bg_overlay}}}}
  status=Node{style:Style{direction:'column',full_width:true,gap:2},children:[label(message,text_primary,''),Node{style:Style{full_width:true,height:8,rounded:'sm',background:bg_overlay},children:[Node{style:Style{full_height:true,relative_width:fraction,rounded:'sm',background:color}}]},Node{style:Style{direction:'row',gap:1,margin_top:2},children:dots}]}
 } else {status=Node{style:Style{direction:'column',full_width:true},children:[label('Select a range and press Count Primes to begin.',text_dim,'')]}}
 // -- History log --
 mut history:=[]Node{}
 for i:=app.history.len-1;i>=0;i-- {history << label(app.history[i].clone(),text_secondary,'sm')}
 // -- Layout --
 threads:=parallelism or {2}
 actual_threads:=if threads<2 {2} else {threads}
 mut children:=[]Node{}
 // Title
 children << label('Prime Sieve — GPUI Web',text_primary,'xl')
 children << label('Background threads: ${actual_threads} · Chunks per run: ${num_chunks}',text_dim,'sm')
 // Controls
 children << Node{style:Style{direction:'column',center:true,gap:3,padding:4,width:500,rounded:'lg',background:bg_surface},children:[label('Count primes below:',accent_yellow,'sm'),preset_row,go_button]}
 // Status
 children << Node{style:Style{direction:'column',width:500,padding:4,rounded:'lg',background:bg_surface},children:[status]}
 // History
 if app.history.len>0 {children << Node{style:Style{direction:'column',width:500,padding:4,rounded:'lg',background:bg_surface,gap:2},children:[label('History',text_dim,'sm'),Node{style:Style{direction:'column',gap:1},children:history}]}}
 return Node{style:Style{direction:'column',full_width:true,full_height:true,background:bg_base,center:true,gap:4,padding:4},children:children}
}
pub fn (mut app HelloWeb) dispatch(action Action) {
 if !action.enabled {return}
 match action.kind {.none {} .select_preset {app.select_preset(action.preset)} .start_search {if !app.is_running() {app.start_search()}}}
}
