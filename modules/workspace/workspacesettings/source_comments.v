// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesettings

// Source comment inventory retained alongside the translated implementation.

// Rust source line 72:
/// Size of the border surrounding the active pane.

// Rust source line 73:
/// When set to 0, the active pane doesn't have any border.

// Rust source line 74:
/// The border is drawn inset.

// Rust source line 75:
///

// Rust source line 76:
/// Default: `0.0`

// Rust source line 77:
// TODO: make this not an option, it is never None

// Rust source line 79:
/// Opacity of inactive panels.

// Rust source line 80:
/// When set to 1.0, the inactive panes have the same opacity as the active one.

// Rust source line 81:
/// If set to 0, the inactive panes content will not be visible at all.

// Rust source line 82:
/// Values are clamped to the [0.0, 1.0] range.

// Rust source line 83:
///

// Rust source line 84:
/// Default: `1.0`

// Rust source line 85:
// TODO: make this not an option, it is never None

// Rust source line 173:
/// Provides convenient access to whether "accessible mode" is enabled, mirroring

// Rust source line 174:
/// [`theme::ActiveTheme`] for the active theme. Import this trait to call

// Rust source line 175:
/// `cx.accessible_mode()`.

// Rust source line 177:
/// Returns whether accessible mode is enabled.

// Rust source line 187:
/// Observes changes to the accessible-mode setting, invoking `callback` with the

// Rust source line 188:
/// new value whenever it changes. Mirrors the common

// Rust source line 189:
/// `cx.observe_global::<SettingsStore>` pattern, but only fires when the value

// Rust source line 190:
/// actually changes. The returned [`Subscription`] must be retained for the

// Rust source line 191:
/// callback to keep firing.
