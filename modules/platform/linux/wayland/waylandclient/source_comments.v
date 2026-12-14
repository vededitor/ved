// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module waylandclient

// Exact indexed production-comment ledger; V ownership/adapter details accompany the bodies.

// client.rs:L118:C001
// /// Used to convert evdev scancode to xkb scancode

// client.rs:L198:C002
// /// Pacing for retry ticks: a fixed 60Hz interval. Retries only occur for throttled or

// client.rs:L199:C003
// /// failed-present frames, so matching the output's actual refresh rate wouldn't be observable.

// client.rs:L206:C004
// // Per the xdg-activation spec, so that programs we launch don't inherit the token.

// client.rs:L207:C005
// // SAFETY: `LinuxPlatform::new` calls this before it starts any threads.

// client.rs:L212:C006
// /// Takes the Wayland connection that `WAYLAND_SOCKET` hands to this process, as libwayland does.

// client.rs:L216:C007
// // Removed so that programs we launch don't inherit it, as libwayland does.

// client.rs:L217:C008
// // SAFETY: `LinuxPlatform::new` calls this before it starts any threads.

// client.rs:L227:C009
// // SAFETY: the process that started us passes this descriptor for us to own. It is inherited

// client.rs:L228:C010
// // across exec, so mark it close-on-exec to keep it from programs we launch.

// client.rs:L302:C011
// // Accept any xdg_wm_base version up to 6, which added the `suspended`

// client.rs:L303:C012
// // toplevel state; older compositors bind at their own version.

// client.rs:L365:C013
// // TODO: Multi seat support

// client.rs:L378:C014
// // Surface to Window mapping

// client.rs:L380:C015
// // Output to scale mapping

// client.rs:L382:C016
// // Kept after each `done`, since outputs only resend the properties that

// client.rs:L383:C017
// // changed before the next one.

// client.rs:L386:C018
// // Registry global names of the outputs, for `global_remove`.

// client.rs:L416:C019
// /// The environment this connection was made in, without its activation token.

// client.rs:L418:C020
// /// Long-lived sources this client registered on the loop, removed when it drops.

// client.rs:L554:C021
// /// URI to open in the web browser.

// client.rs:L556:C022
// /// Path to open in the file explorer.

// client.rs:L558:C023
// /// A window from ourselves to raise.

// client.rs:L574:C024
// /// This struct is required to conform to Rust's orphan rules, so we can dispatch on the state but hand the

// client.rs:L575:C025
// /// window to GPUI.

// client.rs:L586:C026
// /// Reports that the outputs may have changed. The client state and

// client.rs:L587:C027
// /// `LinuxCommon` must not be borrowed, since GPUI reads the displays while

// client.rs:L588:C028
// /// handling it.

// client.rs:L602:C029
// /// Returns the client, or `None` if it was dropped, for example by a switch to headless mode.

// client.rs:L607:C030
// /// The only output, when exactly one is connected.

// client.rs:L623:C031
// // Release the client borrow before ticking: the tick re-enters GPUI, which can

// client.rs:L624:C032
// // borrow the client again (e.g. IME updates).

// client.rs:L636:C033
// /// Queue a retry tick for `surface_id` one refresh interval from now. An immediate

// client.rs:L637:C034
// /// retry would spin against the frame-rate throttle that deferred the draw in the

// client.rs:L638:C035
// /// first place.

// client.rs:L833:C036
// // No surface to apply the hidden cursor to.

// client.rs:L837:C037
// // Seat lost its pointer capability; nothing to hide.

// client.rs:L881:C038
// /// A connection to the Wayland compositor.

// client.rs:L882:C039
// ///

// client.rs:L883:C040
// /// Not `Clone`: dropping it tears down the connection and its event-loop sources.

// client.rs:L919:C041
// /// Returns the path of the socket that `WAYLAND_DISPLAY` names, as libwayland resolves it.

// client.rs:L941:C042
// // We rely on the wl_pointer.frame event

// client.rs:L972:C043
// /// Connects to the Wayland compositor `environment` names, or through `inherited_socket` when

// client.rs:L973:C044
// /// given, and registers its event sources on `handle`.

// client.rs:L974:C045
// ///

// client.rs:L975:C046
// /// Dropping the connection removes its sources, leaving the loop and `common` usable without

// client.rs:L976:C047
// /// Wayland.

// client.rs:L1146:C048
// // From here on, `Drop` removes whatever was registered if a later step fails.

// client.rs:L1224:C049
// // Receive the outputs' descriptions now, so displays are known before

// client.rs:L1225:C050
// // the app's first windows open.

// client.rs:L1297:C051
// // TODO: Get screen capture working on wayland. Be sure to try window resizing as that may

// client.rs:L1298:C052
// // be tricky.

// client.rs:L1299:C053
// //

// client.rs:L1300:C054
// // start_scap_default_target_source()

// client.rs:L1317:C055
// // Popups name their parent explicitly. Other kinds are parented to the focused window.

// client.rs:L1326:C056
// // A popup grab must reference a press event or the compositor declines it and

// client.rs:L1327:C057
// // immediately dismisses the popup, so use the most recent press serial, or no

// client.rs:L1328:C058
// // grab before any press.

// client.rs:L1391:C059
// // Don't clobber the invisible cursor; restore reads back from `cursor_style`.

// client.rs:L1400:C060
// // cursor-shape-v1 isn't supported, set the cursor using a surface.

// client.rs:L1720:C061
// // The callback's timestamp uses a clock the protocol leaves unspecified,

// client.rs:L1721:C062
// // so frame timing measures from receipt, as the other platforms do.

// client.rs:L1793:C063
// // Compositors before wl_output v4 may also list modes the

// client.rs:L1794:C064
// // output isn't using.

// client.rs:L1858:C065
// // The close logic will be handled in drop_window()

// client.rs:L1883:C066
// // Close logic will be handled in drop_window()

// client.rs:L1908:C067
// // The close logic will be handled in drop_window()

// client.rs:L2097:C068
// // Prevent keyboard events from repeating after opening e.g. a file chooser and closing it quickly

// client.rs:L2253:C069
// // If the new scheduled time is in the past the event will repeat as soon as possible

// client.rs:L2310:C070
// // IBus Intercepts keys like `a`, `b`, but those keys are needed for vim mode.

// client.rs:L2311:C071
// // We should only send ASCII characters to Zed, otherwise a user could remap a letter like `か` or `相`.

// client.rs:L2362:C072
// // These values are coming from <linux/input-event-codes.h>.

// client.rs:L2427:C073
// // No Motion follows Enter unless the pointer keeps moving, so synthesize

// client.rs:L2428:C074
// // a MouseMove to establish hover at the entry position.

// client.rs:L2475:C075
// // cursor-shape-v1 isn't supported, set the cursor using a surface.

// client.rs:L2512:C076
// // Record presses only. Requests referencing this serial (popup grabs,

// client.rs:L2513:C077
// // interactive moves) are declined when given a release serial.

// client.rs:L2535:C078
// // text_input_v3 don't have something like a reset function

// client.rs:L2602:C079
// // Axis Events

// client.rs:L2742:C080
// // The gesture manager doesn't generate events

// client.rs:L2874:C081
// // Clipboard

// client.rs:L2878:C082
// // At most we store a clipboard offer and a drag and drop offer.

// client.rs:L2895:C083
// // Drag and drop

// client.rs:L2954:C084
// // Prevent dropping text from other programs.

// client.rs:L3027:C085
// // Drag and drop

// client.rs:L3034:C086
// // Clipboard
