// SPDX-License-Identifier: Apache-2.0
module gpuifacade

pub const ui_backend = 'ui2'

pub struct ExportBinding {
pub:
	rust_module string
	v_module string
}

// V imports are explicit; these bindings document all public/private facade
// modules and external reexports without introducing a Rust UI dependency.
pub fn export_bindings() []ExportBinding {
	return [
		ExportBinding{rust_module: 'action', v_module: 'gpuiactions'},
		ExportBinding{rust_module: 'app', v_module: 'gpuiapp'},
		ExportBinding{rust_module: 'asset_cache', v_module: 'gpuiimagecache'},
		ExportBinding{rust_module: 'assets', v_module: 'ui2 assets adapter'},
		ExportBinding{rust_module: 'color', v_module: 'gpuicolor'},
		ExportBinding{rust_module: 'element', v_module: 'elementcore'},
		ExportBinding{rust_module: 'elements', v_module: 'ui2 widgets'},
		ExportBinding{rust_module: 'executor', v_module: 'gpuiexecutor'},
		ExportBinding{rust_module: 'geometry', v_module: 'geometry'},
		ExportBinding{rust_module: 'gestures', v_module: 'gpuigestures'},
		ExportBinding{rust_module: 'global', v_module: 'gpuifacade.GlobalContext'},
		ExportBinding{rust_module: 'input', v_module: 'gpuiinput'},
		ExportBinding{rust_module: 'inspector', v_module: 'gpuiinspector'},
		ExportBinding{rust_module: 'interactive', v_module: 'gpuiinteractive'},
		ExportBinding{rust_module: 'keymap', v_module: 'gpuikeymap'},
		ExportBinding{rust_module: 'path_builder', v_module: 'pathbuilder'},
		ExportBinding{rust_module: 'path_winding', v_module: 'pathwinding'},
		ExportBinding{rust_module: 'platform', v_module: 'ui2 platform adapter'},
		ExportBinding{rust_module: 'profiler', v_module: 'gpuiprofiler'},
		ExportBinding{rust_module: 'scene', v_module: 'gpuiscene'},
		ExportBinding{rust_module: 'shared_uri', v_module: 'ui2 shared URI adapter'},
		ExportBinding{rust_module: 'spring', v_module: 'gpuispring'},
		ExportBinding{rust_module: 'style', v_module: 'gpuistyle'},
		ExportBinding{rust_module: 'styled', v_module: 'gpuistyled'},
		ExportBinding{rust_module: 'subscription', v_module: 'gpuisubscription'},
		ExportBinding{rust_module: 'svg_renderer', v_module: 'gpuisvgrenderer'},
		ExportBinding{rust_module: 'text_system', v_module: 'ui2 text adapter'},
		ExportBinding{rust_module: 'view', v_module: 'gpuiview'},
		ExportBinding{rust_module: 'window', v_module: 'ui2 window adapter'},
		ExportBinding{rust_module: 'arena', v_module: 'gpuiarena'},
		ExportBinding{rust_module: 'platform_scheduler', v_module: 'platformscheduler'},
		ExportBinding{rust_module: 'tab_stop', v_module: 'tabstop'},
		ExportBinding{rust_module: 'colors', v_module: 'gpuicolor'},
		ExportBinding{rust_module: 'prelude', v_module: 'explicit V imports'},
		ExportBinding{rust_module: 'queue', v_module: 'gpuiqueue'},
		ExportBinding{rust_module: 'randomized_element_tree', v_module: 'randomizedelementtree'},
		ExportBinding{rust_module: 'bench', v_module: 'gpuibenchcontext'},
		ExportBinding{rust_module: 'seeds', v_module: 'test-only seed adapter'},
		ExportBinding{rust_module: 'test', v_module: 'test-only UI2 harness'},
		ExportBinding{rust_module: 'debug_overlay', v_module: 'gpuidebugoverlay'},
		ExportBinding{rust_module: 'hot_reload', v_module: 'UI2 hot-reload adapter'},
		ExportBinding{rust_module: '_accessibility', v_module: 'gpuiaccessibility'},
		ExportBinding{rust_module: '_ownership_and_data_flow', v_module: 'V ownership guide'},
		ExportBinding{rust_module: 'accesskit', v_module: 'UI2 accessibility adapter'},
		ExportBinding{rust_module: 'http_client', v_module: 'httpclientcore'},
		ExportBinding{rust_module: 'proptest', v_module: 'test-only property harness'},
		ExportBinding{rust_module: 'subsecond', v_module: 'native hot-patch callback adapter'},
		ExportBinding{rust_module: 'anyhow', v_module: 'V results (!T)'},
		ExportBinding{rust_module: 'inventory', v_module: 'V compile-time registration'},
		ExportBinding{rust_module: 'rand', v_module: 'rand'},
		ExportBinding{rust_module: 'schemars', v_module: 'schema adapter'},
		ExportBinding{rust_module: 'serde', v_module: 'V data model'},
		ExportBinding{rust_module: 'serde_json', v_module: 'json2'},
		ExportBinding{rust_module: 'gpui_macros', v_module: 'V generic context contracts and UI2 adapters'},
		ExportBinding{rust_module: 'gpui_shared_string', v_module: 'owned string or sync.arc.Arc[string]'},
		ExportBinding{rust_module: 'gpui_util::arc_cow::ArcCow', v_module: 'explicit Arc sharing and owned clones'},
		ExportBinding{rust_module: 'refineable', v_module: 'deriverefineable'},
		ExportBinding{rust_module: 'taffy', v_module: 'gpuitaffy'},
		ExportBinding{rust_module: 'util', v_module: 'gpuiutil'},
		ExportBinding{rust_module: 'pollster::block_on', v_module: 'host task completion adapter'},
		ExportBinding{rust_module: 'key_dispatch', v_module: 'keydispatch'},
	]
}

// The private zero-sized marker corresponds to the source sealed trait. Hosts
// expose public context interfaces while keeping their implementation token private.
struct Sealed {}
