// SPDX-License-Identifier: Apache-2.0
// Exact production comment ledger for the pinned GPUI macOS window source.
module macoswindow

// window.rs:L89:C0001
// // WindowLevel const value ref: https://docs.rs/core-graphics2/0.4.1/src/core_graphics2/window_level.rs.html

// window.rs:L254:C0002
// // Suppress beep on keystrokes with modifier keys.

// window.rs:L313:C0003
// // NSKeyedArchiverDelegate callback that skips objects which don't adopt `NSSecureCoding`

// window.rs:L314:C0004
// // (the window itself and its NSView hierarchy), so encoding the window's restorable state

// window.rs:L315:C0005
// // succeeds. AppKit still encodes the window frame and its persistent window-management

// window.rs:L316:C0006
// // identifier, which is what the Space restoration on relaunch keys off.

// window.rs:L323:C0007
// // SAFETY: `object` is whatever AppKit hands the delegate during archiving; we only send it

// window.rs:L324:C0008
// // `isKindOfClass:` with valid class arguments, which is safe for any Objective-C object.

// window.rs:L339:C0009
// // Override of the private `_windowRestorationOptions` on our NSKeyedUnarchiver subclass.

// window.rs:L340:C0010
// // Returning a default-initialized `NSWindowRestorationOptions` tells AppKit to restore the

// window.rs:L341:C0011
// // window to its original Space. This is the macOS 15+ path (FB15644170: the

// window.rs:L342:C0012
// // `NSWindowRestoresWorkspaceAtLaunch` user default no longer works there).

// window.rs:L354:C0013
// // SAFETY: we look the class up by name and only send it `alloc`/`init`/`autorelease`, all of

// window.rs:L355:C0014
// // which have the standard `-> id` signature. Returning `nil` when the class is absent is valid.

// window.rs:L371:C0015
// // macOS screen coordinates are relative to bottom left

// window.rs:L376:C0016
// /// Stores the cursor style on the active GPUI window and invalidates its cursor rects.

// window.rs:L377:C0017
// ///

// window.rs:L378:C0018
// /// # Safety

// window.rs:L379:C0019
// ///

// window.rs:L380:C0020
// /// This function is not thread safe. Callers must ensure this is called on the AppKit main

// window.rs:L381:C0021
// /// thread because it reads the active AppKit window and updates GPUI window state associated

// window.rs:L382:C0022
// /// with Objective-C objects.

// window.rs:L384:C0023
// // SAFETY: The caller guarantees AppKit main-thread access. `is_gpui_window` ensures the

// window.rs:L385:C0024
// // window has our WINDOW_STATE_IVAR before reading it.

// window.rs:L561:C0025
// // `NSApplicationPresentationOptions` bits (see `NSApplication.PresentationOptions`).

// window.rs:L565:C0026
// // State captured when entering simple (borderless) fullscreen, used to restore

// window.rs:L566:C0027
// // the window on exit.

// window.rs:L641:C0028
// // Changing the style mask makes AppKit resign the window's key status and

// window.rs:L642:C0029
// // first responder, so keyboard input stops reaching the editor. Re-make the

// window.rs:L643:C0030
// // window key and restore the GPUI view as first responder.

// window.rs:L649:C0031
// /// What paces a window's frames. The choice depends only on the OS version,

// window.rs:L650:C0032
// /// so it is made once per window.

// window.rs:L652:C0033
// /// macOS 14+: the view's `CADisplayLink`.

// window.rs:L654:C0034
// /// Earlier systems: the shared `CVDisplayLink` registry, joined on first start.

// window.rs:L674:C0035
// // `None` until a callback is registered, so notifications during

// window.rs:L675:C0036
// // construction are not queued for delivery to a callback registered later.

// window.rs:L696:C0037
// // Whether the next left-mouse click is also the focusing click.

// window.rs:L698:C0038
// // When true, the whole content view is reported as app-owned titlebar content via

// window.rs:L699:C0039
// // `_opaqueRectForWindowMoveWhenInTitlebar`, so AppKit does not drag the window from

// window.rs:L700:C0040
// // the titlebar or delay titlebar clicks (a delay first observed on macOS 27). Such

// window.rs:L701:C0041
// // windows draw their own titlebar and move the window via `start_window_move`.

// window.rs:L714:C0042
// // The parent window if this window is a sheet (Dialog kind)

// window.rs:L737:C0043
// // AppKit can recreate standard buttons, so fetch the live views for each layout pass.

// window.rs:L837:C0044
// // SAFETY: `MacWindow::open` initializes this pointer with an `NSWindow` or `NSPanel` instance.

// window.rs:L838:C0045
// // Both types can be borrowed as `NSWindow`.

// window.rs:L852:C0046
// // SAFETY: `close_button` comes from AppKit's `standardWindowButton(_:)`.

// window.rs:L853:C0047
// // Although `superview` is unsafe, objc2 returns each result as `Retained<NSView>`.

// window.rs:L898:C0048
// // AppKit can temporarily report no screen while displays are being reconfigured.

// window.rs:L939:C0049
// // If the window is in native fullscreen, simple fullscreen would conflict

// window.rs:L940:C0050
// // with AppKit's own fullscreen handling, so ignore the request.

// window.rs:L969:C0051
// // Flip the y coordinate to be top-left origin

// window.rs:L1011:C0052
// /// The view link's frame waker, kept outside the lock so waking never

// window.rs:L1012:C0053
// /// waits on it. `None` when a `CVDisplayLink` paces frames.

// window.rs:L1073:C0054
// // `AnchoredPopup` is rejected in `MacPlatform::open_window`, grouped here only

// window.rs:L1074:C0055
// // for exhaustiveness.

// window.rs:L1157:C0056
// // `native_view` is a live `GPUIView` (`NSView` subclass), and

// window.rs:L1158:C0057
// // `DisplayLink` supplies a target implementing `selector`.

// window.rs:L1274:C0058
// // From winit crate: On Mojave, views automatically become layer-backed shortly after

// window.rs:L1275:C0059
// // being added to a native_window. Changing the layer-backedness of a view breaks the

// window.rs:L1276:C0060
// // association between the view and its associated OpenGL context. To work around this,

// window.rs:L1277:C0061
// // on we explicitly make the view layer-backed up front so that AppKit doesn't do it

// window.rs:L1278:C0062
// // itself and break the association with its context.

// window.rs:L1293:C0063
// // SAFETY: This is the live GPUIView (an NSView subclass) added to the

// window.rs:L1294:C0064
// // content view above, and window creation runs on the main thread.

// window.rs:L1300:C0065
// // Let the window float keep above normal windows.

// window.rs:L1316:C0066
// // `AnchoredPopup` is rejected in `MacPlatform::open_window`, grouped here only

// window.rs:L1317:C0067
// // for exhaustiveness.

// window.rs:L1367:C0068
// // Ensure the window is visible immediately after adding the tab, since the tab bar is updated with a new entry at this point.

// window.rs:L1368:C0069
// // Note: Calling orderFront here can break fullscreen mode (makes fullscreen windows exit fullscreen), so only do this if the main window is not fullscreen.

// window.rs:L1384:C0070
// // Set the initial position of the window to the specified origin.

// window.rs:L1385:C0071
// // Although we already specified the position using `initWithContentRect_styleMask_backing_defer_screen_`,

// window.rs:L1386:C0072
// // the window position might be incorrect if the main screen (the screen that contains the window that has focus)

// window.rs:L1387:C0073
// //  is different from the primary screen.

// window.rs:L1466:C0074
// // `accesskit_macos::SubclassingAdapter::for_window` strong-retains the

// window.rs:L1467:C0075
// // window's content view, and that content view keeps the `GPUIView` it

// window.rs:L1468:C0076
// // hosts alive. Together with the `Rc<Mutex<MacWindowState>>` parked in

// window.rs:L1469:C0077
// // both views' `windowState` ivar, that forms

// window.rs:L1470:C0078
// // `MacWindowState -> adapter -> content view -> GPUIView -> MacWindowState`,

// window.rs:L1471:C0079
// // a cycle the delegate/`frame_source` teardown below cannot break. Drop

// window.rs:L1472:C0080
// // the adapter here so the native view, its `CAMetalLayer` and the

// window.rs:L1473:C0081
// // renderer's command queue are actually released with the window.

// window.rs:L1486:C0082
// // A delivery task queued by `report_visibility` may still run after the

// window.rs:L1487:C0083
// // GPUI window is gone; without a callback it has nothing to notify.

// window.rs:L1503:C0084
// /// Calls `f` if the window is not closed.

// window.rs:L1504:C0085
// ///

// window.rs:L1505:C0086
// /// This should be used when spawning foreground tasks interacting with the

// window.rs:L1506:C0087
// /// window, as some messages will end hard faulting if dispatched to no longer

// window.rs:L1507:C0088
// /// valid window handles.

// window.rs:L1615:C0089
// // SAFETY: `native_window` is a live `NSWindow` retained by this window's state, and the

// window.rs:L1616:C0090
// // selectors below are AppKit/Foundation methods sent with their documented signatures. The

// window.rs:L1617:C0091
// // archived bytes are copied into an owned `Vec` before the objects we allocated are

// window.rs:L1618:C0092
// // released, so no pointer into Objective-C memory escapes this block.

// window.rs:L1631:C0093
// // The archiver holds a weak reference to its delegate; clear it before the delegate

// window.rs:L1632:C0094
// // is released below.

// window.rs:L1660:C0095
// // SAFETY: `native_window` is a live `NSWindow` retained by this window's state. The NSData,

// window.rs:L1661:C0096
// // NSKeyedUnarchiver and `restoreStateWithCoder:` selectors are sent with their documented

// window.rs:L1662:C0097
// // signatures, and the `NSData` only borrows `state` for the duration of this synchronous

// window.rs:L1663:C0098
// // call (it is consumed before `state` could be freed).

// window.rs:L1678:C0099
// // On macOS < 15 the `NSWindowRestoresWorkspaceAtLaunch` user default controls whether

// window.rs:L1679:C0100
// // the window is restored to its original Space. On macOS 15+ that default is broken

// window.rs:L1680:C0101
// // (FB15644170), and the `_windowRestorationOptions` override on our unarchiver subclass

// window.rs:L1681:C0102
// // handles it instead.

// window.rs:L1787:C0103
// // NSAlert's first button keeps Return and Cancel keeps Escape, but the keyboard

// window.rs:L1788:C0104
// // focus (and therefore Space) defaults to Cancel, leaving the middle button of

// window.rs:L1789:C0105
// // prompts like "Save / Don't Save / Cancel" unreachable from the keyboard. Move

// window.rs:L1790:C0106
// // the initial focus onto the last non-cancel, non-default button instead.

// window.rs:L1903:C0107
// // is_hovered is unused on macOS. See Window::is_window_hovered.

// window.rs:L1944:C0108
// // Not using `+[NSColor clearColor]` to avoid broken shadow.

// window.rs:L1988:C0109
// // Changing the document edited state resets the traffic light position,

// window.rs:L1989:C0110
// // so we have to move it again.

// window.rs:L2000:C0111
// // Changing the document path state resets the traffic light position,

// window.rs:L2001:C0112
// // so we have to move it again.

// window.rs:L2212:C0113
// // SAFETY: The caller guarantees `view` is a live `NSView` with no superview, and

// window.rs:L2213:C0114
// // platform windows are only used on the main thread.

// window.rs:L2236:C0115
// // GPUI calls this without waking the frame waker when a window only needs

// window.rs:L2237:C0116
// // a present, so a paused view link must resume here too.

// window.rs:L2365:C0117
// // "Do Nothing" selected, so do no action

// window.rs:L2379:C0118
// // Unlike `zoom:`, AppKit's private Fill action honors the system's

// window.rs:L2380:C0119
// // "Tiled windows have margins" setting.

// window.rs:L2441:C0120
// // SAFETY: This method runs on the AppKit/foreground path during drag initiation. The

// window.rs:L2442:C0121
// // native view/window are retained by MacWindowState, copied out under a short lock above,

// window.rs:L2443:C0122
// // and all pointers passed to Objective-C remain valid for their respective calls.

// window.rs:L2449:C0123
// // AppKit keeps this frame's distance from the event's location as the drag image's

// window.rs:L2450:C0124
// // offset from the cursor, so it has to stay anchored on `event`.

// window.rs:L2458:C0125
// // Preserve non-UTF-8 paths

// window.rs:L2477:C0126
// // Resolve drag images lazily via `imageComponentsProvider` (Apple's

// window.rs:L2478:C0127
// // recommendation for large item counts), and by file *type* rather than

// window.rs:L2479:C0128
// // `iconForFile:`, which can synchronously hit LaunchServices, network

// window.rs:L2480:C0129
// // mounts, or iCloud for every selected path and beachball drag startup.

// window.rs:L2503:C0130
// // Component frames are relative to the item's dragging frame.

// window.rs:L2581:C0131
// // macOS handles window bounds tracking automatically via NSAccessibility.

// window.rs:L2605:C0132
// // SAFETY: The AppKitWindowHandle is a wrapper around a pointer to an NSView

// window.rs:L2629:C0133
// // We are not certain what triggers this, but it seems that sometimes

// window.rs:L2630:C0134
// // this method would return 0 (https://github.com/zed-industries/zed/issues/6412)

// window.rs:L2631:C0135
// // It seems most likely that this would happen if the window has no screen

// window.rs:L2632:C0136
// // (if it is off-screen), though we'd expect to see viewDidChangeBackingProperties before

// window.rs:L2633:C0137
// // it was rendered for real.

// window.rs:L2634:C0138
// // Regardless, attempt to avoid the issue here.

// window.rs:L2638:C0139
// /// Returns whether `window` is one of GPUI's managed windows.

// window.rs:L2690:C0140
// /// Returns the window state, or `None` before it is set or after it is dropped.

// window.rs:L2691:C0141
// ///

// window.rs:L2692:C0142
// /// AppKit can call methods it defines on a window, unlike the delegate methods

// window.rs:L2693:C0143
// /// GPUI adds, while the window is still being initialized or deallocated.

// window.rs:L2718:C0144
// // Cleared so that anything the superclass calls while deallocating sees no state.

// window.rs:L2747:C0145
// // Track even when another application is active so visible

// window.rs:L2748:C0146
// // windows can respond to hover without being focused.

// window.rs:L2752:C0147
// // SAFETY: NSView provides the tracking-event callbacks, and the owner is

// window.rs:L2753:C0148
// // the same view that retains the tracking area. No user info is supplied.

// window.rs:L2766:C0149
// /// # Safety

// window.rs:L2767:C0150
// ///

// window.rs:L2768:C0151
// /// Must be called on the AppKit main thread.

// window.rs:L2770:C0152
// // SAFETY: Each selector is an `NSCursor` class method returning a cursor.

// window.rs:L2788:C0153
// // Undocumented, private class methods:

// window.rs:L2789:C0154
// // https://stackoverflow.com/questions/27242353/cocoa-predefined-resize-mouse-cursor

// window.rs:L2811:C0155
// // SAFETY: AppKit invokes cursor-rect updates on the main thread for GPUIView instances,

// window.rs:L2812:C0156
// // whose WINDOW_STATE_IVAR is initialized when the view is created. The cursor registered

// window.rs:L2813:C0157
// // below is a valid NSCursor.

// window.rs:L2842:C0158
// // A handled key equivalent never reaches `keyDown:`, so draw for it here.

// window.rs:L2858:C0159
// // Things to test if you're modifying this method:

// window.rs:L2859:C0160
// //  U.S. layout:

// window.rs:L2860:C0161
// //   - The IME consumes characters like 'j' and 'k', which makes paging through `less` in

// window.rs:L2861:C0162
// //     the terminal behave incorrectly by default. This behavior should be patched by our

// window.rs:L2862:C0163
// //     IME integration

// window.rs:L2863:C0164
// //   - `alt-t` should open the tasks menu

// window.rs:L2864:C0165
// //   - In vim mode, this keybinding should work:

// window.rs:L2865:C0166
// //     ```

// window.rs:L2866:C0167
// //        {

// window.rs:L2867:C0168
// //          "context": "Editor && vim_mode == insert",

// window.rs:L2868:C0169
// //          "bindings": {"j j": "vim::NormalBefore"}

// window.rs:L2869:C0170
// //        }

// window.rs:L2870:C0171
// //     ```

// window.rs:L2871:C0172
// //     and typing 'j k' in insert mode with this keybinding should insert the two characters

// window.rs:L2872:C0173
// //  Brazilian layout:

// window.rs:L2873:C0174
// //   - `" space` should create an unmarked quote

// window.rs:L2874:C0175
// //   - `" backspace` should delete the marked quote

// window.rs:L2875:C0176
// //   - `" "`should create an unmarked quote and a second marked quote

// window.rs:L2876:C0177
// //   - `" up` should insert a quote, unmark it, and move up one line

// window.rs:L2877:C0178
// //   - `" cmd-down` should insert a quote, unmark it, and move to the end of the file

// window.rs:L2878:C0179
// //   - `cmd-ctrl-space` and clicking on an emoji should type it

// window.rs:L2879:C0180
// //  Czech (QWERTY) layout:

// window.rs:L2880:C0181
// //   - in vim mode `option-4`  should go to end of line (same as $)

// window.rs:L2881:C0182
// //  Japanese (Romaji) layout:

// window.rs:L2882:C0183
// //   - type `a i left down up enter enter` should create an unmarked text "愛"

// window.rs:L2883:C0184
// //   - In vim mode with `jj` bound to `vim::NormalBefore` in insert mode, typing 'j i' with

// window.rs:L2884:C0185
// //     Japanese IME should produce "じ" (ji), not "jい"

// window.rs:L2886:C0186
// /// Returns true if the current keyboard input source is a composition-based IME

// window.rs:L2887:C0187
// /// (e.g. Japanese Hiragana, Korean, Chinese Pinyin) that produces non-ASCII output.

// window.rs:L2888:C0188
// ///

// window.rs:L2889:C0189
// /// This checks two properties:

// window.rs:L2890:C0190
// /// 1. The source type is `kTISTypeKeyboardInputMode` (an IME input mode, not a plain

// window.rs:L2891:C0191
// ///    keyboard layout). This excludes non-ASCII layouts like Armenian and Ukrainian

// window.rs:L2892:C0192
// ///    that map keys directly without composition.

// window.rs:L2893:C0193
// /// 2. The source is not ASCII-capable, which excludes modes like Japanese Romaji that

// window.rs:L2894:C0194
// ///    produce ASCII characters and should allow multi-stroke keybindings like `jj`.

// window.rs:L2950:C0195
// // For certain keystrokes, macOS will first dispatch a "key equivalent" event.

// window.rs:L2951:C0196
// // If that event isn't handled, it will then dispatch a "key down" event. GPUI

// window.rs:L2952:C0197
// // makes no distinction between these two types of events, so we need to ignore

// window.rs:L2953:C0198
// // the "key down" event if we've already just processed its "key equivalent" version.

// window.rs:L2967:C0199
// // If we're composing, send the key to the input handler first;

// window.rs:L2968:C0200
// // otherwise we only send to the input handler if we don't have a matching binding.

// window.rs:L2969:C0201
// // The input handler may call `do_command_by_selector` if it doesn't know how to handle

// window.rs:L2970:C0202
// // a key. If it does so, it will return YES so we won't send the key twice.

// window.rs:L2971:C0203
// // We also do this for non-printing keys (like arrow keys and escape) as the IME menu

// window.rs:L2972:C0204
// // may need them even if there is no marked text;

// window.rs:L2973:C0205
// // however we skip keys with control or the input handler adds control-characters to the buffer.

// window.rs:L2974:C0206
// // and keys with function, as the input handler swallows them.

// window.rs:L2975:C0207
// // and keys with platform (Cmd), so that Cmd+key events (e.g. Cmd+`) are not

// window.rs:L2976:C0208
// // consumed by the IME on non-QWERTY / dead-key layouts.

// window.rs:L2977:C0209
// // We also send printable keys to the IME first when an IME input source (e.g. Japanese,

// window.rs:L2978:C0210
// // Korean, Chinese) is active and the input handler accepts text input. This prevents

// window.rs:L2979:C0211
// // multi-stroke keybindings like `jj` from intercepting keys that the IME should compose

// window.rs:L2980:C0212
// // (e.g. typing 'ji' should produce 'じ', not 'jい'). If the IME doesn't handle the key,

// window.rs:L2981:C0213
// // it calls `doCommandBySelector:` which routes it back to keybinding matching.

// window.rs:L3050:C0214
// // Don't send key equivalents to the input handler if there are key modifiers other

// window.rs:L3051:C0215
// // than Function key, or macOS shortcuts like cmd-` will stop working.

// window.rs:L3083:C0216
// // AppKit owns `native_event` for the callback; retain it so the drag session can still

// window.rs:L3084:C0217
// // be started later, once the pointer leaves the window.

// window.rs:L3095:C0218
// // AppKit unhides the cursor on the next mouse movement; mirror that here.

// window.rs:L3117:C0219
// // On mac, a ctrl-left click should be handled as a right click.

// window.rs:L3129:C0220
// // Handles focusing click.

// window.rs:L3143:C0221
// // Because we map a ctrl-left_down to a right_down -> right_up let's ignore

// window.rs:L3144:C0222
// // the ctrl-left_up to avoid having a mismatch in button down/up events if the

// window.rs:L3145:C0223
// // user is still holding ctrl when releasing the left mouse button

// window.rs:L3184:C0224
// // Synthetic drag is used for selecting long buffer contents while buffer is being scrolled.

// window.rs:L3185:C0225
// // External file drag and drop is able to emit its own synthetic mouse events which will conflict

// window.rs:L3186:C0226
// // with these ones.

// window.rs:L3209:C0227
// // Only raise modifiers changed event when they have actually changed

// window.rs:L3254:C0228
// // AppKit can notify while GPUI is updating a window. Deliver observers

// window.rs:L3255:C0229
// // after that update completes, as activation notifications do. The state

// window.rs:L3256:C0230
// // is read at delivery rather than captured here so a burst of

// window.rs:L3257:C0231
// // notifications collapses to the final value.

// window.rs:L3292:C0232
// // The only visibility source: AppKit posts this for covering, minimizing,

// window.rs:L3293:C0233
// // hiding, Space switches, and display sleep alike.

// window.rs:L3339:C0234
// // SAFETY: This method is registered only on GPUI window classes, which initialize

// window.rs:L3340:C0235
// // WINDOW_STATE_IVAR with an Rc<Mutex<MacWindowState>> during window creation.

// window.rs:L3344:C0236
// // Moving the buttons during the transition captures their fullscreen frames.

// window.rs:L3345:C0237
// // Keep using the native windowed frames when restoring them on the next entry.

// window.rs:L3374:C0238
// // Update the window scale factor and drawable size, and call the resize callback if any.

// window.rs:L3414:C0239
// // AppKit can post screen changes while GPUI is updating a window, e.g.

// window.rs:L3415:C0240
// // from `setFrame:`, so deliver after that update completes.

// window.rs:L3436:C0241
// // AppKit also unhides the cursor on activation changes, so mirror that here.

// window.rs:L3439:C0242
// // When opening a pop-up while the application isn't active, Cocoa sends a spurious

// window.rs:L3440:C0243
// // `windowDidBecomeKey` message to the previous key window even though that window

// window.rs:L3441:C0244
// // isn't actually key. This causes a bug if the application is later activated while

// window.rs:L3442:C0245
// // the pop-up is still open, making it impossible to activate the previous key window

// window.rs:L3443:C0246
// // even if the pop-up gets closed. The only way to activate it again is to de-activate

// window.rs:L3444:C0247
// // the app and re-activate it, which is a pretty bad UX.

// window.rs:L3445:C0248
// // The following code detects the spurious event and invokes `resignKeyWindow`:

// window.rs:L3446:C0249
// // in theory, we're not supposed to invoke this method manually but it balances out

// window.rs:L3447:C0250
// // the spurious `becomeKeyWindow` event and helps us work around that bug.

// window.rs:L3471:C0251
// // When a window becomes active, trigger an immediate synchronous frame request to prevent

// window.rs:L3472:C0252
// // tab flicker when switching between windows in native tabs mode.

// window.rs:L3473:C0253
// //

// window.rs:L3474:C0254
// // This is only done on subsequent activations (not the first) to ensure the initial focus

// window.rs:L3475:C0255
// // path is properly established. Without this guard, the focus state would remain unset until

// window.rs:L3476:C0256
// // the first mouse click, causing keybindings to be non-functional.

// window.rs:L3674:C0257
// /// Draws immediately after a key press instead of waiting up to a full refresh

// window.rs:L3675:C0258
// /// for the next `CADisplayLink` tick, as long as GPUI has not already presented

// window.rs:L3676:C0259
// /// since the previous tick.

// window.rs:L3851:C0260
// // We ignore which selector it asks us to do because the user may have

// window.rs:L3852:C0261
// // bound the shortcut to something else.

// window.rs:L3885:C0262
// // AppKit can relayout the standard traffic light buttons as part of

// window.rs:L3886:C0263
// // applying a new appearance, so reapply GPUI's custom position.

// window.rs:L3898:C0264
// // Reports which region of the view AppKit should treat as app-owned titlebar content

// window.rs:L3899:C0265
// // (rather than a system-owned window-move region). When `app_owns_titlebar_drag` is

// window.rs:L3900:C0266
// // true, we claim the entire view so AppKit neither drags the window from the titlebar

// window.rs:L3901:C0267
// // nor waits to disambiguate double-clicks before delivering titlebar clicks (the macOS

// window.rs:L3902:C0268
// // 27 delay); such windows implement dragging themselves via [`Window::start_window_move`].

// window.rs:L3903:C0269
// // Otherwise we return an empty rect so AppKit's native titlebar dragging keeps working.

// window.rs:L3904:C0270
// // This is independent of `NSWindow.isMovable`, so the Window-menu tiling items stay

// window.rs:L3905:C0271
// // enabled regardless.

// window.rs:L4048:C0272
// // SAFETY: AppKit invokes this selector on the GPUIWindow instance registered in build_classes,

// window.rs:L4049:C0273
// // which always has WINDOW_STATE_IVAR initialized to the owning MacWindowState.

// window.rs:L4086:C0274
// // Native menu tracking can consume mouse-up, leaving stale drag events replaying.

// window.rs:L4087:C0275
// // Check whether the original mouse button is still physically pressed before replaying.

// window.rs:L4101:C0276
// /// Sends the specified FileDropEvent using `PlatformInput::FileDrop` to the window

// window.rs:L4102:C0277
// /// state and updates the window state according to the event passed.

// window.rs:L4181:C0278
// // A window-background material, whose tint and extra saturation

// window.rs:L4182:C0279
// // `blurred_view_update_layer` strips, leaving only the blur. `Selection`, used before,

// window.rs:L4183:C0280
// // has no `CABackdropLayer` on macOS 27, so nothing behind the window was blurred. (Setting

// window.rs:L4184:C0281
// // a material also avoids the deprecated default, `AppearanceBased`.)

// window.rs:L4186:C0282
// // The default, but blurring what's behind the window is this view's whole purpose.

// window.rs:L4209:C0283
// // Remove the desktop tinting effect.

// window.rs:L4216:C0284
// // Remove the increased saturation.

// window.rs:L4217:C0285
// // The effect of a `CAFilter` or `CIFilter` is determined by its name, and the

// window.rs:L4218:C0286
// // `description` reflects its name and some parameters. Currently `NSVisualEffectView`

// window.rs:L4219:C0287
// // uses a `CAFilter` named "colorSaturate". If one day they switch to `CIFilter`, the

// window.rs:L4220:C0288
// // `description` will still contain "Saturat" ("... inputSaturation = ...").

// window.rs:L4263:C0289
// // Hide the native tab bar and set its height to 0, since we render our own.
