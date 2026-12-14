// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream comments from crates/gpui_platform/benches/inspector_render.rs.
module inspectorrenderbench

// // Inputs with open/close cycles or another inspected window exist only with the
// // `inspector` feature.
// // Setup checks, before timing: a toggle that stopped working would otherwise
// // silently measure a different inspector state than the case name says.
// // Keep the other window alive, with its inspector open, while this one is measured.
// // Opening the other window activated it, and inactive windows draw at a throttled
// // rate, so give activation back to the measured window.
