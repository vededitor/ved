// SPDX-License-Identifier: Apache-2.0
// Complete production comment ledger from the pinned Rust source.
// Rust doc notation is retained as V comments; implementation comments explain V ownership.
module gpuiapp

// app.rs:L78:C0001
// /// The duration for which native applications wait for futures returned from

// app.rs:L79:C0002
// /// [Context::on_app_quit] before fully quitting.

// app.rs:L82:C0003
// /// Temporary(?) wrapper around [`RefCell<App>`] to help us debug any double borrows.

// app.rs:L83:C0004
// /// Strongly consider removing after stabilization.

// app.rs:L133:C0005
// // Keep the first origin across overlapping shared borrows. The old

// app.rs:L134:C0006
// // origin may remain after release; the next group replaces it.

// app.rs:L209:C0007
// /// A reference to a GPUI application, typically constructed in the `main` function of your app.

// app.rs:L210:C0008
// /// You won't interact with this type much outside of initial configuration and startup.

// app.rs:L213:C0009
// /// A strong handle to an [`Application`] started with [`Application::run_embedded`].

// app.rs:L214:C0010
// ///

// app.rs:L215:C0011
// /// Dropping this handle releases the app, so an embedder must hold it for as long as the

// app.rs:L216:C0012
// /// app should run. While held, it is the embedder's entry point back into GPUI each time

// app.rs:L217:C0013
// /// the external run loop gives it control.

// app.rs:L223:C0014
// /// Invoke `f` with the app context. Must not be called re-entrantly from code that

// app.rs:L224:C0015
// /// is already inside an update; the app state is a `RefCell` and will panic on a

// app.rs:L225:C0016
// /// double borrow.

// app.rs:L231:C0017
// /// An [`AsyncApp`] for use across await points. It holds the app weakly; keeping the

// app.rs:L232:C0018
// /// app alive remains this handle's job.

// app.rs:L238:C0019
// /// Represents an application before it is fully launched. Once your app is

// app.rs:L239:C0020
// /// configured, you'll start the app with `App::run`.

// app.rs:L241:C0021
// /// Builds an app with a caller-provided platform implementation.

// app.rs:L250:C0022
// /// Builds an app with accessibility (AccessKit) integration forcibly

// app.rs:L251:C0023
// /// disabled.

// app.rs:L252:C0024
// ///

// app.rs:L253:C0025
// /// In this mode, accessibility APIs (e.g.

// app.rs:L254:C0026
// /// [`div().role()`][crate::StatefulInteractiveElement::role]) silently

// app.rs:L255:C0027
// /// no-op.

// app.rs:L256:C0028
// ///

// app.rs:L257:C0029
// /// See the [accessibility guide](crate::_accessibility) for an overview of

// app.rs:L258:C0030
// /// the features this disables.

// app.rs:L265:C0031
// /// Assigns the source of assets for the application.

// app.rs:L275:C0032
// /// Configures arguments to pass when restarting the application.

// app.rs:L281:C0033
// /// Sets the HTTP client for the application.

// app.rs:L289:C0034
// /// Configures when the application should automatically quit.

// app.rs:L290:C0035
// /// By default, [`QuitMode::Default`] is used.

// app.rs:L296:C0036
// /// Sets the windowing mode the app starts in. See [`App::request_windowing`].

// app.rs:L297:C0037
// ///

// app.rs:L298:C0038
// /// Defaults to windowed. On Linux, the default environment is the process's own, and the app

// app.rs:L299:C0039
// /// starts headless if that names no allowed display server. On macOS, headless means the app

// app.rs:L300:C0040
// /// starts without a Dock icon or menu bar ([`ActivationPolicy::Accessory`]). Has no effect on

// app.rs:L301:C0041
// /// other platforms.

// app.rs:L307:C0042
// /// Start the application. The provided callback will be called once the

// app.rs:L308:C0043
// /// app is fully launched.

// app.rs:L309:C0044
// ///

// app.rs:L310:C0045
// /// On WebAssembly, this returns immediately and retains the app for the lifetime

// app.rs:L311:C0046
// /// of the Wasm instance. Use [`Self::run_embedded`] to control its lifetime explicitly.

// app.rs:L320:C0047
// // Some platforms only connect to their display server in `run`.

// app.rs:L331:C0048
// /// Start the application for an embedder that drives the run loop itself.

// app.rs:L332:C0049
// ///

// app.rs:L333:C0050
// /// On ordinary platforms `Platform::run` blocks for the lifetime of the app, and the

// app.rs:L334:C0051
// /// app state is kept alive by [`Application::run`]'s stack frame. Embedded platforms —

// app.rs:L335:C0052
// /// where the run loop belongs to someone else, e.g. GPUI compiled into a Wasm guest,

// app.rs:L336:C0053
// /// or a GPUI view hosted inside a foreign native application — implement

// app.rs:L337:C0054
// /// `Platform::run` to invoke the launch callback and return immediately. This method

// app.rs:L338:C0055
// /// supports that shape: it returns an [`ApplicationHandle`] that keeps the app alive

// app.rs:L339:C0056
// /// and lets the embedder re-enter it whenever the external run loop yields control.

// app.rs:L348:C0057
// // Some platforms only connect to their display server in `run`.

// app.rs:L357:C0058
// /// Register a handler to be invoked when the platform instructs the application

// app.rs:L358:C0059
// /// to open one or more URLs.

// app.rs:L367:C0060
// /// Invokes a handler when an already-running application is launched.

// app.rs:L368:C0061
// /// On macOS, this can occur when the application icon is double-clicked or the app is launched via the dock.

// app.rs:L382:C0062
// /// Returns a handle to the [`BackgroundExecutor`] associated with this app, which can be used to spawn futures in the background.

// app.rs:L387:C0063
// /// Returns a handle to the [`ForegroundExecutor`] associated with this app, which can be used to spawn futures in the foreground.

// app.rs:L392:C0064
// /// Returns a reference to the [`TextSystem`] associated with this app.

// app.rs:L397:C0065
// /// Returns the file URL of the executable with the specified name in the application bundle

// app.rs:L407:C0066
// /// The properties of a display that GPUI reports changes to.

// app.rs:L440:C0067
// /// The events that turn one snapshot of the connected displays into the next.

// app.rs:L524:C0068
// /// Defines when the application should automatically quit.

// app.rs:L527:C0069
// /// Use [`QuitMode::Explicit`] on macOS and [`QuitMode::LastWindowClosed`] on other platforms.

// app.rs:L530:C0070
// /// Quit automatically when the last window is closed.

// app.rs:L532:C0071
// /// Quit only when requested via [`App::quit`].

// app.rs:L536:C0072
// /// Controls when GPUI hides the mouse cursor in response to keyboard input.

// app.rs:L537:C0073
// ///

// app.rs:L538:C0074
// /// Restoration on mouse motion is handled by the platform layer; this enum

// app.rs:L539:C0075
// /// only describes the policy for *triggering* a hide.

// app.rs:L542:C0076
// /// Never hide the cursor automatically.

// app.rs:L544:C0077
// /// Hide on character-producing key presses (typing).

// app.rs:L546:C0078
// /// Hide on character-producing key presses, *and* when a key binding

// app.rs:L547:C0079
// /// resolves to an action that consumes the keystroke.

// app.rs:L562:C0080
// /// Create a new instance of the window tab.

// app.rs:L573:C0081
// /// A controller for managing window tabs.

// app.rs:L583:C0082
// /// Create a new instance of the window tab controller.

// app.rs:L591:C0083
// /// Initialize the global window tab controller.

// app.rs:L596:C0084
// /// Get all tab groups.

// app.rs:L601:C0085
// /// Get the next tab group window handle.

// app.rs:L610:C0086
// // TODO: `.keys()` returns arbitrary order, what does "next" mean?

// app.rs:L626:C0087
// /// Get the previous tab group window handle.

// app.rs:L635:C0088
// // TODO: `.keys()` returns arbitrary order, what does "previous" mean?

// app.rs:L655:C0089
// /// Get all tabs in the same window.

// app.rs:L662:C0090
// /// Initialize the visibility of the system window tab controller.

// app.rs:L670:C0091
// /// Get the visibility of the system window tab controller.

// app.rs:L675:C0092
// /// Set the visibility of the system window tab controller.

// app.rs:L681:C0093
// /// Update the last active of a window.

// app.rs:L693:C0094
// /// Update the position of a tab within its group.

// app.rs:L707:C0095
// /// Update the title of a tab.

// app.rs:L731:C0096
// /// Insert a tab into a tab group.

// app.rs:L764:C0097
// /// Remove a tab from a tab group.

// app.rs:L779:C0098
// /// Move a tab to a new tab group.

// app.rs:L790:C0099
// /// Merge all tab groups into a single group.

// app.rs:L808:C0100
// /// Selects the next tab in the tab group in the trailing direction.

// app.rs:L823:C0101
// /// Selects the previous tab in the tab group in the leading direction.

// app.rs:L876:C0102
// // A source-window drop consumes `active_drag` before AppKit ends the dragging session, so this

// app.rs:L877:C0103
// // marker can outlive the active drag and is cleaned up by `FileDropEvent::Ended`.

// app.rs:L881:C0104
// /// Contains the state of the full application, and passed as a reference to a variety of callbacks.

// app.rs:L882:C0105
// /// Other [Context] derefs to this type.

// app.rs:L883:C0106
// /// You need a reference to an `App` to access the state of a [Entity].

// app.rs:L919:C0107
// /// The connected displays, as of the platform's last display change

// app.rs:L920:C0108
// /// notification.

// app.rs:L932:C0109
// /// Per-App element arena. This isolates element allocations between different

// app.rs:L933:C0110
// /// App instances (important for tests where multiple Apps run concurrently).

// app.rs:L934:C0111
// ///

// app.rs:L935:C0112
// /// Kept in its own allocation because draws reach it through a raw pointer

// app.rs:L936:C0113
// /// (`CURRENT_ELEMENT_ARENA`) while a `&mut App` is live. If it were stored

// app.rs:L937:C0114
// /// inline, those accesses would alias memory the `&mut App` claims

// app.rs:L938:C0115
// /// exclusively, which is undefined behavior.

// app.rs:L940:C0116
// /// Per-App event arena.

// app.rs:L943:C0117
// // Drop globals last. We need to ensure all tasks owned by entities and

// app.rs:L944:C0118
// // callbacks are marked cancelled at this point as this will also shutdown

// app.rs:L945:C0119
// // the tokio runtime. As any task attempting to spawn a blocking tokio task,

// app.rs:L946:C0120
// // might panic.

// app.rs:L949:C0121
// // assets

// app.rs:L955:C0122
// // below is plain data, the drop order is insignificant here

// app.rs:L960:C0123
// // We recycle this memory across layout requests.

// app.rs:L979:C0124
// /// Origin of the shared clock that phase-locks synced repeating animations.

// app.rs:L982:C0125
// /// Whether the app was created by [`Application::new_inaccessible`]. No

// app.rs:L983:C0126
// /// accesskit APIs will be called when this flag is set.

// app.rs:L989:C0127
// // We need to ensure the leak detector drops last, after all tasks, callbacks and things have been dropped.

// app.rs:L990:C0128
// // Otherwise it may report false positives.

// app.rs:L1236:C0129
// // Quit was requested while the AppCell was borrowed, so we can't shut down synchronously.

// app.rs:L1237:C0130
// // The platform decides how to proceed.

// app.rs:L1252:C0131
// /// Captures a snapshot of all entities that currently have alive handles.

// app.rs:L1253:C0132
// ///

// app.rs:L1254:C0133
// /// The returned [`LeakDetectorSnapshot`] can later be passed to

// app.rs:L1255:C0134
// /// [`assert_no_new_leaks`](Self::assert_no_new_leaks) to verify that no

// app.rs:L1256:C0135
// /// entities created after the snapshot are still alive.

// app.rs:L1262:C0136
// /// Asserts that no entities created after `snapshot` still have alive handles.

// app.rs:L1263:C0137
// ///

// app.rs:L1264:C0138
// /// Entities that were already tracked at the time of the snapshot are ignored,

// app.rs:L1265:C0139
// /// even if they still have handles. Only *new* entities (those whose

// app.rs:L1266:C0140
// /// `EntityId` was not present in the snapshot) are considered leaks.

// app.rs:L1267:C0141
// ///

// app.rs:L1268:C0142
// /// # Panics

// app.rs:L1269:C0143
// ///

// app.rs:L1270:C0144
// /// Panics if any new entity handles exist. The panic message lists every

// app.rs:L1271:C0145
// /// leaked entity with its type name, and includes allocation-site backtraces

// app.rs:L1272:C0146
// /// when `LEAK_BACKTRACE` is set.

// app.rs:L1278:C0147
// /// Without leak detection compiled in, this records nothing.

// app.rs:L1284:C0148
// /// Without leak detection compiled in, this checks nothing. Set

// app.rs:L1285:C0149
// /// `GPUI_LEAK_DETECTION` when building to enable it.

// app.rs:L1289:C0150
// /// Quit the application gracefully.

// app.rs:L1290:C0151
// ///

// app.rs:L1291:C0152
// /// Native applications give handlers registered with [`Context::on_app_quit`]

// app.rs:L1292:C0153
// /// [`SHUTDOWN_TIMEOUT`] to complete. WebAssembly runs them asynchronously as best-effort cleanup

// app.rs:L1293:C0154
// /// because its event-loop thread cannot block.

// app.rs:L1295:C0155
// // Requested first so the final hang poll overlaps with the quit

// app.rs:L1296:C0156
// // handlers. It's awaited alongside them, within `SHUTDOWN_TIMEOUT`.

// app.rs:L1341:C0157
// /// Get the id of the current keyboard layout

// app.rs:L1346:C0158
// /// Get the current keyboard mapper.

// app.rs:L1351:C0159
// /// Invokes a handler when the current keyboard layout changes

// app.rs:L1362:C0160
// /// Invokes a handler when the text scale factor changes

// app.rs:L1373:C0161
// /// Gracefully quit the application via the platform's standard routine.

// app.rs:L1378:C0162
// /// Switches the platform between headless and windowed modes.

// app.rs:L1379:C0163
// ///

// app.rs:L1380:C0164
// /// On Linux, headless means no display server: windows opened afterwards lay out and handle

// app.rs:L1381:C0165
// /// input but draw nothing. Windowed, the platform connects to the display server the

// app.rs:L1382:C0166
// /// environment names. On macOS, the modes set the [`ActivationPolicy`]: headless is

// app.rs:L1383:C0167
// /// `Accessory` (no Dock icon or menu bar) and windowed is `Regular`. Switching to windowed

// app.rs:L1384:C0168
// /// doesn't activate the app: call [`App::activate`] for that.

// app.rs:L1385:C0169
// ///

// app.rs:L1386:C0170
// /// The returned task resolves once the switch has been applied. It fails if the platform is

// app.rs:L1387:C0171
// /// already in the requested mode (switching to another display server means going headless

// app.rs:L1388:C0172
// /// first), if the platform doesn't allow the mode or can't switch at all, if any window is

// app.rs:L1389:C0173
// /// open (a window belongs to the display server that opened it), or if the display server

// app.rs:L1390:C0174
// /// can't be reached.

// app.rs:L1400:C0175
// /// The environment of the display server the platform is connected to, or `None` while

// app.rs:L1401:C0176
// /// headless. Its activation token is always unset, since the connection has used it.

// app.rs:L1402:C0177
// ///

// app.rs:L1403:C0178
// /// Programs an app launches inherit this process's environment, which may name another

// app.rs:L1404:C0179
// /// graphical session, or none if the app started headless. Pass them this one with

// app.rs:L1405:C0180
// /// [`GraphicalEnvironment::apply_to`](crate::GraphicalEnvironment::apply_to).

// app.rs:L1406:C0181
// ///

// app.rs:L1407:C0182
// /// On macOS, the environment carries nothing, and this is `None` while the activation

// app.rs:L1408:C0183
// /// policy is `Accessory`. Always `None` on platforms that can't switch windowing modes.

// app.rs:L1413:C0184
// /// Returns the current policy for hiding the cursor in response to

// app.rs:L1414:C0185
// /// keyboard input.

// app.rs:L1419:C0186
// /// Sets the policy controlling when GPUI hides the cursor in response

// app.rs:L1420:C0187
// /// to keyboard input.

// app.rs:L1425:C0188
// /// Returns whether the cursor is currently visible according to the

// app.rs:L1426:C0189
// /// platform. This will report `false` after a keyboard input has hidden

// app.rs:L1427:C0190
// /// the cursor and the user has not yet moved the mouse to restore it.

// app.rs:L1428:C0191
// ///

// app.rs:L1429:C0192
// /// See [`App::set_cursor_hide_mode`].

// app.rs:L1434:C0193
// /// Returns whether non-essential animations (e.g. loading spinners) should

// app.rs:L1435:C0194
// /// be rendered in a static state instead of animating.

// app.rs:L1440:C0195
// /// Sets whether non-essential animations (e.g. loading spinners) should be

// app.rs:L1441:C0196
// /// rendered in a static state instead of animating.

// app.rs:L1449:C0197
// /// Schedules all windows in the application to be redrawn. This can be called

// app.rs:L1450:C0198
// /// multiple times in an update cycle and still result in a single redraw.

// app.rs:L1455:C0199
// /// Returns whether a window's last frame read this entity without drawing it as a view.

// app.rs:L1456:C0200
// /// Notifying such an entity doesn't redraw the views that read it.

// app.rs:L1457:C0201
// ///

// app.rs:L1458:C0202
// /// A window that is being updated counts as such a read. `false` covers only the views

// app.rs:L1459:C0203
// /// on the path from the entity's view node to the window root. A frame keeps one view

// app.rs:L1460:C0204
// /// node per entity, so notifying doesn't redraw other cached views that read the entity

// app.rs:L1461:C0205
// /// or draw it a second time.

// app.rs:L1495:C0206
// /// Arrange a callback to be invoked when the given entity calls `notify` on its respective context.

// app.rs:L1576:C0207
// /// Arrange for the given callback to be invoked whenever the given entity emits an event of a given type.

// app.rs:L1577:C0208
// /// The callback is provided a handle to the emitting entity and a reference to the emitted event.

// app.rs:L1629:C0209
// /// Returns handles to all open windows in the application.

// app.rs:L1630:C0210
// /// Each handle could be downcast to a handle typed for the root view of that window.

// app.rs:L1631:C0211
// /// To find all windows of a given type, you could filter on

// app.rs:L1639:C0212
// /// Returns the window handles ordered by their appearance on screen, front to back.

// app.rs:L1640:C0213
// ///

// app.rs:L1641:C0214
// /// The first window in the returned list is the active/topmost window of the application.

// app.rs:L1642:C0215
// ///

// app.rs:L1643:C0216
// /// This method returns None if the platform doesn't implement the method yet.

// app.rs:L1648:C0217
// /// Returns a handle to the window that is currently focused at the platform level, if one exists.

// app.rs:L1653:C0218
// /// Returns the display containing the window that is currently focused at the platform level.

// app.rs:L1687:C0219
// /// Opens a new window with the given option and the root view returned by the given function.

// app.rs:L1688:C0220
// /// The function is invoked with a `Window`, which can be used to interact with window-specific

// app.rs:L1689:C0221
// /// functionality.

// app.rs:L1710:C0222
// // allow a window to draw at least once before returning

// app.rs:L1711:C0223
// // this didn't cause any issues on non windows platforms as it seems we always won the race to on_request_frame

// app.rs:L1712:C0224
// // on windows we quite frequently lose the race and return a window that has never rendered, which leads to a crash

// app.rs:L1713:C0225
// // where DispatchTree::root_node_id asserts on empty nodes

// app.rs:L1729:C0226
// /// Instructs the platform to activate the application by bringing it to the foreground.

// app.rs:L1734:C0227
// /// Hide the application at the platform level.

// app.rs:L1739:C0228
// /// Hide other applications at the platform level.

// app.rs:L1744:C0229
// /// Unhide other applications at the platform level.

// app.rs:L1749:C0230
// /// Returns the list of currently active displays.

// app.rs:L1754:C0231
// /// Returns the primary display that will be used for new windows.

// app.rs:L1759:C0232
// /// Returns whether `screen_capture_sources` may work.

// app.rs:L1764:C0233
// /// Returns a list of available screen capture sources.

// app.rs:L1771:C0234
// /// Returns the display with the given ID, if one exists.

// app.rs:L1779:C0235
// /// Returns a diagnostic snapshot of app, display, and window state.

// app.rs:L1780:C0236
// ///

// app.rs:L1781:C0237
// /// This is for inspecting a running app that is misbehaving in a way that

// app.rs:L1782:C0238
// /// is hard to reproduce. The layout is not stable and varies by platform;

// app.rs:L1783:C0239
// /// do not parse it for program logic. A window that is being updated when

// app.rs:L1784:C0240
// /// this is called is listed by ID only.

// app.rs:L1839:C0241
// /// Returns the current thermal state of the system.

// app.rs:L1844:C0242
// /// Prevents idle sleep while the returned guard is held.

// app.rs:L1849:C0243
// /// Invokes a handler when the thermal state changes

// app.rs:L1860:C0244
// /// Invokes a handler when the system is about to sleep.

// app.rs:L1861:C0245
// ///

// app.rs:L1862:C0246
// /// The platform gives the process only a short time before suspending, so

// app.rs:L1863:C0247
// /// handlers should record state or cancel work rather than start it.

// app.rs:L1902:C0248
// /// The refresh interval of a connected display, as of the platform's last

// app.rs:L1903:C0249
// /// display change notification.

// app.rs:L1908:C0250
// /// Invokes a handler when a display is connected, disconnected, or its

// app.rs:L1909:C0251
// /// properties change.

// app.rs:L1920:C0252
// /// Invokes a handler when the system wakes from sleep.

// app.rs:L1931:C0253
// /// Observes mobile application lifecycle changes. Desktop platforms do not

// app.rs:L1932:C0254
// /// emit these events. On iOS these currently describe the single connected

// app.rs:L1933:C0255
// /// scene, not individual windows.

// app.rs:L1934:C0256
// ///

// app.rs:L1935:C0257
// /// Save important changes incrementally: neither disconnection nor quit is

// app.rs:L1936:C0258
// /// guaranteed before the system terminates a backgrounded application.

// app.rs:L1937:C0259
// /// Dropping the returned subscription removes the observer.

// app.rs:L1949:C0260
// /// Observes mobile memory-pressure warnings so applications can release

// app.rs:L1950:C0261
// /// expendable caches. Dropping the subscription removes the observer.

// app.rs:L1958:C0262
// /// Returns the appearance of the application's windows.

// app.rs:L1963:C0263
// /// Overrides the appearance (light/dark) applied to the app's windows, independent of

// app.rs:L1964:C0264
// /// the OS-wide setting. Pass `None` to clear the override and follow the system again.

// app.rs:L1965:C0265
// /// The current value is reported by [`App::window_appearance`].

// app.rs:L1966:C0266
// ///

// app.rs:L1967:C0267
// /// On macOS this sets the underlying `NSApplication.appearance`, which controls the

// app.rs:L1968:C0268
// /// native window chrome (the window border and titlebar) of every window. Use this

// app.rs:L1969:C0269
// /// when the app uses a dark theme while the system is in light mode (or vice versa)

// app.rs:L1970:C0270
// /// so the window edges render to match the theme. While an appearance is forced,

// app.rs:L1971:C0271
// /// windows stop tracking system light/dark changes; pass `None` to resume following

// app.rs:L1972:C0272
// /// the system. On other platforms this is a no-op.

// app.rs:L1977:C0273
// /// Returns the window button layout configuration when supported.

// app.rs:L1982:C0274
// /// Returns the factor by which text should be scaled, on top of the window's scale factor.

// app.rs:L1987:C0275
// /// Reads data from the platform clipboard.

// app.rs:L1992:C0276
// /// Reads data from the platform clipboard, resolving once the contents

// app.rs:L1993:C0277
// /// are available.

// app.rs:L1994:C0278
// ///

// app.rs:L1995:C0279
// /// Prefer this over [`App::read_from_clipboard`] in code that can await:

// app.rs:L1996:C0280
// /// on platforms where clipboard access is asynchronous and

// app.rs:L1997:C0281
// /// permission-gated (e.g. web), the synchronous read always returns

// app.rs:L1998:C0282
// /// `None` while this method performs a real read.

// app.rs:L2005:C0283
// /// Sets the text rendering mode for the application.

// app.rs:L2010:C0284
// /// Returns the current text rendering mode for the application.

// app.rs:L2015:C0285
// /// Returns the operating system's power mode, or [`PowerMode::Unknown`]

// app.rs:L2016:C0286
// /// when the platform cannot determine it.

// app.rs:L2021:C0287
// /// Writes data to the platform clipboard.

// app.rs:L2026:C0288
// /// Reads data from the primary selection buffer.

// app.rs:L2027:C0289
// /// Only available on Linux.

// app.rs:L2033:C0290
// /// Writes data to the primary selection buffer.

// app.rs:L2034:C0291
// /// Only available on Linux.

// app.rs:L2040:C0292
// /// Reads data from macOS's "Find" pasteboard.

// app.rs:L2041:C0293
// ///

// app.rs:L2042:C0294
// /// Used to share the current search string between apps.

// app.rs:L2043:C0295
// ///

// app.rs:L2044:C0296
// /// https://developer.apple.com/documentation/appkit/nspasteboard/name-swift.struct/find

// app.rs:L2050:C0297
// /// Writes data to macOS's "Find" pasteboard.

// app.rs:L2051:C0298
// ///

// app.rs:L2052:C0299
// /// Used to share the current search string between apps.

// app.rs:L2053:C0300
// ///

// app.rs:L2054:C0301
// /// https://developer.apple.com/documentation/appkit/nspasteboard/name-swift.struct/find

// app.rs:L2060:C0302
// /// Writes credentials to the platform keychain.

// app.rs:L2070:C0303
// /// Atomically writes credentials unless an item with this URL and username exists.

// app.rs:L2071:C0304
// ///

// app.rs:L2072:C0305
// /// Returns `true` if written, or `false` if the existing item was left unchanged.

// app.rs:L2073:C0306
// ///

// app.rs:L2074:C0307
// /// # Errors

// app.rs:L2075:C0308
// ///

// app.rs:L2076:C0309
// /// Returns an error if Keychain access fails or the platform lacks support.

// app.rs:L2088:C0310
// /// Reads credentials from the platform keychain.

// app.rs:L2093:C0311
// /// Deletes credentials from the platform keychain.

// app.rs:L2098:C0312
// /// Directs the platform's default browser to open the given URL.

// app.rs:L2103:C0313
// /// Registers the given URL scheme (e.g. `zed` for `zed://` urls) to be

// app.rs:L2104:C0314
// /// opened by the current app.

// app.rs:L2105:C0315
// ///

// app.rs:L2106:C0316
// /// On some platforms (e.g. macOS) you may be able to register URL schemes

// app.rs:L2107:C0317
// /// as part of app distribution, but this method exists to let you register

// app.rs:L2108:C0318
// /// schemes at runtime.

// app.rs:L2113:C0319
// /// Sets the application's process-wide identity and user-visible name.

// app.rs:L2114:C0320
// ///

// app.rs:L2115:C0321
// /// The identifier is used for platform identity mechanisms such as the

// app.rs:L2116:C0322
// /// Windows AppUserModelID. The name is used wherever the operating system

// app.rs:L2117:C0323
// /// presents the application to the user. Call this once, early in startup,

// app.rs:L2118:C0324
// /// before opening windows or posting notifications.

// app.rs:L2123:C0325
// /// Posts a notification to the operating system's notification center.

// app.rs:L2124:C0326
// ///

// app.rs:L2125:C0327
// /// Posting a notification whose [`SystemNotification::tag`] matches an

// app.rs:L2126:C0328
// /// earlier one replaces that notification where the platform supports it.

// app.rs:L2127:C0329
// /// No-op on platforms without notification support, or when delivery is

// app.rs:L2128:C0330
// /// unavailable (e.g. authorization was denied).

// app.rs:L2133:C0331
// /// Removes the delivered or pending notification with this tag.

// app.rs:L2134:C0332
// ///

// app.rs:L2135:C0333
// /// Best-effort: some platforms cannot retract a notification once shown,

// app.rs:L2136:C0334
// /// in which case it ages out of the notification center on its own.

// app.rs:L2137:C0335
// /// The task completes after the platform calls return, not after any

// app.rs:L2138:C0336
// /// asynchronous work inside the operating system. Dropping it does not

// app.rs:L2139:C0337
// /// cancel dismissal.

// app.rs:L2144:C0338
// /// Registers the handler invoked when the user activates a system

// app.rs:L2145:C0339
// /// notification, either by clicking its body or one of its action

// app.rs:L2146:C0340
// /// buttons. Subsequent registrations replace the handler.

// app.rs:L2160:C0341
// /// Returns the full pathname of the current app bundle.

// app.rs:L2161:C0342
// ///

// app.rs:L2162:C0343
// /// Returns an error if the app is not being run from a bundle.

// app.rs:L2167:C0344
// /// On Linux, returns the name of the compositor in use.

// app.rs:L2168:C0345
// ///

// app.rs:L2169:C0346
// /// Returns an empty string on other platforms.

// app.rs:L2174:C0347
// /// Returns the host OS and application target reported by the backend.

// app.rs:L2179:C0348
// /// Returns the file URL of the executable with the specified name in the application bundle

// app.rs:L2184:C0349
// /// Displays a platform modal for selecting paths.

// app.rs:L2185:C0350
// ///

// app.rs:L2186:C0351
// /// When one or more paths are selected, they'll be relayed asynchronously via the returned oneshot channel.

// app.rs:L2187:C0352
// /// If cancelled, a `None` will be relayed instead.

// app.rs:L2188:C0353
// /// May return an error on Linux if the file picker couldn't be opened.

// app.rs:L2196:C0354
// /// Displays a platform modal for selecting a new path where a file can be saved.

// app.rs:L2197:C0355
// ///

// app.rs:L2198:C0356
// /// The provided directory will be used to set the initial location.

// app.rs:L2199:C0357
// /// When a path is selected, it is relayed asynchronously via the returned oneshot channel.

// app.rs:L2200:C0358
// /// If cancelled, a `None` will be relayed instead.

// app.rs:L2201:C0359
// /// May return an error on Linux if the file picker couldn't be opened.

// app.rs:L2210:C0360
// /// Reveals the specified path at the platform level, such as in Finder on macOS.

// app.rs:L2215:C0361
// /// Opens the specified path with the system's default application.

// app.rs:L2220:C0362
// /// Returns whether the user has configured scrollbars to auto-hide at the platform level.

// app.rs:L2225:C0363
// /// Restarts the application.

// app.rs:L2236:C0364
// /// Sets the path to use when restarting the application.

// app.rs:L2241:C0365
// /// Returns the HTTP client for the application.

// app.rs:L2246:C0366
// /// Sets the HTTP client for the application.

// app.rs:L2251:C0367
// /// Configures when the application should automatically quit.

// app.rs:L2252:C0368
// /// By default, [`QuitMode::Default`] is used.

// app.rs:L2257:C0369
// /// Sets whether the application participates in the system's foreground UI.

// app.rs:L2258:C0370
// ///

// app.rs:L2259:C0371
// /// Only has an effect on macOS, where [`Self::request_windowing`] normally sets it. Use this

// app.rs:L2260:C0372
// /// for an accessory app that shows windows, such as a menu bar utility. It overrides the

// app.rs:L2261:C0373
// /// policy until the next [`Self::request_windowing`], and the app counts as headless while

// app.rs:L2262:C0374
// /// `Accessory`. After switching to [`ActivationPolicy::Regular`], activate the app yourself

// app.rs:L2263:C0375
// /// with [`Self::activate`]; otherwise its menu bar may not appear until the app is

// app.rs:L2264:C0376
// /// reactivated.

// app.rs:L2269:C0377
// /// Returns the SVG renderer used by the application.

// app.rs:L2292:C0378
// /// Called at the end of [`App::update`] to complete any side effects

// app.rs:L2293:C0379
// /// such as notifying observers, emitting events, etc. Effects can themselves

// app.rs:L2294:C0380
// /// cause effects, so we continue looping until all effects are processed.

// app.rs:L2364:C0381
// /// Repeatedly called during `flush_effects` to release any entities whose

// app.rs:L2365:C0382
// /// reference count has become zero. We invoke any release observers before dropping

// app.rs:L2366:C0383
// /// each entity.

// app.rs:L2386:C0384
// /// Repeatedly called during `flush_effects` to handle a focused handle being dropped.

// app.rs:L2466:C0385
// // Seed the entity's current window from its creation context so

// app.rs:L2467:C0386
// // `with_window` resolves correctly before the entity has ever been

// app.rs:L2468:C0387
// // rendered.

// app.rs:L2487:C0388
// /// Run `f` against the entity's *current* window — the most recently

// app.rs:L2488:C0389
// /// rendered window that referenced the entity, or its creation window if

// app.rs:L2489:C0390
// /// it has yet to be rendered. Returns `None` if the entity has no

// app.rs:L2490:C0391
// /// current window, or if that window has been closed, or if it is

// app.rs:L2491:C0392
// /// already on the update stack.

// app.rs:L2527:C0393
// /// Creates an `AsyncApp`, which can be cloned and has a static lifetime

// app.rs:L2528:C0394
// /// so it can be held across `await` points.

// app.rs:L2537:C0395
// /// Obtains a reference to the executor, which can be used to spawn futures.

// app.rs:L2542:C0396
// /// Whether this app runs on the deterministic test scheduler. See

// app.rs:L2543:C0397
// /// [`BackgroundExecutor::is_test`].

// app.rs:L2548:C0398
// /// Obtains a reference to the executor, which can be used to spawn futures.

// app.rs:L2556:C0399
// /// Returns the foreground work journal for this app's foreground thread.

// app.rs:L2557:C0400
// /// Apps constructed on the same thread share the stream.

// app.rs:L2563:C0401
// /// Starts detecting foreground hangs on a dedicated thread.

// app.rs:L2564:C0402
// ///

// app.rs:L2565:C0403
// /// Nothing is spawned unless the app calls this. The thread polls a

// app.rs:L2566:C0404
// /// detector over this app's foreground journal every `config.interval`

// app.rs:L2567:C0405
// /// and passes each poll's incidents, including empty polls, to `on_poll`

// app.rs:L2568:C0406
// /// on that thread. When the app quits, a final poll with

// app.rs:L2569:C0407
// /// [`HangMonitorPollReason::Flush`] runs during shutdown, concurrently

// app.rs:L2570:C0408
// /// with quit handlers and within [`SHUTDOWN_TIMEOUT`], so `on_poll` can

// app.rs:L2571:C0409
// /// deliver batched results.

// app.rs:L2572:C0410
// ///

// app.rs:L2573:C0411
// /// # Errors

// app.rs:L2574:C0412
// ///

// app.rs:L2575:C0413
// /// Fails if the monitor was already started or its thread can't be

// app.rs:L2576:C0414
// /// spawned.

// app.rs:L2577:C0415
// ///

// app.rs:L2578:C0416
// /// [`HangMonitorPollReason::Flush`]: crate::profiler::hang::HangMonitorPollReason::Flush

// app.rs:L2602:C0417
// /// Spawns the future returned by the given function on the main thread. The closure will be invoked

// app.rs:L2603:C0418
// /// with [AsyncApp], which allows the application state to be accessed across await points.

// app.rs:L2617:C0419
// /// Spawns the future returned by the given function on the main thread with

// app.rs:L2618:C0420
// /// the given priority. The closure will be invoked with [AsyncApp], which

// app.rs:L2619:C0421
// /// allows the application state to be accessed across await points.

// app.rs:L2635:C0422
// /// Schedules the given function to be run at the end of the current effect cycle, allowing entities

// app.rs:L2636:C0423
// /// that are currently on the stack to be returned to the app.

// app.rs:L2643:C0424
// /// Accessor for the application's asset source, which is provided when constructing the `App`.

// app.rs:L2648:C0425
// /// Accessor for the text system.

// app.rs:L2653:C0426
// /// Invokes a callback with grapheme clusters that exhausted font fallback.

// app.rs:L2654:C0427
// ///

// app.rs:L2655:C0428
// /// Registering a callback replaces the previous callback and enables missing-glyph

// app.rs:L2656:C0429
// /// detection. The callback runs on the foreground executor after shaping has

// app.rs:L2657:C0430
// /// released its internal locks. Dropping its subscription disables detection until

// app.rs:L2658:C0431
// /// another callback is registered.

// app.rs:L2659:C0432
// ///

// app.rs:L2660:C0433
// /// Reports are queued without blocking shaping, then deduplicated before delivery.

// app.rs:L2661:C0434
// /// The bounded queue can drop reports on overflow. Dropped reports may be reported

// app.rs:L2662:C0435
// /// again when the text is reshaped; no retry is scheduled automatically.

// app.rs:L2689:C0436
// /// Check whether a global of the given type has been assigned.

// app.rs:L2694:C0437
// /// Access the global of the given type. Panics if a global for that type has not been assigned.

// app.rs:L2703:C0438
// /// Access the global of the given type if a value has been assigned.

// app.rs:L2710:C0439
// /// Access the global of the given type mutably. Panics if a global for that type has not been assigned.

// app.rs:L2721:C0440
// /// Access the global of the given type mutably. A default value is assigned if a global of this type has not

// app.rs:L2722:C0441
// /// yet been assigned.

// app.rs:L2733:C0442
// /// Sets the value of the global of the given type.

// app.rs:L2740:C0443
// /// Clear all stored globals. Does not notify global observers.

// app.rs:L2746:C0444
// /// Remove the global of the given type from the app context. Does not notify global observers.

// app.rs:L2758:C0445
// /// Register a callback to be invoked when a global of the given type is updated.

// app.rs:L2774:C0446
// /// Move the global of the given type to the stack.

// app.rs:L2785:C0447
// /// Restore the global of the given type after it is moved to the stack.

// app.rs:L2801:C0448
// /// Arrange for the given function to be invoked whenever a view of the specified type is created.

// app.rs:L2802:C0449
// /// The function will be passed a mutable reference to the view along with an appropriate context.

// app.rs:L2822:C0450
// /// Observe the release of a entity. The callback is invoked after the entity

// app.rs:L2823:C0451
// /// has no more strong references but before it has been dropped.

// app.rs:L2841:C0452
// /// Observe the release of a entity. The callback is invoked after the entity

// app.rs:L2842:C0453
// /// has no more strong references but before it has been dropped.

// app.rs:L2858:C0454
// /// Register a callback to be invoked after a keystroke is resolved in any window,

// app.rs:L2859:C0455
// /// including the action that handled it, if any. Keystrokes consumed by an

// app.rs:L2860:C0456
// /// interceptor or raw keyboard event handler are not observed.

// app.rs:L2861:C0457
// /// Standalone modifiers are observed on release.

// app.rs:L2873:C0458
// /// Register a callback to be invoked when a keystroke is received by the application

// app.rs:L2874:C0459
// /// in any window. Note that this fires _before_ all other action and event mechanisms have resolved

// app.rs:L2875:C0460
// /// unlike [`App::observe_keystrokes`] which fires after. This means that `cx.stop_propagation` calls

// app.rs:L2876:C0461
// /// within interceptors will prevent action dispatch

// app.rs:L2888:C0462
// /// Register key bindings.

// app.rs:L2894:C0463
// /// Clear all key bindings in the app.

// app.rs:L2900:C0464
// /// Get all key bindings in the app.

// app.rs:L2905:C0465
// /// Register a global handler for actions invoked via the keyboard. These handlers are run at

// app.rs:L2906:C0466
// /// the end of the bubble phase for actions, and so will only be invoked if there are no other

// app.rs:L2907:C0467
// /// handlers or if they called `cx.propagate()`.

// app.rs:L2924:C0468
// /// Event handlers propagate events by default. Call this method to stop dispatching to

// app.rs:L2925:C0469
// /// event handlers with a lower z-index (mouse) or higher in the tree (keyboard). This is

// app.rs:L2926:C0470
// /// the opposite of [`Self::propagate`]. It's also possible to cancel a call to [`Self::propagate`] by

// app.rs:L2927:C0471
// /// calling this method before effects are flushed.

// app.rs:L2932:C0472
// /// Action handlers stop propagation by default during the bubble phase of action dispatch

// app.rs:L2933:C0473
// /// dispatching to action handlers higher in the element tree. This is the opposite of

// app.rs:L2934:C0474
// /// [`Self::stop_propagation`]. It's also possible to cancel a call to [`Self::stop_propagation`] by calling

// app.rs:L2935:C0475
// /// this method before effects are flushed.

// app.rs:L2940:C0476
// /// Build an action from some arbitrary data, typically a keymap entry.

// app.rs:L2949:C0477
// /// Get all action names that have been registered. Note that registration only allows for

// app.rs:L2950:C0478
// /// actions to be built dynamically, and is unrelated to binding actions in the element tree.

// app.rs:L2955:C0479
// /// Returns key bindings that invoke the given action on the currently focused element, without

// app.rs:L2956:C0480
// /// checking context. Bindings are returned in the order they were added. For display, the last

// app.rs:L2957:C0481
// /// binding should take precedence.

// app.rs:L2962:C0482
// /// Get all non-internal actions that have been registered, along with their schemas.

// app.rs:L2970:C0483
// /// Get the schema for a specific action by name.

// app.rs:L2971:C0484
// /// Returns `None` if the action is not found.

// app.rs:L2972:C0485
// /// Returns `Some(None)` if the action exists but has no schema.

// app.rs:L2973:C0486
// /// Returns `Some(Some(schema))` if the action exists and has a schema.

// app.rs:L2982:C0487
// /// Get a map from a deprecated action name to the canonical name.

// app.rs:L2987:C0488
// /// Get a map from an action name to the deprecation messages.

// app.rs:L2992:C0489
// /// Get a map from an action name to the documentation.

// app.rs:L2997:C0490
// /// Register a callback to be invoked when the application is about to quit.

// app.rs:L2998:C0491
// /// It is not possible to cancel the quit event at this point.

// app.rs:L3012:C0492
// /// Register a callback to be invoked when the application is about to restart.

// app.rs:L3013:C0493
// ///

// app.rs:L3014:C0494
// /// These callbacks are called before any `on_app_quit` callbacks.

// app.rs:L3022:C0495
// /// Register a callback to be invoked when a window is closed

// app.rs:L3023:C0496
// /// The window is no longer accessible at the point this callback is invoked.

// app.rs:L3041:C0497
// /// Checks if the given action is bound in the current context, as defined by the app's current focus,

// app.rs:L3042:C0498
// /// the bindings in the element tree, and any global action listeners.

// app.rs:L3058:C0499
// /// Sets the menu bar for this application. This will replace any existing menu bar.

// app.rs:L3064:C0500
// /// Gets the menu bar for this application.

// app.rs:L3069:C0501
// /// Sets the right click menu for the app icon in the dock

// app.rs:L3074:C0502
// /// Performs the action associated with the given dock menu item, only used on Windows for now.

// app.rs:L3079:C0503
// /// Adds given path to the bottom of the list of recent paths for the application.

// app.rs:L3080:C0504
// /// The list is usually shown on the application icon's context menu in the dock,

// app.rs:L3081:C0505
// /// and allows to open the recent files via that context menu.

// app.rs:L3082:C0506
// /// If the path is already in the list, it will be moved to the bottom of the list.

// app.rs:L3087:C0507
// /// Updates the jump list with the updated list of recent paths for the application, only used on Windows for now.

// app.rs:L3088:C0508
// /// Note that this also sets the dock menu on Windows.

// app.rs:L3097:C0509
// /// Dispatch an action to the currently active window or global action handler

// app.rs:L3098:C0510
// /// See [`crate::Action`] for more information on how actions work

// app.rs:L3158:C0511
// /// Is there currently something being dragged?

// app.rs:L3163:C0512
// /// Gets the cursor style of the currently active drag operation.

// app.rs:L3168:C0513
// /// Stops active drag and clears any related effects.

// app.rs:L3242:C0514
// /// Sets the cursor style for the currently active drag operation.

// app.rs:L3257:C0515
// /// Set the prompt renderer for GPUI. This will replace the default or platform specific

// app.rs:L3258:C0516
// /// prompts with this custom implementation.

// app.rs:L3275:C0517
// /// Reset the prompt builder to the default implementation.

// app.rs:L3280:C0518
// /// Remove an asset from GPUI's cache

// app.rs:L3286:C0519
// /// Check whether an asset is present in GPUI's cache (loading or loaded),

// app.rs:L3287:C0520
// /// without fetching it.

// app.rs:L3294:C0521
// /// Starts loading an uncached asset and returns its result once available.

// app.rs:L3295:C0522
// ///

// app.rs:L3296:C0523
// /// Pending loads and completed results are cached until [`Self::remove_asset`].

// app.rs:L3297:C0524
// /// This method does not subscribe a view to completion notifications.

// app.rs:L3315:C0525
// /// Obtain a new [`FocusHandle`], which allows you to track and manipulate the keyboard focus

// app.rs:L3316:C0526
// /// for elements rendered within this window.

// app.rs:L3322:C0527
// /// Tell GPUI that an entity has changed and observers of it should be notified.

// app.rs:L3330:C0528
// // `window_invalidators_by_entity` is monotonic, so an entry alone

// app.rs:L3331:C0529
// // doesn't mean the window is currently rendering the entity. Filter

// app.rs:L3332:C0530
// // through `tracked_entities` to keep invalidation tight to windows

// app.rs:L3333:C0531
// // that actually display this entity right now.

// app.rs:L3359:C0532
// /// Returns the name for this [`App`].

// app.rs:L3365:C0533
// /// Returns `true` if the platform file picker supports selecting a mix of files and directories.

// app.rs:L3370:C0534
// /// Removes an image from the sprite atlas on all windows.

// app.rs:L3371:C0535
// ///

// app.rs:L3372:C0536
// /// If the current window is being updated, it will be removed from `App.windows`, you can use `current_window` to specify the current window.

// app.rs:L3373:C0537
// /// This is a no-op if the image is not in the sprite atlas.

// app.rs:L3375:C0538
// // remove the texture from all other windows

// app.rs:L3380:C0539
// // remove the texture from the current window

// app.rs:L3386:C0540
// /// Sets the renderer for the inspector.

// app.rs:L3392:C0541
// /// Registers a renderer specific to an inspector state.

// app.rs:L3403:C0542
// /// Initializes gpui's default colors for the application.

// app.rs:L3404:C0543
// ///

// app.rs:L3405:C0544
// /// These colors can be accessed through `cx.default_colors()`.

// app.rs:L3500:C0545
// /// Builds an entity that is owned by the application.

// app.rs:L3501:C0546
// ///

// app.rs:L3502:C0547
// /// The given function will be invoked with a [`Context`] and must return an object representing the entity. An

// app.rs:L3503:C0548
// /// [`Entity`] handle will be returned, which can be used to access the entity in a context.

// app.rs:L3536:C0549
// /// Updates the entity referenced by the given handle. The function is passed a mutable reference to the

// app.rs:L3537:C0550
// /// entity along with a `Context` for the entity.

// app.rs:L3626:C0551
// /// These effects are processed at the end of each application update cycle.

// app.rs:L3665:C0552
// /// Wraps a global variable value during `update_global` while the value has been moved to the stack.

// app.rs:L3694:C0553
// /// Contains state associated with an active drag operation, started by dragging an element

// app.rs:L3695:C0554
// /// within the window or by dragging into the app from the underlying platform.

// app.rs:L3697:C0555
// /// The view used to render this drag

// app.rs:L3700:C0556
// /// The value of the dragged item, to be dropped

// app.rs:L3703:C0557
// /// This is used to render the dragged item in the same place

// app.rs:L3704:C0558
// /// on the original element that the drag was initiated

// app.rs:L3707:C0559
// /// The cursor style to use while dragging

// app.rs:L3710:C0560
// /// Resolves the payload to offer the platform if the drag leaves the window.

// app.rs:L3711:C0561
// /// Invoked at most once per drag gesture, at promotion time.

// app.rs:L3715:C0562
// /// Lazily resolves the payload handed to the platform when an internal drag is

// app.rs:L3716:C0563
// /// promoted to a native drag session.

// app.rs:L3720:C0564
// /// Contains state associated with a tooltip. You'll only need this struct if you're implementing

// app.rs:L3721:C0565
// /// tooltip behavior on a custom element. Otherwise, use [Div::tooltip](crate::Interactivity::tooltip).

// app.rs:L3724:C0566
// /// The view used to display the tooltip

// app.rs:L3727:C0567
// /// The absolute position of the mouse when the tooltip was deployed.

// app.rs:L3730:C0568
// /// Given the bounds of the tooltip, checks whether the tooltip should still be visible and

// app.rs:L3731:C0569
// /// updates its state accordingly. This is needed atop the hovered element's mouse move handler

// app.rs:L3732:C0570
// /// to handle the case where the element is not painted (e.g. via use of `visible_on_hover`).

// app.rs:L3736:C0571
// /// Whether a keystroke should prefer character input or key bindings.

// app.rs:L3739:C0572
// /// Prefer typing text over triggering key bindings.

// app.rs:L3741:C0573
// /// Dispatch key bindings normally, if any match.

// app.rs:L3745:C0574
// /// A keystroke event, and potentially the associated action

// app.rs:L3748:C0575
// /// The keystroke that occurred

// app.rs:L3751:C0576
// /// Whether this keystroke should prefer character input or key bindings.

// app.rs:L3752:C0577
// /// This is [`InputPreference::CharacterInput`] when the platform prefers text for the key

// app.rs:L3753:C0578
// /// (e.g. AltGr on Windows) and the focused input accepts text. Interceptors still receive

// app.rs:L3754:C0579
// /// these keystrokes and can consume them.

// app.rs:L3755:C0580
// ///

// app.rs:L3756:C0581
// /// If the keystroke is part of a multi-stroke binding, it still waits as pending input

// app.rs:L3757:C0582
// /// even when this is [`InputPreference::CharacterInput`].

// app.rs:L3760:C0583
// /// The action that was resolved for the keystroke, if any

// app.rs:L3763:C0584
// /// The context stack at the time

// app.rs:L3792:C0585
// /// A mutable reference to an entity owned by GPUI
