// SPDX-License-Identifier: GPL-3.0-or-later
module svgpreviewview

import sync.arc

pub struct MissingUi2Host {}
pub fn (mut _ MissingUi2Host) create_focus() !arc.Arc[Resource] { return error('svgpreviewview: create_focus UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) subscribe_workspace(_ u64) !arc.Arc[Resource] { return error('svgpreviewview: subscribe_workspace UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) subscribe_buffer(_ u64) !arc.Arc[Resource] { return error('svgpreviewview: subscribe_buffer UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) buffer_snapshot(_ &Buffer) !string { return error('svgpreviewview: buffer_snapshot UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) start_render(_ string, _ f32, _ u64) !arc.Arc[Resource] { return error('svgpreviewview: start_render UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) drop_image(_ Image) ! { return error('svgpreviewview: drop_image UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) notify()  { panic('svgpreviewview: notify UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) open_buffer(_ ProjectPath) !Buffer { return error('svgpreviewview: open_buffer UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) active_pane(_ u64) !u64 { return error('svgpreviewview: active_pane UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) pane_items(_ u64) ![]PreviewItem { return error('svgpreviewview: pane_items UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) active_buffer(_ u64) ![]MultiBuffer { return error('svgpreviewview: active_buffer UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) item_for_action(_ u64) !ActionItem { return error('svgpreviewview: item_for_action UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) adjacent_pane(_ u64, _ u64) !u64 { return error('svgpreviewview: adjacent_pane UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) activate_item(_ u64, _ int, _ bool, _ bool) ! { return error('svgpreviewview: activate_item UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) add_preview(_ u64, _ SvgPreviewView, _ bool, _ bool) ! { return error('svgpreviewview: add_preview UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) register_action(_ u64, _ Action) ! { return error('svgpreviewview: register_action UI2/native adapter is not connected') }
pub fn (mut _ MissingUi2Host) file_icon(_ &string) !TextOption { return error('svgpreviewview: file_icon UI2/native adapter is not connected') }
