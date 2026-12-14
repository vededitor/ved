// SPDX-License-Identifier: GPL-3.0-or-later
module tabularpreviewview

import ui
import time
import modules.ui.tabulartable

pub struct Theme {
pub:
 editor_background u32
 text_muted u32
 buffer_font_size f64
}
pub struct RenderState {
pub mut:
 row_height f32
 is_loading bool
 number_of_cols int
 show_perf_metrics_overlay bool
 metrics tabulartable.PerformanceMetrics
}

// Integrates the existing TableView list state, columns, focus handle and
// settings menu. Every visual result is a V UI Element. The host wires the
// action IDs and focus callbacks to the actual V UI application.
pub interface RenderHost {
 line_height() f32
 pixel_snap(f32) f32
 settings_popover_menu(ui.Rect) ui.Element
 create_table(ui.Rect) ui.Element
 render_performance_metrics_overlay(ui.Rect,&tabulartable.PerformanceMetrics) ui.Element
 bind_table_actions(ui.Element) ui.Element
 spinner(ui.Rect) ui.Element
mut:
 remeasure()
}
fn empty_view(state &RenderState,host &RenderHost,frame ui.Rect,theme Theme) ui.Element {
 // Settings stay reachable before the table, and its header-embedded
 // settings trigger, have anything to render.
 menu := host.settings_popover_menu(ui.rect(frame.width-36,4,32,28))
 message := if state.is_loading { 'Loading…' } else { 'No data to display' }
 center_y := (frame.height+36)/2-12
 label_width := f64(180)
 center_x := (frame.width-label_width)/2
 mut children := []ui.Element{}
 children << menu
 if state.is_loading {
  children << host.spinner(ui.rect(center_x-18,center_y+2,16,16))
 }
 children << ui.label('table-empty-message',message,ui.rect(center_x,center_y,label_width,24),ui.TextStyle{color:theme.text_muted,size:theme.buffer_font_size,align:.center})
 return ui.view('table-empty',ui.rect(0,0,frame.width,frame.height),ui.BoxStyle{transparent:true},children)
}

pub fn render(mut state RenderState,mut host RenderHost,frame ui.Rect,theme Theme,dev_tools bool) ui.Element {
 row_height := host.pixel_snap(host.line_height())
 if row_height != state.row_height {
  state.row_height = row_height
  // Font size (rem size, buffer font override, ...) changed since the list
  // was last measured: prior rows and unmeasured-item height hints are now
  // wrong. Unlike reset_with_uniform_height, remeasure preserves scroll
  // position and keeps each item's previous size as a hint.
  host.remeasure()
 }
 start := time.sys_mono_now()
 inner_frame := ui.rect(0,0,frame.width,frame.height)
 child := if state.is_loading || state.number_of_cols == 0 {
  empty_view(&state,host,inner_frame,theme)
 } else {
  host.create_table(inner_frame)
 }
 // TableView key context: move_focused_cell, extend_selection and
 // clear_selection are routed through the host's V UI action registration.
 table := host.bind_table_actions(ui.view('TableView',inner_frame,ui.BoxStyle{bg:theme.editor_background},[child]))
 finished := time.sys_mono_now()
 state.metrics.timings['render_prep'] = tabulartable.Timing{duration_ns:finished-start,measured_at_ns:time.sys_mono_now()}
 mut children := [table]
 if dev_tools && state.show_perf_metrics_overlay {
  children << host.render_performance_metrics_overlay(inner_frame,&state.metrics)
 } else {
  state.metrics.rendered_indices.clear()
 }
 return ui.view('table-preview',frame,ui.BoxStyle{transparent:true},children)
}
