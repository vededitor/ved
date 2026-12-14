// SPDX-License-Identifier: GPL-3.0-or-later
module tabularrendertable

import ui
import modules.ui.tabularparser as parser
import modules.ui.tabledataengine as engine

pub enum RowRenderMechanism {variable_list uniform_list}
pub enum VerticalAlignment {top middle bottom}
pub struct CellId {pub: row int; col int}
pub struct Selection {pub: focus CellId; first_row int; last_row int; first_col int; last_col int}
pub struct Settings {pub: rendering_with RowRenderMechanism; multiline bool; show_debug_info bool; vertical_alignment VerticalAlignment}
pub struct Theme {pub: line_number u32; selected u32; hover u32; text u32; background u32}
pub interface Host {
 header(string,int,ui.Rect) ui.Element
 row_identifier_header(ui.Rect) ui.Element
 row_identifier(int,int,ui.Rect) ?ui.Element
 selectable_cell(CellId,string,VerticalAlignment,ui.Rect,bool) ui.Element
}
pub struct TableRenderer {
pub mut:
 rendered_indices []int
}
pub fn (renderer &TableRenderer) render_single_table_row(data &engine.TableDataEngine,display_row int,widths &[]f64,row_height f64,selection ?Selection,settings Settings,theme Theme,host &Host) ?ui.Element {
 // Get actual row index from the sorted mapping.
 index:=data.d2d_mapping().get_data_row(engine.DisplayRow(display_row)) or {return none}
 row_index:=int(index)
 contents:=data.contents.get()
 if row_index<0||row_index>=contents.rows.len||widths.len==0{return none}
 row:=&contents.rows[row_index]
 mut children:=[]ui.Element{}
 first:=host.row_identifier(display_row,row_index,ui.rect(0,0,widths[0],row_height)) or {return none}
 children<<first
 mut x:=widths[0]
 // Remaining columns contain actual table data.
 for col in 0 .. contents.number_of_cols {
  if col+1>=widths.len{break}
  mut text:=''
  mut debug:='Virtual cell'
  if col<row.cells.len {
   cell:=&row.cells[col]
   // TODO: Introduce a null cell type.
   text=cell.content.clone()
   debug=match cell.kind{
    .buffer {'Pos ${cell.start_offset}-${cell.end_offset}'}
    .generated {'Generated cell'}
    .virtual {'Virtual cell'}
   }
  }
  mut bg:=theme.background
  if chosen:=selection {
   if chosen.focus==CellId{row:row_index,col:col}{bg=theme.selected}
   else if display_row>=chosen.first_row&&display_row<=chosen.last_row&&col>=chosen.first_col&&col<=chosen.last_col{bg=theme.hover}
  }
  width:=widths[col+1]
  mut cells:=[]ui.Element{}
  dy:=if settings.show_debug_info{f64(14)}else{f64(0)}
  if settings.show_debug_info{cells<<ui.label('',debug,ui.rect(0,0,width,dy),ui.TextStyle{color:theme.line_number,size:11})}
  cells<<host.selectable_cell(CellId{row:display_row,col:col},text,settings.vertical_alignment,ui.rect(0,dy,width,row_height-dy),settings.multiline)
  children<<ui.view('cell-${display_row}-${col}',ui.rect(x,0,width,row_height),ui.BoxStyle{bg:bg},cells)
  x+=width
 }
 return ui.view('row-${display_row}',ui.rect(0,0,x,row_height),ui.BoxStyle{bg:theme.background},children)
}
// Host supplies resizable column widths, visible list range, and selection
// interactions. First column is pinned by the V UI table integration.
pub fn (mut renderer TableRenderer) create_table(data &engine.TableDataEngine,widths &[]f64,first int,last int,row_height f64,selection ?Selection,settings Settings,theme Theme,frame ui.Rect,host &Host) ui.Element {
 if widths.len==0{return ui.view('table',frame,ui.BoxStyle{},[]ui.Element{})}
 contents:=data.contents.get()
 mut headers:=[]ui.Element{}
 headers<<host.row_identifier_header(ui.rect(0,0,widths[0],row_height))
 mut x:=widths[0]
 for col in 0 .. widths.len-1{
  text:=if col<contents.headers.cells.len&&contents.headers.cells[col].kind!=.virtual{contents.headers.cells[col].content.clone()}else{'Col ${col+1}'}
  headers<<host.header(text,col,ui.rect(x,0,widths[col+1],row_height))
  x+=widths[col+1]
 }
 mut rows:=[]ui.Element{}
 count:=data.d2d_mapping().visible_row_count()
 mut y:=row_height
 for display in max(0,first) .. min(last,count){
  renderer.rendered_indices<<display
  if row:=renderer.render_single_table_row(data,display,widths,row_height,selection,settings,theme,host){
   rows<<ui.view('',ui.rect(0,y,x,row_height),ui.BoxStyle{transparent:true},[row])
   y+=row_height
  }else if settings.rendering_with==.variable_list{
   // A stale mapping can occur while sorting/filtering; return an empty row.
   rows<<ui.view('',ui.rect(0,y,x,row_height),ui.BoxStyle{transparent:true},[]ui.Element{})
   y+=row_height
  }
 }
 rows<<ui.view('table-header',ui.rect(0,0,x,row_height),ui.BoxStyle{bg:theme.background},headers)
 return ui.view('tabular-data-table',frame,ui.BoxStyle{bg:theme.background},rows)
}
