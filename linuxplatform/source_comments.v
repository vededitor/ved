// SPDX-License-Identifier: Apache-2.0
module linuxplatform

// source-comment 001 (Rust line 51)
// // Values match the defaults on GTK.

// source-comment 002 (Rust line 52)
// // Taken from https://github.com/GNOME/gtk/blob/main/gtk/gtksettings.c#L320

// source-comment 003 (Rust line 79)
// /// A system power change, forwarded from D-Bus to the client's event loop.

// source-comment 004 (Rust line 113)
// /// Runs after each foreground runnable registered by [`LinuxCommon::register_sources`].

// source-comment 005 (Rust line 114)
// ///

// source-comment 006 (Rust line 115)
// /// X11 uses this to handle events that a runnable's requests read into xcb's queue, where

// source-comment 007 (Rust line 116)
// /// they would not wake the event loop.

// source-comment 008 (Rust line 184)
// /// Registers the foreground executor and power listener on a loop shared with display clients.

// source-comment 009 (Rust line 185)
// ///

// source-comment 010 (Rust line 186)
// /// Foreground runnables run as idle callbacks, after the loop has dispatched all pending events.

// source-comment 011 (Rust line 229)
// /// Runs the app's power callback, without `common` borrowed, since the callback

// source-comment 012 (Rust line 230)
// /// can call back into the platform.

// source-comment 013 (Rust line 254)
// // The callback may have replaced itself.

// source-comment 014 (Rust line 290)
// /// GPUI's platform for Linux and FreeBSD.

// source-comment 015 (Rust line 291)
// ///

// source-comment 016 (Rust line 292)
// /// One event loop serves the whole process. The foreground executor and power listener are

// source-comment 017 (Rust line 293)
// /// registered on it once, and the current [`DisplayConnection`] adds and removes its own sources

// source-comment 018 (Rust line 294)
// /// as the app switches between the display modes it allows.

// source-comment 019 (Rust line 297)
// /// The event loop, until `run` takes it.

// source-comment 020 (Rust line 302)
// /// The mode to start in, applied when `run` starts. Windowed in the process's own

// source-comment 021 (Rust line 303)
// /// environment when unset.

// source-comment 022 (Rust line 305)
// /// Taken by the connection made when `run` starts.

// source-comment 023 (Rust line 307)
// /// A requested switch waiting for the event loop to apply it.

// source-comment 024 (Rust line 312)
// /// What a Wayland connection made at startup may use from this process's environment.

// source-comment 025 (Rust line 313)
// ///

// source-comment 026 (Rust line 314)
// /// Both are taken from the environment when the platform is created, before it starts any

// source-comment 027 (Rust line 315)
// /// threads, and are only meaningful for the connection made then.

// source-comment 028 (Rust line 320)
// /// The socket `WAYLAND_SOCKET` names: a connection to the compositor that the process which

// source-comment 029 (Rust line 321)
// /// started us already opened.

// source-comment 030 (Rust line 327)
// /// Creates the platform, headless until `run` connects it in its initial mode.

// source-comment 031 (Rust line 354)
// /// Connects in the initial mode, before the app finishes launching.

// source-comment 032 (Rust line 355)
// ///

// source-comment 033 (Rust line 356)
// /// # Panics

// source-comment 034 (Rust line 357)
// ///

// source-comment 035 (Rust line 358)
// /// Panics if the allowed modes don't allow the initial mode, or if its display server can't

// source-comment 036 (Rust line 359)
// /// be reached, since the app can't start. A windowed initial mode whose environment names no

// source-comment 037 (Rust line 360)
// /// allowed display server starts headless when that's allowed.

// source-comment 038 (Rust line 367)
// // Dropped unused when starting headless, closing any inherited `WAYLAND_SOCKET`.

// source-comment 039 (Rust line 399)
// /// Connects to the display server `backend` in `environment`.

// source-comment 040 (Rust line 400)
// ///

// source-comment 041 (Rust line 401)
// /// `startup` is only given for the connection made when the platform is created.

// source-comment 042 (Rust line 444)
// /// Installs `connection`, then drops the previous one outside the borrow, since dropping a

// source-comment 043 (Rust line 445)
// /// connection can call back into the platform.

// source-comment 044 (Rust line 449)
// // The app caches the keyboard layout and the displays, which belong to

// source-comment 045 (Rust line 450)
// // the connection.

// source-comment 046 (Rust line 460)
// // The callback may have replaced itself.

// source-comment 047 (Rust line 476)
// /// Applies a pending switch.

// source-comment 048 (Rust line 477)
// ///

// source-comment 049 (Rust line 478)
// /// Runs between event-loop iterations, so no event source is mid-dispatch when the

// source-comment 050 (Rust line 479)
// /// connection's sources are added or removed.

// source-comment 051 (Rust line 484)
// // `request_mode` rejects open windows, but one can be opened before this runs.

// source-comment 052 (Rust line 509)
// /// Validates a requested switch, then leaves it for the event loop to apply.

// source-comment 053 (Rust line 548)
// // The wakeup persists until the loop next polls, so a request made before `run` starts is

// source-comment 054 (Rust line 549)
// // applied after its first iteration.

// source-comment 055 (Rust line 709)
// // get the process id of the current process

// source-comment 056 (Rust line 711)
// // get the path to the executable

// source-comment 057 (Rust line 726)
// // Script to wait for the current process to exit and then restart the app.

// source-comment 058 (Rust line 727)
// // Pass dynamic values as positional parameters to avoid shell interpolation issues.

// source-comment 059 (Rust line 946)
// // org.freedesktop.portal.FileChooser only supports "pick files" and "pick directories".

// source-comment 060 (Rust line 1045)
// // get the path of the executable of the current process

// source-comment 061 (Rust line 1061)
// // todo(linux)

// source-comment 062 (Rust line 1122)
// // we lose the zeroizing capabilities at this boundary,

// source-comment 063 (Rust line 1123)
// // a current limitation GPUI's credentials api

// source-comment 064 (Rust line 1191)
// /// Opens `target` with the first of the desktop's launchers that succeeds. Returns whether one

// source-comment 065 (Rust line 1192)
// /// did.

// source-comment 066 (Rust line 1292)
// /// Creates an XKB context for keymaps supplied by Wayland or X11.

// source-comment 067 (Rust line 1293)
// ///

// source-comment 068 (Rust line 1294)
// /// Server keymaps are already resolved and need no local keyboard definitions.

// source-comment 069 (Rust line 1295)
// /// Loading default include paths can fail on systems without those files.

// source-comment 070 (Rust line 1377)
// // Based on cursor names from chromium:

// source-comment 071 (Rust line 1378)
// // https://github.com/chromium/chromium/blob/d3069cf9c973dc3627fa75f64085c6a86c8f41bf/ui/base/cursor/cursor_factory.cc#L113

// source-comment 072 (Rust line 1557)
// // map ctrl-a to `a`

// source-comment 073 (Rust line 1558)
// // ctrl-0..9 may emit control codes like ctrl-[, but

// source-comment 074 (Rust line 1559)
// // we don't want to map them to `[`

// source-comment 075 (Rust line 1578)
// // we only include the shift for upper-case letters by convention,

// source-comment 076 (Rust line 1579)
// // so don't include for numbers and symbols, but do include for

// source-comment 077 (Rust line 1580)
// // tab/enter, etc.

// source-comment 078 (Rust line 1586)
// // Ignore control characters (and DEL) for the purposes of key_char

// source-comment 079 (Rust line 1597)
// /**
//  * Returns which symbol the dead key represents
//  * <https://developer.mozilla.org/en-US/docs/Web/API/UI_Events/Keyboard_event_key_values#dead_keycodes_for_linux>
//  */

// source-comment 080 (Rust line 1677)
// /// Resolve a Linux `dev_t` to PCI vendor/device IDs via sysfs, returning a

// source-comment 081 (Rust line 1678)
// /// [`CompositorGpuHint`] that the GPU adapter selection code can use to

// source-comment 082 (Rust line 1679)
// /// prioritize the compositor's rendering device.
