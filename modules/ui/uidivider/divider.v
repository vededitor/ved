// SPDX-License-Identifier: Apache-2.0
module uidivider

import ui
import math

pub enum DividerStyle { solid dashed }
pub enum DividerDirection { horizontal vertical }
pub enum DividerColor { border_variant border border_faded }

pub struct Theme {
pub:
 border u32
 border_variant u32
 background u32
}

pub struct Divider implements Copy {
pub:
 direction DividerDirection
 style DividerStyle
 color DividerColor
 inset bool
}

pub fn horizontal() Divider { return Divider{direction: .horizontal} }
pub fn vertical() Divider { return Divider{direction: .vertical} }
pub fn horizontal_dashed() Divider { return Divider{direction: .horizontal, style: .dashed} }
pub fn vertical_dashed() Divider { return Divider{direction: .vertical, style: .dashed} }
pub fn (d Divider) with_color(color DividerColor) Divider {
 return Divider{...d, color: color}
}
pub fn (d Divider) with_inset(inset bool) Divider {
 return Divider{...d, inset: inset}
}

fn mix(fg u32, bg u32) u32 {
 mut value := u32(0)
 for shift in [0, 8, 16] {
  a := (fg >> shift) & 255
  b := (bg >> shift) & 255
  value |= ((a * 6 + b * 4) / 10) << shift
 }
 return value
}

pub fn (d Divider) resolve_color(theme Theme) u32 {
 return match d.color {
  .border { theme.border }
  .border_faded { mix(theme.border, theme.background) }
  .border_variant { theme.border_variant }
 }
}

// Render the one-pixel divider using V UI views, rather than a GPUI path.
// A dashed line has a four-pixel stroke and a two-pixel gap.
pub fn (d Divider) render(id string, x f32, y f32, width f32, height f32, rem f32, theme Theme) ui.Element {
 color := d.resolve_color(theme)
 inset := if d.inset { rem * 0.375 } else { f32(0) }
 horizontal := d.direction == .horizontal
 length := f32(math.max(0, if horizontal { width - 2 * inset } else { height - 2 * inset }))
 mut pieces := []ui.Element{}
 mut offset := f32(0)
 for offset < length {
  span := if d.style == .solid { length } else { f32(math.min(4, length - offset)) }
  frame := if horizontal { ui.rect(inset + offset, 0, span, 1) } else { ui.rect(0, inset + offset, 1, span) }
  pieces << ui.view('divider-segment-${offset}', frame, ui.BoxStyle{bg: color}, []ui.Element{})
  offset += if d.style == .solid { length } else { f32(6) }
 }
 return ui.view(id, ui.rect(x, y, if horizontal { width } else { f32(1) }, if horizontal { f32(1) } else { height }), ui.BoxStyle{transparent: true}, pieces)
}

// Component preview: default, border, inset and dashed in both orientations.
pub fn examples() []Divider {
 return [horizontal(), horizontal().with_color(.border), horizontal().with_inset(true), horizontal_dashed(),
  vertical(), vertical().with_color(.border), vertical().with_inset(true), vertical_dashed()]
}
