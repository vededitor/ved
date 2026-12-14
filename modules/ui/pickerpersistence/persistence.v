// SPDX-License-Identifier: GPL-3.0-or-later
module pickerpersistence

import json
import math
import modules.storage.dbkvp
import modules.ui.pickershape

const pickers_namespace = 'pickers_v2'

// The UI host schedules the owning write task and logs errors, as Rust's
// db::write_and_log does. The persistence operations themselves are synchronous
// and take a borrowed store; callers can move a cloned store into their task.
pub fn store_shape_for_this_layout(store &dbkvp.KeyValueStore, picker_delegate &string, preview_layout ?pickershape.Layout, shape pickershape.Centered, window &pickershape.Window) ! {
    config := from_centered(shape, window)
    scoped := store.scoped(&pickers_namespace)
    scoped.write(shape_key(picker_delegate, preview_layout), json.encode(config)) or {
        return error('Could not serialize size of picker: ${err.msg()}')
    }
    // Must be written after the shape or loading can break
    // if this future is ever cancelled.
    scoped.write(last_layout_key(picker_delegate), layout_as_str(preview_layout))!
}

// Persist the last-used preview layout without touching the stored shape.
//
// Changing the preview position (e.g. right/below/hidden) without resizing
// must still be remembered, so this is called whenever the layout changes.
pub fn store_last_layout(store &dbkvp.KeyValueStore, picker_delegate &string, preview_layout ?pickershape.Layout) ! {
    scoped := store.scoped(&pickers_namespace)
    scoped.write(last_layout_key(picker_delegate), layout_as_str(preview_layout))!
}

pub struct LoadedShape {
pub:
    value ?pickershape.Shape
}

pub fn try_load_shape(store &dbkvp.KeyValueStore, picker_delegate &string, preview_layout ?pickershape.Layout) !LoadedShape {
    scoped := store.scoped(&pickers_namespace)
    stored := scoped.read(shape_key(picker_delegate, preview_layout)) or {
        return error('Could not read picker shape from KeyValueStore: ${err.msg()}')
    }
    shape := stored.value or { return LoadedShape{} }
    return LoadedShape{value: pickershape.horizontally_centered(parse_shape(&shape)!)}
}

pub struct LoadedLayout {
pub:
    value ?pickershape.Layout
}

pub fn load_last_preview_layout(store &dbkvp.KeyValueStore, picker_delegate &string) !LoadedLayout {
    scoped := store.scoped(&pickers_namespace)
    stored := scoped.read(last_layout_key(picker_delegate)) or {
        return error('Could not read last picker layout from KeyValueStore: ${err.msg()}')
    }
    layout := stored.value or { return LoadedLayout{} }
    return parse_layout(&layout)
}

fn parse_shape(encoded &string) !pickershape.Centered {
    config := json.decode(PickerConfig, *encoded) or {
        return error('Could not deserialize loaded picker shape from persistence: ${err.msg()}')
    }
    return config.into_centered()
}

fn shape_key(picker_delegate &string, preview_layout ?pickershape.Layout) string {
    return '${*picker_delegate}/${layout_as_str(preview_layout)}'
}

fn last_layout_key(picker_delegate &string) string {
    return '${*picker_delegate}/LAST_PREVIEW_LAYOUT'
}

pub fn layout_as_str(layout ?pickershape.Layout) string {
    selected := layout or { return 'none' }
    return match selected { .hidden { 'hidden' } .below { 'below' } .right { 'right' } }
}

pub fn parse_layout(s &string) !LoadedLayout {
    return match *s {
        'hidden' { LoadedLayout{value: pickershape.Layout.hidden} }
        'below' { LoadedLayout{value: pickershape.Layout.below} }
        'right' { LoadedLayout{value: pickershape.Layout.right} }
        'none' { LoadedLayout{} }
        else { return error('Unknown layout: ${*s}') }
    }
}

// A resized picker for persisting its size. All values are stored as fractions
// of the viewport so they remain meaningful across window sizes.
pub struct PickerConfig {
pub:
    width f32        // relative fraction of viewport
    height f32       // relative fraction of viewport
    preview_size f32 // relative fraction of viewport
}

pub fn from_centered(shape pickershape.Centered, window &pickershape.Window) PickerConfig {
    return PickerConfig{
        width: shape.width.as_viewport_fraction(window).raw()
        height: shape.height.as_viewport_fraction(window).raw()
        preview_size: shape.preview_size.raw()
    }
}

pub fn (config PickerConfig) into_centered() pickershape.Centered {
    return pickershape.Centered{
        width: pickershape.relative_width_viewport(math.clamp(config.width, f32(0), f32(1)))
        height: pickershape.relative_height_viewport(math.clamp(config.height, f32(0), f32(1)))
        preview_size: pickershape.viewport_fraction(math.clamp(config.preview_size, f32(0), f32(1)))
    }
}
