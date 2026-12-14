// SPDX-License-Identifier: Apache-2.0
// Complete pinned source comment ledger. Source terminology is retained for traceability.
module gpuiplatform

// platform.rs:L10:C0001
// /// Types for configuring parent-anchored popup windows such as menus, dropdowns and tooltips.

// platform.rs:L86:C0002
// /// Whether the platform is presenting a window's frames.

// platform.rs:L87:C0003
// ///

// platform.rs:L88:C0004
// /// This is about presentation, not the window's shown/hidden state: a shown

// platform.rs:L89:C0005
// /// window that is fully covered by other windows, minimized, on another

// platform.rs:L90:C0006
// /// Space or virtual desktop, or on a display that is asleep is `Hidden`. A

// platform.rs:L91:C0007
// /// window only partly covered by other windows is `Visible`.

// platform.rs:L92:C0008
// ///

// platform.rs:L93:C0009
// /// Each platform reports from a single source, and what that source can see

// platform.rs:L94:C0010
// /// differs:

// platform.rs:L95:C0011
// ///

// platform.rs:L96:C0012
// /// * macOS: `NSWindow.occlusionState`. Covers all of the cases above.

// platform.rs:L97:C0013
// /// * Windows: `WS_VISIBLE` and the minimized state. Windows keeps compositing

// platform.rs:L98:C0014
// ///   covered windows for thumbnails and Alt-Tab and offers no occlusion

// platform.rs:L99:C0015
// ///   notification, so a fully covered window stays `Visible`. Display sleep is

// platform.rs:L100:C0016
// ///   not reported either.

// platform.rs:L101:C0017
// /// * Wayland: the `xdg_toplevel` `suspended` state (xdg-shell v6). Compositors

// platform.rs:L102:C0018
// ///   that don't support it never report `Hidden`.

// platform.rs:L103:C0019
// /// * X11: mapped state plus `VisibilityNotify`. Compositing window managers

// platform.rs:L104:C0020
// ///   generally never report a window as fully obscured, so covering is only

// platform.rs:L105:C0021
// ///   detected without compositing.

// platform.rs:L108:C0022
// /// At least part of the window is being presented; frames drawn for it

// platform.rs:L109:C0023
// /// will be shown.

// platform.rs:L111:C0024
// /// No part of the window is being presented. The platform will not

// platform.rs:L112:C0025
// /// request frames for it until it becomes visible again.

// platform.rs:L117:C0026
// /// Whether frames drawn for the window will be shown.

// platform.rs:L123:C0027
// /// A change to the connected displays, reported through

// platform.rs:L124:C0028
// /// [`App::observe_displays`](crate::App::observe_displays).

// platform.rs:L128:C0029
// /// A display was connected.

// platform.rs:L130:C0030
// /// A display was disconnected. Windows on it are moved to another

// platform.rs:L131:C0031
// /// display by the platform.

// platform.rs:L133:C0032
// /// A connected display's properties changed.

// platform.rs:L135:C0033
// /// The display that changed.

// platform.rs:L137:C0034
// /// Which of its properties changed.

// platform.rs:L143:C0035
// /// The properties of a display that a [`DisplayEvent::Changed`] reports.

// platform.rs:L146:C0036
// /// [`PlatformDisplay::bounds`] changed.

// platform.rs:L148:C0037
// /// [`PlatformDisplay::refresh_interval`] changed.

// platform.rs:L153:C0038
// /// Converts a refresh rate in hertz to the time between refreshes, rejecting

// platform.rs:L154:C0039
// /// the zero, negative, and non-finite rates platforms use to mean "unknown".

// platform.rs:L159:C0040
// /// Controls whether the application participates in the system's foreground UI.

// platform.rs:L160:C0041
// ///

// platform.rs:L161:C0042
// /// Only has an effect on macOS; other platforms ignore this setting. There,

// platform.rs:L162:C0043
// /// [`App::request_windowing`] sets it: `Accessory` while headless and `Regular` while windowed.

// platform.rs:L163:C0044
// /// Set it directly with [`App::set_activation_policy`] for the one case that doesn't cover: an

// platform.rs:L164:C0045
// /// accessory app that shows windows, such as a menu bar utility.

// platform.rs:L167:C0046
// /// Participate in foreground application UI, such as the Dock and menu bar on macOS.

// platform.rs:L170:C0047
// /// Run without foreground application UI while retaining the ability to open windows.

// platform.rs:L186:C0048
// /// Keeps an operating system activity, such as an idle sleep inhibitor, alive until dropped.

// platform.rs:L192:C0049
// /// Runs `release` when the guard is dropped.

// platform.rs:L199:C0050
// /// A guard for platforms without a corresponding activity.

// platform.rs:L205:C0051
// // TODO(jk): return an enum instead of a string

// platform.rs:L206:C0052
// /// Return which compositor we're guessing we'll use.

// platform.rs:L207:C0053
// /// Does not attempt to connect to the given compositor.

// platform.rs:L217:C0054
// /// The graphical session to connect to: the variables that locate its display server, as some

// platform.rs:L218:C0055
// /// process sees them.

// platform.rs:L219:C0056
// ///

// platform.rs:L220:C0057
// /// A long-running process can outlive the graphical session it was started in, so a platform

// platform.rs:L221:C0058
// /// that attaches to a display server later can be given a fresher environment than its own.

// platform.rs:L222:C0059
// /// While connected, programs the platform launches (for example to open a URL) get these

// platform.rs:L223:C0060
// /// variables instead of the ones this process started with. Apply

// platform.rs:L224:C0061
// /// [`App::graphical_environment`] to the programs an app launches, for the same reason.

// platform.rs:L228:C0062
// /// `WAYLAND_DISPLAY`: a socket name relative to `xdg_runtime_dir`, or an absolute path.

// platform.rs:L230:C0063
// /// `DISPLAY`: the X11 display name.

// platform.rs:L232:C0064
// /// `XDG_RUNTIME_DIR`: the directory containing Wayland sockets.

// platform.rs:L234:C0065
// /// `XDG_CURRENT_DESKTOP`: the session's desktop environment, such as `ubuntu:GNOME`.

// platform.rs:L235:C0066
// ///

// platform.rs:L236:C0067
// /// Only reported by [`GraphicalEnvironment::desktop_environment`]; [`GraphicalEnvironment::apply_to`]

// platform.rs:L237:C0068
// /// leaves it alone.

// platform.rs:L239:C0069
// /// `XDG_ACTIVATION_TOKEN`: lets the first window take focus on Wayland.

// platform.rs:L240:C0070
// ///

// platform.rs:L241:C0071
// /// A platform takes this process's token from its environment when it's created, and uses

// platform.rs:L242:C0072
// /// it if it starts windowed. Pass one here to switch to windowed mode later, for example

// platform.rs:L243:C0073
// /// the token of the process that asked for a window.

// platform.rs:L247:C0074
// /// The graphical session to connect to: the Windows session whose desktop windows appear on.

// platform.rs:L248:C0075
// ///

// platform.rs:L249:C0076
// /// A process can only show windows in its own session, so switching to windowed mode fails if

// platform.rs:L250:C0077
// /// this names another one, for example when a process started over SSH is asked to show a

// platform.rs:L251:C0078
// /// window on the desktop.

// platform.rs:L255:C0079
// /// The session ID, as `ProcessIdToSessionId` reports it. `None` means this process's own

// platform.rs:L256:C0080
// /// session.

// platform.rs:L262:C0081
// /// Returns the environment of this process's session.

// platform.rs:L265:C0082
// // SAFETY: `session_id` is a valid pointer for the call's duration.

// platform.rs:L277:C0083
// /// Does nothing on this platform: programs inherit the session of the process that

// platform.rs:L278:C0084
// /// starts them.

// platform.rs:L281:C0085
// /// Returns `None`: this platform has no desktop environments to tell apart.

// platform.rs:L287:C0086
// /// The graphical session to connect to. Carries nothing yet on this platform.

// platform.rs:L294:C0087
// /// Returns the environment of this process's graphical session.

// platform.rs:L299:C0088
// /// Does nothing on this platform.

// platform.rs:L302:C0089
// /// Returns `None`: this platform has no desktop environments to tell apart.

// platform.rs:L308:C0090
// /// A display mode for [`App::request_windowing`] to switch to.

// platform.rs:L311:C0091
// /// No display server. Windows lay out and handle input but draw nothing.

// platform.rs:L313:C0092
// /// Connected to the display server that the environment names.

// platform.rs:L319:C0093
// /// Reads the display variables from this process's environment.

// platform.rs:L320:C0094
// ///

// platform.rs:L321:C0095
// /// This only reads environment variables: whether they name a reachable display server is

// platform.rs:L322:C0096
// /// checked when a platform connects. Leaves `activation_token` unset: see its documentation.

// platform.rs:L333:C0097
// /// Sets this environment's display variables on `command`, and removes the ones it doesn't

// platform.rs:L334:C0098
// /// set, so the program connects to this graphical session rather than the one this process

// platform.rs:L335:C0099
// /// started in. Leaves `XDG_ACTIVATION_TOKEN` alone.

// platform.rs:L349:C0100
// /// Returns the session's desktop environment, if `XDG_CURRENT_DESKTOP` names one.

// platform.rs:L350:C0101
// ///

// platform.rs:L351:C0102
// /// The value is a colon-separated list ordered from most to least specific,

// platform.rs:L352:C0103
// /// such as `ubuntu:GNOME`.

// platform.rs:L361:C0104
// /// Returns the compositor this environment selects: Wayland, then X11, then headless.

// platform.rs:L362:C0105
// ///

// platform.rs:L363:C0106
// /// Does not attempt to connect to the compositor.

// platform.rs:L379:C0107
// /// The windowing modes a platform may start in or switch to.

// platform.rs:L382:C0108
// /// Connected to a Wayland compositor.

// platform.rs:L384:C0109
// /// Connected to an X server.

// platform.rs:L386:C0110
// /// No display server. Windows lay out and handle input but draw nothing.

// platform.rs:L395:C0111
// /// Returns the host OS and application target reported by this backend.

// platform.rs:L404:C0112
// /// Switches a capable platform between headless and windowed modes. See

// platform.rs:L405:C0113
// /// [`App::request_windowing`].

// platform.rs:L406:C0114
// /// Sets the windowing mode the platform starts in. Called before `run`. See

// platform.rs:L407:C0115
// /// [`Application::with_windowing`].

// platform.rs:L416:C0116
// /// Sets the initial or current activation policy. Has no effect outside macOS.

// platform.rs:L424:C0117
// /// Registers the callback invoked when displays may have been added or

// platform.rs:L425:C0118
// /// removed, or a display's properties may have changed. GPUI rereads

// platform.rs:L426:C0119
// /// [`Self::displays`] to find out what changed, so calls may be spurious.

// platform.rs:L427:C0120
// /// The callback runs on the main thread outside of any window update.

// platform.rs:L456:C0121
// /// Returns the appearance of the application's windows.

// platform.rs:L459:C0122
// /// Overrides the appearance (light/dark) applied to the app's windows, independent

// platform.rs:L460:C0123
// /// of the OS-wide setting. Pass `None` to clear the override and follow the system

// platform.rs:L461:C0124
// /// again. The override is reflected by [`Platform::window_appearance`].

// platform.rs:L462:C0125
// ///

// platform.rs:L463:C0126
// /// Currently only implemented on macOS, where it sets `NSApplication.appearance` so

// platform.rs:L464:C0127
// /// the native window chrome (the window border and titlebar) of every window matches

// platform.rs:L465:C0128
// /// a dark app theme even when the system is in light mode (or vice versa). A no-op on

// platform.rs:L466:C0129
// /// other platforms.

// platform.rs:L469:C0130
// /// Returns the window button layout configuration when supported.

// platform.rs:L474:C0131
// /// Returns the factor by which text should be scaled, on top of the window's scale factor.

// platform.rs:L500:C0132
// /// Registers the callback invoked when the system is about to sleep.

// platform.rs:L502:C0133
// /// Registers the callback invoked when the system resumes from sleep.

// platform.rs:L505:C0134
// // Mobile platform methods. On mobile the OS owns the application

// platform.rs:L506:C0135
// // lifecycle: apps are backgrounded, foregrounded, and killed at the

// platform.rs:L507:C0136
// // system's discretion, and must react rather than decide.

// platform.rs:L509:C0137
// /// Registers a callback invoked whenever the application's lifecycle

// platform.rs:L510:C0138
// /// phase changes. See [`AppLifecyclePhase`] for the phase vocabulary and

// platform.rs:L511:C0139
// /// its mapping onto iOS and Android.

// platform.rs:L512:C0140
// ///

// platform.rs:L513:C0141
// /// Desktop platforms never invoke this.

// platform.rs:L516:C0142
// /// Registers a callback invoked when the OS signals memory pressure

// platform.rs:L517:C0143
// /// (iOS `didReceiveMemoryWarning`, Android `onTrimMemory`).

// platform.rs:L518:C0144
// ///

// platform.rs:L519:C0145
// /// Desktop platforms never invoke this.

// platform.rs:L522:C0146
// /// The platform's gesture recognition services, if it provides any

// platform.rs:L523:C0147
// /// beyond gpui's portable recognizers. See

// platform.rs:L524:C0148
// /// [`PlatformGestures`](crate::PlatformGestures).

// platform.rs:L548:C0149
// /// Platform-specific diagnostic state, for [`App::debug_state`].

// platform.rs:L557:C0150
// /// Returns the operating system's power mode, or [`PowerMode::Unknown`]

// platform.rs:L558:C0151
// /// when the platform cannot determine it.

// platform.rs:L562:C0152
// /// Registers a callback invoked when the reported power mode changes.

// platform.rs:L565:C0153
// /// Sets the application's process-wide identity and user-visible name.

// platform.rs:L566:C0154
// ///

// platform.rs:L567:C0155
// /// The identifier is used for platform identity mechanisms such as the

// platform.rs:L568:C0156
// /// Windows AppUserModelID. The name is used wherever the operating system

// platform.rs:L569:C0157
// /// presents the application to the user. Call this once, early in startup,

// platform.rs:L570:C0158
// /// before opening windows or posting notifications.

// platform.rs:L575:C0159
// /// Posts a notification to the operating system's notification center.

// platform.rs:L576:C0160
// ///

// platform.rs:L577:C0161
// /// Posting a notification whose [`SystemNotification::tag`] matches an

// platform.rs:L578:C0162
// /// earlier one replaces that notification where the platform supports it.

// platform.rs:L579:C0163
// /// No-op on platforms without notification support, or when delivery is

// platform.rs:L580:C0164
// /// unavailable (e.g. authorization was denied).

// platform.rs:L585:C0165
// /// Removes the delivered or pending notification with this tag.

// platform.rs:L586:C0166
// ///

// platform.rs:L587:C0167
// /// Best-effort: some platforms cannot retract a notification once shown,

// platform.rs:L588:C0168
// /// in which case it ages out of the notification center on its own.

// platform.rs:L589:C0169
// /// The task completes after the platform calls return, not after any

// platform.rs:L590:C0170
// /// asynchronous work inside the operating system. Dropping it does not

// platform.rs:L591:C0171
// /// cancel dismissal.

// platform.rs:L597:C0172
// /// Registers the callback invoked when the user activates a system

// platform.rs:L598:C0173
// /// notification, either by clicking its body or one of its action

// platform.rs:L599:C0174
// /// buttons.

// platform.rs:L600:C0175
// ///

// platform.rs:L601:C0176
// /// Implementations must invoke the callback on the main thread.

// platform.rs:L612:C0177
// /// The environment of the display server a platform that can switch windowing modes is

// platform.rs:L613:C0178
// /// connected to. See [`App::graphical_environment`].

// platform.rs:L622:C0179
// /// Hides the mouse cursor until the user moves the mouse over one of

// platform.rs:L623:C0180
// /// this application's windows.

// platform.rs:L626:C0181
// /// Returns whether the mouse cursor is currently visible.

// platform.rs:L634:C0182
// /// Reads the clipboard, resolving once its contents are available.

// platform.rs:L635:C0183
// ///

// platform.rs:L636:C0184
// /// Most platforms read synchronously and return a ready task. Platforms

// platform.rs:L637:C0185
// /// whose clipboard access is inherently asynchronous and permission-gated

// platform.rs:L638:C0186
// /// (e.g. the browser's async clipboard API) override this method; on those

// platform.rs:L639:C0187
// /// platforms [`Platform::read_from_clipboard`] cannot return the clipboard

// platform.rs:L640:C0188
// /// contents, so callers that can await should prefer this method.

// platform.rs:L657:C0189
// /// Atomically writes credentials unless an item with this URL and username exists.

// platform.rs:L658:C0190
// ///

// platform.rs:L659:C0191
// /// Returns `true` if written, or `false` if the existing item was left unchanged.

// platform.rs:L680:C0192
// /// A handle to a platform's display, e.g. a monitor or laptop screen.

// platform.rs:L682:C0193
// /// Get the ID for this display

// platform.rs:L685:C0194
// /// Returns a stable identifier for this display that can be persisted and used

// platform.rs:L686:C0195
// /// across system restarts.

// platform.rs:L689:C0196
// /// Get the bounds for this display

// platform.rs:L692:C0197
// /// The time between the display's refreshes. Variable refresh rate

// platform.rs:L693:C0198
// /// displays report their maximum rate. `None` when the platform doesn't

// platform.rs:L694:C0199
// /// report it.

// platform.rs:L695:C0200
// ///

// platform.rs:L696:C0201
// /// May query the operating system; GPUI caches it per display, see

// platform.rs:L697:C0202
// /// [`Window::refresh_interval`](crate::Window::refresh_interval).

// platform.rs:L700:C0203
// /// Get the visible bounds for this display, excluding taskbar/dock areas.

// platform.rs:L701:C0204
// /// This is the usable area where windows can be placed without being obscured.

// platform.rs:L702:C0205
// /// Defaults to the full display bounds if not overridden.

// platform.rs:L707:C0206
// /// Get the default bounds for this display to place a window

// platform.rs:L719:C0207
// /// A notification posted to the operating system's notification center,

// platform.rs:L720:C0208
// /// rather than rendered as in-app UI.

// platform.rs:L723:C0209
// /// Stable identity for the notification. Posting a new notification with

// platform.rs:L724:C0210
// /// the same tag replaces the previous one where the platform supports it,

// platform.rs:L725:C0211
// /// and responses carry the tag back to the application.

// platform.rs:L727:C0212
// /// The notification's headline.

// platform.rs:L729:C0213
// /// Additional text displayed below the title.

// platform.rs:L731:C0214
// /// Buttons offered on the notification. Platforms that cannot display

// platform.rs:L732:C0215
// /// action buttons show the notification without them.

// platform.rs:L736:C0216
// /// A button offered on a [`SystemNotification`].

// platform.rs:L739:C0217
// /// Identifies the action in [`SystemNotificationResponse::action_id`]

// platform.rs:L740:C0218
// /// when the user presses this button.

// platform.rs:L742:C0219
// /// The button's user-visible label.

// platform.rs:L746:C0220
// /// The user's activation of a [`SystemNotification`].

// platform.rs:L749:C0221
// /// The [`SystemNotification::tag`] of the activated notification.

// platform.rs:L751:C0222
// /// The pressed action button's [`SystemNotificationAction::id`], or

// platform.rs:L752:C0223
// /// `None` when the user activated the notification body itself.

// platform.rs:L756:C0224
// /// The operating system's preference for energy use versus performance.

// platform.rs:L759:C0225
// /// The platform cannot determine the mode, or cannot distinguish the

// platform.rs:L760:C0226
// /// active mode from other non-low-power modes.

// platform.rs:L762:C0227
// /// The system prioritizes reducing energy use.

// platform.rs:L764:C0228
// /// The system balances energy use and performance.

// platform.rs:L766:C0229
// /// The system prioritizes performance over energy use.

// platform.rs:L770:C0230
// /// Thermal state of the system

// platform.rs:L773:C0231
// /// System has no thermal constraints

// platform.rs:L775:C0232
// /// System is slightly constrained, reduce discretionary work

// platform.rs:L777:C0233
// /// System is moderately constrained, reduce CPU/GPU intensive work

// platform.rs:L779:C0234
// /// System is critically constrained, minimize all resource usage

// platform.rs:L783:C0235
// /// Metadata for a given [ScreenCaptureSource]

// platform.rs:L786:C0236
// /// Opaque identifier of this screen.

// platform.rs:L788:C0237
// /// Human-readable label for this source.

// platform.rs:L790:C0238
// /// Whether this source is the main display.

// platform.rs:L792:C0239
// /// Video resolution of this source.

// platform.rs:L796:C0240
// /// A source of on-screen video content that can be captured.

// platform.rs:L798:C0241
// /// Returns metadata for this source.

// platform.rs:L801:C0242
// /// Start capture video from this source, invoking the given callback

// platform.rs:L802:C0243
// /// with each frame.

// platform.rs:L810:C0244
// /// A video stream captured from a screen.

// platform.rs:L812:C0245
// /// Returns metadata for this source.

// platform.rs:L816:C0246
// /// A frame of video captured from a screen.

// platform.rs:L819:C0247
// /// An opaque identifier for a hardware display

// platform.rs:L824:C0248
// /// Create a new `DisplayId` from a raw platform display identifier.

// platform.rs:L848:C0249
// /// Which part of the window to resize

// platform.rs:L851:C0250
// /// The top edge

// platform.rs:L853:C0251
// /// The top right corner

// platform.rs:L855:C0252
// /// The right edge

// platform.rs:L857:C0253
// /// The bottom right corner

// platform.rs:L859:C0254
// /// The bottom edge

// platform.rs:L861:C0255
// /// The bottom left corner

// platform.rs:L863:C0256
// /// The left edge

// platform.rs:L865:C0257
// /// The top left corner

// platform.rs:L869:C0258
// /// A type to describe the appearance of a window

// platform.rs:L873:C0259
// /// Server side decorations

// platform.rs:L875:C0260
// /// Client side decorations

// platform.rs:L879:C0261
// /// A type to describe how this window is currently configured

// platform.rs:L882:C0262
// /// The window is configured to use server side decorations

// platform.rs:L885:C0263
// /// The window is configured to use client side decorations

// platform.rs:L887:C0264
// /// The edge tiling state

// platform.rs:L892:C0265
// /// What window controls this platform supports

// platform.rs:L895:C0266
// /// Whether this platform supports fullscreen

// platform.rs:L897:C0267
// /// Whether this platform supports maximize

// platform.rs:L899:C0268
// /// Whether this platform supports minimize

// platform.rs:L901:C0269
// /// Whether this platform supports a window menu

// platform.rs:L907:C0270
// // Assume that we can do anything, unless told otherwise

// platform.rs:L917:C0271
// /// A window control button type used in [`WindowButtonLayout`].

// platform.rs:L920:C0272
// /// The minimize button

// platform.rs:L922:C0273
// /// The maximize button

// platform.rs:L924:C0274
// /// The close button

// platform.rs:L929:C0275
// /// Returns a stable element ID for rendering this button.

// platform.rs:L948:C0276
// /// Maximum number of [`WindowButton`]s per side in the titlebar.

// platform.rs:L951:C0277
// /// Describes which [`WindowButton`]s appear on each side of the titlebar.

// platform.rs:L952:C0278
// ///

// platform.rs:L953:C0279
// /// On Linux, this is read from the desktop environment's configuration

// platform.rs:L954:C0280
// /// (e.g. GNOME's `gtk-decoration-layout` gsetting) via [`WindowButtonLayout::parse`].

// platform.rs:L957:C0281
// /// Buttons on the left side of the titlebar.

// platform.rs:L959:C0282
// /// Buttons on the right side of the titlebar.

// platform.rs:L965:C0283
// /// Returns Zed's built-in fallback button layout for Linux titlebars.

// platform.rs:L977:C0284
// /// Parses a GNOME-style `button-layout` string (e.g. `"close,minimize:maximize"`).

// platform.rs:L1036:C0285
// /// Formats the layout back into a GNOME-style `button-layout` string.

// platform.rs:L1056:C0286
// /// A type to describe which sides of the window are currently tiled in some way

// platform.rs:L1059:C0287
// /// Whether the top edge is tiled

// platform.rs:L1061:C0288
// /// Whether the left edge is tiled

// platform.rs:L1063:C0289
// /// Whether the right edge is tiled

// platform.rs:L1065:C0290
// /// Whether the bottom edge is tiled

// platform.rs:L1070:C0291
// /// Initializes a [`Tiling`] type with all sides tiled

// platform.rs:L1080:C0292
// /// Whether any edge is tiled

// platform.rs:L1086:C0293
// /// Callbacks for the accessibility adapter.

// platform.rs:L1088:C0294
// /// Called when the adapter is activated (a screen reader connects).

// platform.rs:L1090:C0295
// /// Called when an action is requested by the screen reader.

// platform.rs:L1092:C0296
// /// Called when the adapter is deactivated (screen reader disconnects).

// platform.rs:L1096:C0297
// /// The source of a platform frame request's timestamp.

// platform.rs:L1099:C0298
// /// An OS callback or compositor-paced frame request.

// platform.rs:L1102:C0299
// /// A refresh timer, retry, queued wakeup, or fallback sleep paced by the app.

// platform.rs:L1109:C0300
// /// Whether a presentation is required.

// platform.rs:L1111:C0301
// /// Force refresh of all rendering states when true.

// platform.rs:L1113:C0302
// /// When the platform first requested this frame, before main-thread dispatch.

// platform.rs:L1114:C0303
// ///

// platform.rs:L1115:C0304
// /// `None` means the captured request time is unavailable.

// platform.rs:L1116:C0305
// /// Coalesced requests carry their first request time, not their delivery time.

// platform.rs:L1117:C0306
// /// Built-in backends collect timestamps only with the `profiler` feature.

// platform.rs:L1119:C0307
// /// Distinguishes native callbacks from local scheduling requests.

// platform.rs:L1123:C0308
// /// Preserves the first platform frame request time across coalesced notifications.

// platform.rs:L1124:C0309
// ///

// platform.rs:L1125:C0310
// /// Producers may record from a platform thread without waiting for the UI thread.

// platform.rs:L1126:C0311
// /// The consumer drains the timestamp before dispatching the request on the UI thread.

// platform.rs:L1127:C0312
// /// The timestamp offset and source share one atomic word so coalescing cannot

// platform.rs:L1128:C0313
// /// mix a request's time with another request's source. The low bit encodes the

// platform.rs:L1129:C0314
// /// source; the remaining bits encode nanoseconds from `origin`. `u64::MAX` is empty.

// platform.rs:L1130:C0315
// /// Without the `profiler` feature, this accumulator has no timestamp storage.

// platform.rs:L1145:C0316
// /// Creates an empty signal accumulator.

// platform.rs:L1155:C0317
// /// Captures a platform request timestamp only when profiling is enabled.

// platform.rs:L1156:C0318
// ///

// platform.rs:L1157:C0319
// /// The closure is not invoked in profiler-disabled builds.

// platform.rs:L1167:C0320
// /// Records a platform frame request, retaining the first undrained timestamp.

// platform.rs:L1188:C0321
// /// Drains the first platform frame request time and source, leaving the accumulator empty.

// platform.rs:L1211:C0322
// /// The application's lifecycle phase, as owned and reported by a mobile OS.

// platform.rs:L1212:C0323
// ///

// platform.rs:L1213:C0324
// /// `Inactive` means visible but not receiving input (a system dialog on

// platform.rs:L1214:C0325
// /// top), while `Background` means not visible at all, with process death

// platform.rs:L1215:C0326
// /// possible at any time thereafter.

// platform.rs:L1216:C0327
// ///

// platform.rs:L1217:C0328
// /// | Phase        | iOS                          | Android      |

// platform.rs:L1218:C0329
// /// |--------------|------------------------------|--------------|

// platform.rs:L1219:C0330
// /// | `Active`     | `didBecomeActive`            | `onResume`   |

// platform.rs:L1220:C0331
// /// | `Inactive`   | `willResignActive`           | `onPause`    |

// platform.rs:L1221:C0332
// /// | `Background` | `didEnterBackground`         | `onStop`     |

// platform.rs:L1222:C0333
// /// | `Foreground` | `willEnterForeground`        | `onStart`    |

// platform.rs:L1225:C0334
// /// Foreground and receiving input.

// platform.rs:L1227:C0335
// /// Foreground (visible) but not receiving input.

// platform.rs:L1229:C0336
// /// Not visible. The GPU surface may be destroyed while backgrounded and

// platform.rs:L1230:C0337
// /// the process may be killed without further notice.

// platform.rs:L1232:C0338
// /// Becoming visible again, before input is restored.

// platform.rs:L1234:C0339
// /// The native scene has disconnected. Its windows may reconnect later.

// platform.rs:L1235:C0340
// /// This is not a process-termination notification or a guaranteed final

// platform.rs:L1236:C0341
// /// opportunity to save state.

// platform.rs:L1240:C0342
// /// Regions of a window that are obscured or reserved by the system.

// platform.rs:L1241:C0343
// ///

// platform.rs:L1242:C0344
// /// Mobile applications often share space in their window with system-specific

// platform.rs:L1243:C0345
// /// geometry, from keyboards to camera notches. In GPUI, all this is abstracted

// platform.rs:L1244:C0346
// /// into a single "inset" which should be overlaid on the window's bounds.

// platform.rs:L1245:C0347
// /// It is up to the application develop to determine how to handle these cases.

// platform.rs:L1248:C0348
// /// Regions covered by system UI or hardware: status bar, display

// platform.rs:L1249:C0349
// /// cutouts/notch, home indicator, navigation bars.

// platform.rs:L1250:C0350
// /// (iOS: `safeAreaInsets`. Android: `WindowInsets` of types

// platform.rs:L1251:C0351
// /// `systemBars() | displayCutout()`.)

// platform.rs:L1253:C0352
// /// The region covered by the keyboard, when present.

// platform.rs:L1254:C0353
// /// (iOS: derived from `keyboardWillShow`/frame-change notifications.

// platform.rs:L1255:C0354
// /// Android: `WindowInsets.Type.ime()`.)

// platform.rs:L1257:C0355
// /// The radii of the window's visible corners where the display rounds

// platform.rs:L1258:C0356
// /// them, and zero where corners are square or the platform can't say.

// platform.rs:L1259:C0357
// /// Content inset from an edge by `d` lines up with the display by using a

// platform.rs:L1260:C0358
// /// radius of `radius - d`. (iOS 26+: a concentric `UICornerConfiguration`.)

// platform.rs:L1265:C0359
// /// The combined inset content should avoid.

// platform.rs:L1276:C0360
// /// A change in the state of the focused text input.

// platform.rs:L1279:C0361
// /// The window changed from having no active text input to having one.

// platform.rs:L1281:C0362
// /// The window no longer has an active text input.

// platform.rs:L1283:C0363
// /// The selection or caret moved

// platform.rs:L1285:C0364
// /// The document content changed outside of platform-initiated edits.

// platform.rs:L1295:C0365
// /// Returns the visible viewport in logical pixels relative to the content origin.

// platform.rs:L1296:C0366
// ///

// platform.rs:L1297:C0367
// /// This may be smaller or offset when a keyboard or zoom obscures content;

// platform.rs:L1298:C0368
// /// it must not change the full layout size returned by `content_size`.

// platform.rs:L1299:C0369
// /// Implementations should return a frame snapshot, not query platform layout here.

// platform.rs:L1303:C0370
// /// Registers a callback when visible geometry may have changed.

// platform.rs:L1304:C0371
// ///

// platform.rs:L1305:C0372
// /// This requests a frame; backends can sample the new viewport and safe-area

// platform.rs:L1306:C0373
// /// geometry in `prepare_frame` rather than updating it inside the callback.

// platform.rs:L1308:C0374
// /// Samples platform geometry before a draw, returning whether view caches must be invalidated.

// platform.rs:L1309:C0375
// ///

// platform.rs:L1310:C0376
// /// Geometry getters must remain consistent throughout the ensuing draw.

// platform.rs:L1311:C0377
// /// Do not invoke callbacks here: GPUI is already updating this window.

// platform.rs:L1324:C0378
// /// Apply the focused text region's [`TextInputConfiguration`] to the

// platform.rs:L1325:C0379
// /// platform's text input session (e.g. attributes of the hidden editable

// platform.rs:L1326:C0380
// /// element on web). Called only when the configuration changes, because

// platform.rs:L1327:C0381
// /// reconfiguring a live input session can restart the IME connection.

// platform.rs:L1337:C0382
// /// Requests that the operating system draw attention to this window.

// platform.rs:L1340:C0383
// /// The current [`WindowVisibility`]. Read once when the window is created;

// platform.rs:L1341:C0384
// /// afterwards changes arrive through [`Self::on_visibility_change`].

// platform.rs:L1351:C0385
// /// Platform-specific diagnostic state, for [`App::debug_state`].

// platform.rs:L1361:C0386
// /// Registers the callback invoked when [`Self::visibility`] changes. Only

// platform.rs:L1362:C0387
// /// transitions are reported; the callback runs on the main thread outside

// platform.rs:L1363:C0388
// /// of any window update.

// platform.rs:L1368:C0389
// /// Registers the callback invoked when the window moves to another

// platform.rs:L1369:C0390
// /// display. Calls may be spurious. The callback runs on the main thread

// platform.rs:L1370:C0391
// /// outside of any window update.

// platform.rs:L1376:C0392
// /// Adds a platform view beneath the window's rendered content, hidden

// platform.rs:L1377:C0393
// /// until a drawn scene contains a [`PaintNativeView`](crate::PaintNativeView)

// platform.rs:L1378:C0394
// /// for it. Dropping the returned value removes the view from the window.

// platform.rs:L1379:C0395
// /// Returns `None` when the platform cannot composite native views.

// platform.rs:L1380:C0396
// ///

// platform.rs:L1381:C0397
// /// # Safety

// platform.rs:L1382:C0398
// ///

// platform.rs:L1383:C0399
// /// `view` must point to a live view of the kind this platform embeds,

// platform.rs:L1384:C0400
// /// which is not in another view hierarchy.

// platform.rs:L1392:C0401
// /// Gives keyboard input to the native view, or back to the window's own

// platform.rs:L1393:C0402
// /// content for `None`.

// platform.rs:L1395:C0403
// /// Registers the callback that decides whether a mouse event at a

// platform.rs:L1396:C0404
// /// position belongs to a native view instead of the window's content.

// platform.rs:L1402:C0405
// /// Registers the callback invoked when the user moves keyboard input to

// platform.rs:L1403:C0406
// /// a native view through the platform, such as by clicking in it.

// platform.rs:L1405:C0407
// /// Registers the callback offered each key press before the native view

// platform.rs:L1406:C0408
// /// that has keyboard input, which returns whether it used the key.

// platform.rs:L1407:C0409
// ///

// platform.rs:L1408:C0410
// /// The native view receives the keys it doesn't use, and the ones the

// platform.rs:L1409:C0411
// /// view doesn't use either arrive afterwards as ordinary input.

// platform.rs:L1422:C0412
// // macOS specific methods

// platform.rs:L1462:C0413
// // Linux specific methods

// platform.rs:L1496:C0414
// // Mobile platform methods.

// platform.rs:L1498:C0415
// /// The regions of this window currently obscured or reserved by the

// platform.rs:L1499:C0416
// /// system. Zero on platforms without such regions.

// platform.rs:L1504:C0417
// /// Registers a callback invoked whenever [`Self::insets`] change.

// platform.rs:L1505:C0418
// ///

// platform.rs:L1506:C0419
// /// Contract: fires continuously during animated transitions (Android

// platform.rs:L1507:C0420
// /// `WindowInsetsAnimation` progress; on iOS the platform interpolates

// platform.rs:L1508:C0421
// /// the keyboard animation curve on frame ticks) and is exact at rest.

// platform.rs:L1511:C0422
// /// Sets the handler for the system back action (Android back

// platform.rs:L1512:C0423
// /// button/gesture; no source on iOS or desktop).

// platform.rs:L1515:C0424
// /// Declares whether the application would currently handle the system

// platform.rs:L1516:C0425
// /// back action (e.g. navigation depth > 0).

// platform.rs:L1519:C0426
// /// Requests that the soft keyboard be shown.

// platform.rs:L1522:C0427
// /// Requests that the soft keyboard be hidden.

// platform.rs:L1525:C0428
// /// Inform the operating system that the text input state has changed

// platform.rs:L1530:C0429
// /// Initialize the accessibility adapter with callbacks.

// platform.rs:L1533:C0430
// /// Provide a TreeUpdate to the accessibility adapter.

// platform.rs:L1536:C0431
// /// Inform the adapter of updated window bounds.

// platform.rs:L1544:C0432
// /// Renders the given scene to a texture and returns the pixel data as an RGBA image.

// platform.rs:L1545:C0433
// /// This does not present the frame to screen - useful for visual testing where we want

// platform.rs:L1546:C0434
// /// to capture what would be rendered without displaying it or requiring the window to be visible.

// platform.rs:L1553:C0435
// /// A renderer for headless windows that can produce real rendered output.

// platform.rs:L1556:C0436
// /// Render a scene and return the result as an RGBA image.

// platform.rs:L1563:C0437
// /// Render a scene to an offscreen target without reading the result back.

// platform.rs:L1564:C0438
// ///

// platform.rs:L1565:C0439
// /// This is the headless analogue of presenting a frame: it performs the

// platform.rs:L1566:C0440
// /// same CPU-side scene encoding and GPU submission as drawing to a real

// platform.rs:L1567:C0441
// /// window, but doesn't block on GPU completion or copy pixels back.

// platform.rs:L1570:C0442
// /// Returns the sprite atlas used by this renderer.

// platform.rs:L1574:C0443
// /// Type alias for runnables with metadata.

// platform.rs:L1575:C0444
// /// Previously an enum with a single variant, now simplified to a direct type alias.

// platform.rs:L1588:C0445
// /// This type is public so that our test macro can generate and use it, but it should not

// platform.rs:L1589:C0446
// /// be considered part of our public API.

// platform.rs:L1629:C0447
// // This cfg must match the `threaded_dispatcher` module's, which implements

// platform.rs:L1630:C0448
// // this method whenever it compiles.

// platform.rs:L1640:C0449
// /// Installs a nonblocking sink for unresolved grapheme clusters.

// platform.rs:L1642:C0450
// /// Get all available font names.

// platform.rs:L1644:C0451
// /// Get the font ID for a font descriptor.

// platform.rs:L1646:C0452
// /// Prewarm any system font caches needed to shape text.

// platform.rs:L1648:C0453
// /// Get metrics for a font.

// platform.rs:L1650:C0454
// /// Get typographic bounds for a glyph.

// platform.rs:L1652:C0455
// /// Get the advance width for a glyph.

// platform.rs:L1654:C0456
// /// Get the glyph ID for a character.

// platform.rs:L1656:C0457
// /// Get raster bounds for a glyph.

// platform.rs:L1658:C0458
// /// Rasterize a glyph.

// platform.rs:L1664:C0459
// /// Layout a line of text with the given font runs.

// platform.rs:L1666:C0460
// /// Returns the recommended text rendering mode for the given font and size.

// platform.rs:L1669:C0461
// /// Returns the dilation level to use for a glyph painted in the given color.

// platform.rs:L1805:C0462
// // Adapted from https://github.com/microsoft/terminal/blob/1283c0f5b99a2961673249fa77c6b986efb5086c/src/renderer/atlas/dwrite.cpp

// platform.rs:L1806:C0463
// // Copyright (c) Microsoft Corporation.

// platform.rs:L1807:C0464
// // Licensed under the MIT license.

// platform.rs:L1808:C0465
// /// Compute gamma correction ratios for subpixel text rendering.

// platform.rs:L1812:C0466
// // gamma = 1.0

// platform.rs:L1813:C0467
// // gamma = 1.1

// platform.rs:L1814:C0468
// // gamma = 1.2

// platform.rs:L1815:C0469
// // gamma = 1.3

// platform.rs:L1816:C0470
// // gamma = 1.4

// platform.rs:L1817:C0471
// // gamma = 1.5

// platform.rs:L1818:C0472
// // gamma = 1.6

// platform.rs:L1819:C0473
// // gamma = 1.7

// platform.rs:L1820:C0474
// // gamma = 1.8

// platform.rs:L1821:C0475
// // gamma = 1.9

// platform.rs:L1822:C0476
// // gamma = 2.0

// platform.rs:L1823:C0477
// // gamma = 2.1

// platform.rs:L1824:C0478
// // gamma = 2.2

// platform.rs:L1850:C0479
// /// Returns the texture kind for this atlas key.

// platform.rs:L1888:C0480
// /// The builder runs with the atlas locked and must not re-enter the same atlas.

// platform.rs:L1973:C0481
// /// A sprite atlas for windows without a GPU. It hands out uniquely identified

// platform.rs:L1974:C0482
// /// tiles without uploading any pixels, so glyph, SVG, and image painting can

// platform.rs:L1975:C0483
// /// run to completion in tests and headless platforms.

// platform.rs:L2072:C0484
// /// The texture this tile belongs to.

// platform.rs:L2074:C0485
// /// The unique ID of this tile within its texture.

// platform.rs:L2076:C0486
// /// Padding around the tile content in pixels.

// platform.rs:L2078:C0487
// /// The bounds of this tile within the texture.

// platform.rs:L2086:C0488
// // We use u32 instead of usize for Metal Shader Language compatibility

// platform.rs:L2087:C0489
// /// The index of this texture in the atlas.

// platform.rs:L2089:C0490
// /// The kind of content stored in this texture.

// platform.rs:L2155:C0491
// /// Identifies the input field registered through [`Window::handle_input`].

// platform.rs:L2156:C0492
// ///

// platform.rs:L2157:C0493
// /// This identity survives adapter replacement during repaint. Backends can

// platform.rs:L2158:C0494
// /// use it to detect a field change without restarting the keyboard session.

// platform.rs:L2261:C0495
// /// Ends a composition from inside an update, where [`Self::unmark_text`]

// platform.rs:L2262:C0496
// /// cannot borrow the app.

// platform.rs:L2277:C0497
// // Default to the start of the marked (composing) range.

// platform.rs:L2280:C0498
// // Walk backward from the caret looking for a line break. A change in

// platform.rs:L2281:C0499
// // the Y coordinate means we crossed into the previous visual line, so

// platform.rs:L2282:C0500
// // the line start is one position after the break point.

// platform.rs:L2296:C0501
// // No active composition — use the selection endpoint.

// platform.rs:L2330:C0502
// /// See [`InputHandler::set_selected_text_range`].

// platform.rs:L2340:C0503
// /// See [`InputHandler::element_bounds`].

// platform.rs:L2348:C0504
// /// See [`InputHandler::text_length_utf16`].

// platform.rs:L2368:C0505
// /// Checks eligibility against the current focus, including before the next frame is drawn.

// platform.rs:L2369:C0506
// ///

// platform.rs:L2370:C0507
// /// Unlike the legacy acceptance query, this fails closed when the window cannot

// platform.rs:L2371:C0508
// /// be updated and requires registration through `Window::handle_input`.

// platform.rs:L2383:C0509
// /// See [`InputHandler::prefers_ime_for_printable_keys`].

// platform.rs:L2384:C0510
// ///

// platform.rs:L2385:C0511
// /// This is not a pure delegation to the handler: while a multi-stroke binding is pending this

// platform.rs:L2386:C0512
// /// returns `false` regardless of the handler's preference, because the next printable key may

// platform.rs:L2387:C0513
// /// complete a binding whose prefix already bypassed the IME.

// platform.rs:L2391:C0514
// // The next printable key may complete a chord whose prefix bypassed the IME.

// platform.rs:L2398:C0515
// /// See [`InputHandler::text_input_configuration`].

// platform.rs:L2407:C0516
// /// See [`InputHandler::text_input_editable_range`].

// platform.rs:L2416:C0517
// /// A struct representing a selection in a text buffer, in UTF16 characters.

// platform.rs:L2417:C0518
// /// This is different from a range because the head may be before the tail.

// platform.rs:L2420:C0519
// /// The range of text in the document this selection corresponds to

// platform.rs:L2421:C0520
// /// in UTF16 characters.

// platform.rs:L2423:C0521
// /// Whether the head of this selection is at the start (true), or end (false)

// platform.rs:L2424:C0522
// /// of the range

// platform.rs:L2428:C0523
// /// GPUI's interface for native text input, IME composition, and selection.

// platform.rs:L2429:C0524
// /// Platform backends translate their native text protocols into these operations.

// platform.rs:L2430:C0525
// ///

// platform.rs:L2431:C0526
// /// Text offsets and ranges use UTF-16 code units unless stated otherwise.

// platform.rs:L2433:C0527
// /// Get the range of the user's currently selected text, if any

// platform.rs:L2434:C0528
// /// Corresponds to [selectedRange()](https://developer.apple.com/documentation/appkit/nstextinputclient/1438242-selectedrange)

// platform.rs:L2435:C0529
// ///

// platform.rs:L2436:C0530
// /// Return value is in terms of UTF-16 characters, from 0 to the length of the document

// platform.rs:L2444:C0531
// /// Get the range of the currently marked text, if any

// platform.rs:L2445:C0532
// /// Corresponds to [markedRange()](https://developer.apple.com/documentation/appkit/nstextinputclient/1438250-markedrange)

// platform.rs:L2446:C0533
// ///

// platform.rs:L2447:C0534
// /// Return value is in terms of UTF-16 characters, from 0 to the length of the document

// platform.rs:L2450:C0535
// /// Get the text for the given document range in UTF-16 characters

// platform.rs:L2451:C0536
// /// Corresponds to [attributedSubstring(forProposedRange: actualRange:)](https://developer.apple.com/documentation/appkit/nstextinputclient/1438238-attributedsubstring)

// platform.rs:L2452:C0537
// ///

// platform.rs:L2453:C0538
// /// range_utf16 is in terms of UTF-16 characters

// platform.rs:L2462:C0539
// /// Replace the text in the given document range with the given text

// platform.rs:L2463:C0540
// /// Corresponds to [insertText(_:replacementRange:)](https://developer.apple.com/documentation/appkit/nstextinputclient/1438258-inserttext)

// platform.rs:L2464:C0541
// ///

// platform.rs:L2465:C0542
// /// replacement_range is in terms of UTF-16 characters

// platform.rs:L2474:C0543
// /// Replace the text in the given document range with the given text,

// platform.rs:L2475:C0544
// /// and mark the given text as part of an IME 'composing' state

// platform.rs:L2476:C0545
// /// Corresponds to [setMarkedText(_:selectedRange:replacementRange:)](https://developer.apple.com/documentation/appkit/nstextinputclient/1438246-setmarkedtext)

// platform.rs:L2477:C0546
// ///

// platform.rs:L2478:C0547
// /// range_utf16 is in terms of UTF-16 characters

// platform.rs:L2479:C0548
// /// new_selected_range is in terms of UTF-16 characters

// platform.rs:L2489:C0549
// /// Remove the IME 'composing' state from the document

// platform.rs:L2490:C0550
// /// Corresponds to [unmarkText()](https://developer.apple.com/documentation/appkit/nstextinputclient/1438239-unmarktext)

// platform.rs:L2493:C0551
// /// Insert a platform-initiated paste at the current selection.

// platform.rs:L2494:C0552
// ///

// platform.rs:L2495:C0553
// /// Platforms that deliver paste as an input event rather than through an

// platform.rs:L2496:C0554
// /// application-defined action (e.g. the DOM `paste` event on web) call

// platform.rs:L2497:C0555
// /// this with the full clipboard contents. The default implementation

// platform.rs:L2498:C0556
// /// inserts only the plain-text portion of the item.

// platform.rs:L2505:C0557
// /// Get the bounds of the given document range in window coordinates.

// platform.rs:L2506:C0558
// /// Corresponds to [firstRect(forCharacterRange:actualRange:)](https://developer.apple.com/documentation/appkit/nstextinputclient/1438240-firstrect)

// platform.rs:L2507:C0559
// ///

// platform.rs:L2508:C0560
// /// This is used for positioning the IME candidate window

// platform.rs:L2516:C0561
// /// Returns selection rectangles in document order, in window coordinates.

// platform.rs:L2517:C0562
// ///

// platform.rs:L2518:C0563
// /// Return line or shaped-run fragments, not one rectangle per character. The

// platform.rs:L2519:C0564
// /// first and last rectangles contain the range's start and end respectively.

// platform.rs:L2520:C0565
// /// Empty means native selection geometry is unavailable; caret/IME geometry can

// platform.rs:L2521:C0566
// /// still be supplied by `bounds_for_range`.

// platform.rs:L2531:C0567
// /// Get the character offset for the given point in terms of UTF16 characters

// platform.rs:L2532:C0568
// ///

// platform.rs:L2533:C0569
// /// Corresponds to [characterIndexForPoint:](https://developer.apple.com/documentation/appkit/nstextinputclient/characterindex(for:))

// platform.rs:L2541:C0570
// /// Set the range of the user's currently selected text.

// platform.rs:L2542:C0571
// ///

// platform.rs:L2543:C0572
// /// This is the reverse data-flow direction from [`Self::selected_text_range`]:

// platform.rs:L2544:C0573
// /// platforms call it when the system text machinery moves the selection on the

// platform.rs:L2545:C0574
// /// application's behalf — e.g. the user drags a system selection handle or

// platform.rs:L2546:C0575
// /// invokes Select All from system UI (iOS `UITextInput setSelectedTextRange:`,

// platform.rs:L2547:C0576
// /// Android `InputConnection.setSelection`).

// platform.rs:L2548:C0577
// ///

// platform.rs:L2549:C0578
// /// range_utf16 is in terms of UTF-16 characters, from 0 to the length of the document

// platform.rs:L2558:C0579
// /// Get the bounds of the focused text element in window coordinates, if known.

// platform.rs:L2559:C0580
// ///

// platform.rs:L2560:C0581
// /// This is the pull counterpart to the [`PlatformWindow::update_ime_position`]

// platform.rs:L2561:C0582
// /// push: mobile platforms ask for the focused element's geometry when they

// platform.rs:L2562:C0583
// /// need it (e.g. to frame system text-interaction UI overlaid on the focused

// platform.rs:L2563:C0584
// /// element).

// platform.rs:L2568:C0585
// /// Get the length of the document in UTF-16 characters, if known.

// platform.rs:L2573:C0586
// /// Allows a given input context to opt into getting raw key repeats instead of

// platform.rs:L2574:C0587
// /// sending these to the platform.

// platform.rs:L2575:C0588
// /// TODO: Ideally we should be able to set ApplePressAndHoldEnabled in NSUserDefaults

// platform.rs:L2576:C0589
// /// (which is how iTerm does it) but it doesn't seem to work for me.

// platform.rs:L2582:C0590
// /// Returns whether this handler is accepting text input to be inserted.

// platform.rs:L2587:C0591
// /// The contiguous range of text, in UTF-16 code units, that platform text

// platform.rs:L2588:C0592
// /// input may read and edit around the current selection.

// platform.rs:L2589:C0593
// ///

// platform.rs:L2590:C0594
// /// Platforms that mirror document text into an IME-editable buffer clamp

// platform.rs:L2591:C0595
// /// the mirrored window to this range, so multi-step IME edit gestures

// platform.rs:L2592:C0596
// /// (word deletion, autocorrect rewrites, suggestion picks) cannot reach

// platform.rs:L2593:C0597
// /// content outside it. The range should contain the current selection;

// platform.rs:L2594:C0598
// /// when it cannot (a selection spanning a region boundary), platforms

// platform.rs:L2595:C0599
// /// degrade the mirrored IME context rather than widening the range.

// platform.rs:L2596:C0600
// /// `None` places no bound.

// platform.rs:L2605:C0601
// /// Returns whether printable keys should be routed to the IME before keybinding

// platform.rs:L2606:C0602
// /// matching when a non-ASCII input source (e.g. Japanese, Korean, Chinese IME)

// platform.rs:L2607:C0603
// /// is active. This prevents multi-stroke keybindings like `jj` from intercepting

// platform.rs:L2608:C0604
// /// keys that the IME should compose.

// platform.rs:L2609:C0605
// ///

// platform.rs:L2610:C0606
// /// Defaults to `false`. The editor overrides this based on whether it expects

// platform.rs:L2611:C0607
// /// character input (e.g. Vim insert mode returns `true`, normal mode returns `false`).

// platform.rs:L2612:C0608
// /// The terminal keeps the default `false` so that raw keys reach the terminal process.

// platform.rs:L2617:C0609
// /// Get this handler's preferences for platform text assistance.

// platform.rs:L2618:C0610
// ///

// platform.rs:L2619:C0611
// /// GPUI re-queries this every frame and forwards it to the platform window

// platform.rs:L2620:C0612
// /// only when it changes, so implementations must be cheap and may vary the

// platform.rs:L2621:C0613
// /// result with application state (e.g. with the cursor's position).

// platform.rs:L2631:C0614
// /// Platform text-assistance preferences for the focused text region.

// platform.rs:L2632:C0615
// ///

// platform.rs:L2633:C0616
// /// Returned by [`InputHandler::text_input_configuration`] and forwarded to the

// platform.rs:L2634:C0617
// /// platform whenever it changes; the platform maps the fields onto its native

// platform.rs:L2635:C0618
// /// input-session attributes (on web, DOM attributes of the hidden editable

// platform.rs:L2636:C0619
// /// element such as `autocorrect` and `enterkeyhint`).

// platform.rs:L2637:C0620
// ///

// platform.rs:L2638:C0621
// /// The default disables all text assistance and requests no particular action

// platform.rs:L2639:C0622
// /// key presentation.

// platform.rs:L2642:C0623
// /// Whether the platform may automatically correct entered text.

// platform.rs:L2644:C0624
// /// How software keyboards automatically capitalize entered text.

// platform.rs:L2646:C0625
// /// Whether software keyboards may offer word suggestions and spellcheck.

// platform.rs:L2648:C0626
// /// The action advertised on a software keyboard's confirm ("enter") key.

// platform.rs:L2652:C0627
// /// Automatic capitalization applied by software keyboards.

// platform.rs:L2655:C0628
// /// No automatic capitalization.

// platform.rs:L2658:C0629
// /// Capitalize the first letter of each word.

// platform.rs:L2660:C0630
// /// Capitalize the first letter of each sentence.

// platform.rs:L2662:C0631
// /// Capitalize every letter.

// platform.rs:L2666:C0632
// /// The action a software keyboard advertises on its confirm ("enter") key.

// platform.rs:L2667:C0633
// ///

// platform.rs:L2668:C0634
// /// This affects only how the key is presented (icon or label); pressing it is

// platform.rs:L2669:C0635
// /// still delivered as ordinary input.

// platform.rs:L2670:C0636
// ///

// platform.rs:L2671:C0637
// /// The variants are the HTML `enterkeyhint` attribute's value set

// platform.rs:L2672:C0638
// /// (<https://html.spec.whatwg.org/multipage/interaction.html#input-modalities:-the-enterkeyhint-attribute>),

// platform.rs:L2673:C0639
// /// which also maps onto Android's `IME_ACTION_*` constants and iOS's

// platform.rs:L2674:C0640
// /// `UIReturnKeyType`; [`TextInputAction::Unspecified`] means "emit no hint".

// platform.rs:L2677:C0641
// /// Let the platform choose its default presentation.

// platform.rs:L2680:C0642
// /// Inserting a line break.

// platform.rs:L2682:C0643
// /// Committing the field's value.

// platform.rs:L2684:C0644
// /// Navigating to the typed target.

// platform.rs:L2686:C0645
// /// Moving to the next field.

// platform.rs:L2688:C0646
// /// Moving to the previous field.

// platform.rs:L2690:C0647
// /// Executing a search.

// platform.rs:L2692:C0648
// /// Sending a message.

// platform.rs:L2696:C0649
// /// The variables that can be configured when creating a new window

// platform.rs:L2699:C0650
// /// Specifies the state and bounds of the window in screen coordinates.

// platform.rs:L2700:C0651
// /// - `None`: Inherit the bounds.

// platform.rs:L2701:C0652
// /// - `Some(WindowBounds)`: Open a window with corresponding state and its restore size.

// platform.rs:L2704:C0653
// /// The titlebar configuration of the window

// platform.rs:L2707:C0654
// /// Whether the window should be focused when created

// platform.rs:L2710:C0655
// /// Whether the window should be shown when created

// platform.rs:L2713:C0656
// /// The kind of window to create

// platform.rs:L2716:C0657
// /// Whether the window can be moved by the user. When `false`, the user cannot drag

// platform.rs:L2717:C0658
// /// the window (on macOS this sets `NSWindow.isMovable`, which also disables the

// platform.rs:L2718:C0659
// /// Window-menu tiling items); programmatic moves are still allowed.

// platform.rs:L2721:C0660
// /// Whether the application owns dragging of the (custom) titlebar, rather than

// platform.rs:L2722:C0661
// /// AppKit. Only has an effect on macOS.

// platform.rs:L2723:C0662
// ///

// platform.rs:L2724:C0663
// /// Set this to `true` for windows that draw their own titlebar and move the window

// platform.rs:L2725:C0664
// /// themselves via [`Window::start_window_move`]. It marks the whole content view as

// platform.rs:L2726:C0665
// /// app-owned titlebar content, so AppKit neither drags the window from the titlebar

// platform.rs:L2727:C0666
// /// nor delays titlebar clicks while disambiguating double-clicks (a delay first

// platform.rs:L2728:C0667
// /// observed on macOS 27). It is independent of `is_movable`, so such windows stay

// platform.rs:L2729:C0668
// /// user-movable (via their own drag) and keep the Window-menu tiling items enabled.

// platform.rs:L2730:C0669
// ///

// platform.rs:L2731:C0670
// /// Leave this `false` for windows that rely on AppKit's native titlebar dragging.

// platform.rs:L2734:C0671
// /// The minimum frame interval while inactive without sustained high-rate input.

// platform.rs:L2735:C0672
// ///

// platform.rs:L2736:C0673
// /// Defaults to approximately 30 fps. Set to `None` to disable this limit.

// platform.rs:L2737:C0674
// /// The longest applicable interval wins; mandatory platform presentations bypass all limits.

// platform.rs:L2740:C0675
// /// The minimum frame interval while the platform reports Low Power Mode.

// platform.rs:L2741:C0676
// ///

// platform.rs:L2742:C0677
// /// Defaults to approximately 30 fps. Set to `None` to disable this limit.

// platform.rs:L2743:C0678
// /// The longest applicable interval wins; mandatory platform presentations bypass all limits.

// platform.rs:L2746:C0679
// /// The minimum frame interval under serious or critical thermal pressure.

// platform.rs:L2747:C0680
// ///

// platform.rs:L2748:C0681
// /// Defaults to approximately 60 fps. Set to `None` to disable this limit.

// platform.rs:L2749:C0682
// /// The longest applicable interval wins; mandatory platform presentations bypass all limits.

// platform.rs:L2752:C0683
// /// Whether the window should be resizable by the user

// platform.rs:L2755:C0684
// /// Whether the window should be minimized by the user

// platform.rs:L2758:C0685
// /// The display to create the window on. If neither this nor `window_bounds` is set, the window

// platform.rs:L2759:C0686
// /// is created on the active window's display. Otherwise, it falls back to the primary display.

// platform.rs:L2762:C0687
// /// The appearance of the window background.

// platform.rs:L2765:C0688
// /// Application identifier of the window. Can by used by desktop environments to group applications together.

// platform.rs:L2768:C0689
// /// Window minimum size

// platform.rs:L2771:C0690
// /// Whether to use client or server-side decorations on X11 and Wayland.

// platform.rs:L2772:C0691
// /// The platform may ignore requests it cannot satisfy.

// platform.rs:L2775:C0692
// /// Icon image (X11 only)

// platform.rs:L2778:C0693
// /// Tab group name, allows opening the window as a native tab on macOS 10.12+. Windows with the same tabbing identifier will be grouped together.

// platform.rs:L2781:C0694
// /// Whether to render the window using the Display P3 color space on macOS.

// platform.rs:L2785:C0695
// /// The variables that can be configured when creating a new window

// platform.rs:L2798:C0696
// /// The titlebar configuration of the window

// platform.rs:L2802:C0697
// /// The kind of window to create

// platform.rs:L2806:C0698
// /// Whether the window should be movable by the user

// platform.rs:L2810:C0699
// /// Whether the application owns dragging of the (custom) titlebar (macOS only)

// platform.rs:L2817:C0700
// /// Whether the window should be resizable by the user

// platform.rs:L2821:C0701
// /// Whether the window should be minimized by the user

// platform.rs:L2834:C0702
// /// An image to set as the window icon (x11 only)

// platform.rs:L2853:C0703
// /// Represents the status of how a window should be opened.

// platform.rs:L2856:C0704
// /// Indicates that the window should open in a windowed state with the given bounds.

// platform.rs:L2858:C0705
// /// Indicates that the window should open in a maximized state.

// platform.rs:L2859:C0706
// /// The bounds provided here represent the restore size of the window.

// platform.rs:L2861:C0707
// /// Indicates that the window should open in fullscreen mode.

// platform.rs:L2862:C0708
// /// The bounds provided here represent the restore size of the window.

// platform.rs:L2873:C0709
// /// Retrieve the inner bounds

// platform.rs:L2882:C0710
// /// Creates window bounds centered on the given display, or the primary display if none is

// platform.rs:L2883:C0711
// /// provided.

// platform.rs:L2920:C0712
// /// The options that can be configured for a window's titlebar

// platform.rs:L2923:C0713
// /// The initial title of the window

// platform.rs:L2926:C0714
// /// Should the default system titlebar be hidden to allow for a custom-drawn titlebar? (macOS and Windows only)

// platform.rs:L2927:C0715
// /// Refer to [`WindowOptions::window_decorations`] on Linux

// platform.rs:L2930:C0716
// /// The position of the macOS traffic light buttons

// platform.rs:L2934:C0717
// /// The kind of window to create

// platform.rs:L2937:C0718
// /// A normal application window

// platform.rs:L2940:C0719
// /// A window that appears above all other windows, usually used for alerts or popups

// platform.rs:L2941:C0720
// /// use sparingly!

// platform.rs:L2944:C0721
// /// A parent-anchored, platform-native popup window for menus, comboboxes, context menus and

// platform.rs:L2945:C0722
// /// tooltips. Unlike [`WindowKind::PopUp`], it is positioned relative to a parent window.

// platform.rs:L2946:C0723
// ///

// platform.rs:L2947:C0724
// /// The popup's size comes from [`WindowOptions::window_bounds`], whose origin is ignored.

// platform.rs:L2948:C0725
// /// See [`popup::PopupOptions`] for the placement options. Platforms without a native

// platform.rs:L2949:C0726
// /// implementation reject it with [`popup::PopupNotSupportedError`].

// platform.rs:L2952:C0727
// /// A floating window that appears on top of its parent window

// platform.rs:L2955:C0728
// /// A Wayland LayerShell window, used to draw overlays or backgrounds for applications such as

// platform.rs:L2956:C0729
// /// docks, notifications or wallpapers.

// platform.rs:L2960:C0730
// /// A window that appears on top of its parent window and blocks interaction with it

// platform.rs:L2961:C0731
// /// until the modal window is closed

// platform.rs:L2965:C0732
// /// The appearance of the window, as defined by the operating system.

// platform.rs:L2966:C0733
// ///

// platform.rs:L2967:C0734
// /// On macOS, this corresponds to named [`NSAppearance`](https://developer.apple.com/documentation/appkit/nsappearance)

// platform.rs:L2968:C0735
// /// values.

// platform.rs:L2971:C0736
// /// A light appearance.

// platform.rs:L2972:C0737
// ///

// platform.rs:L2973:C0738
// /// On macOS, this corresponds to the `aqua` appearance.

// platform.rs:L2977:C0739
// /// A light appearance with vibrant colors.

// platform.rs:L2978:C0740
// ///

// platform.rs:L2979:C0741
// /// On macOS, this corresponds to the `NSAppearanceNameVibrantLight` appearance.

// platform.rs:L2982:C0742
// /// A dark appearance.

// platform.rs:L2983:C0743
// ///

// platform.rs:L2984:C0744
// /// On macOS, this corresponds to the `darkAqua` appearance.

// platform.rs:L2987:C0745
// /// A dark appearance with vibrant colors.

// platform.rs:L2988:C0746
// ///

// platform.rs:L2989:C0747
// /// On macOS, this corresponds to the `NSAppearanceNameVibrantDark` appearance.

// platform.rs:L2993:C0748
// /// The appearance of the background of the window itself, when there is

// platform.rs:L2994:C0749
// /// no content or the content is transparent.

// platform.rs:L2997:C0750
// /// Opaque.

// platform.rs:L2998:C0751
// ///

// platform.rs:L2999:C0752
// /// This lets the window manager know that content behind this

// platform.rs:L3000:C0753
// /// window does not need to be drawn.

// platform.rs:L3001:C0754
// ///

// platform.rs:L3002:C0755
// /// Actual color depends on the system and themes should define a fully

// platform.rs:L3003:C0756
// /// opaque background color instead.

// platform.rs:L3006:C0757
// /// Plain alpha transparency.

// platform.rs:L3008:C0758
// /// Transparency, but the contents behind the window are blurred.

// platform.rs:L3009:C0759
// ///

// platform.rs:L3010:C0760
// /// Not always supported.

// platform.rs:L3012:C0761
// /// The Mica backdrop material, supported on Windows 11.

// platform.rs:L3014:C0762
// /// The Mica Alt backdrop material, supported on Windows 11.

// platform.rs:L3018:C0763
// /// The text rendering mode to use for drawing glyphs.

// platform.rs:L3021:C0764
// /// Use the platform's default text rendering mode.

// platform.rs:L3024:C0765
// /// Use subpixel (ClearType-style) text rendering.

// platform.rs:L3026:C0766
// /// Use grayscale text rendering.

// platform.rs:L3030:C0767
// /// The options that can be configured for a file dialog prompt

// platform.rs:L3033:C0768
// /// Should the prompt allow files to be selected?

// platform.rs:L3035:C0769
// /// Should the prompt allow directories to be selected?

// platform.rs:L3037:C0770
// /// Should the prompt allow multiple files to be selected?

// platform.rs:L3039:C0771
// /// The prompt to show to a user when selecting a path

// platform.rs:L3043:C0772
// /// What kind of prompt styling to show

// platform.rs:L3046:C0773
// /// A prompt that is shown when the user should be notified of something

// platform.rs:L3049:C0774
// /// A prompt that is shown when the user needs to be warned of a potential problem

// platform.rs:L3052:C0775
// /// A prompt that is shown when a critical problem has occurred

// platform.rs:L3056:C0776
// /// Prompt Button

// platform.rs:L3059:C0777
// /// Ok button

// platform.rs:L3061:C0778
// /// Cancel button

// platform.rs:L3063:C0779
// /// Other button

// platform.rs:L3068:C0780
// /// Create a button with label

// platform.rs:L3073:C0781
// /// Create an Ok button

// platform.rs:L3078:C0782
// /// Create a Cancel button

// platform.rs:L3083:C0783
// /// Returns true if this button is a cancel button.

// platform.rs:L3089:C0784
// /// Returns the label of the button

// platform.rs:L3109:C0785
// /// The style of the cursor (pointer)

// platform.rs:L3114:C0786
// /// The default cursor

// platform.rs:L3118:C0787
// /// A text input cursor

// platform.rs:L3119:C0788
// /// corresponds to the CSS cursor value `text`

// platform.rs:L3122:C0789
// /// A crosshair cursor

// platform.rs:L3123:C0790
// /// corresponds to the CSS cursor value `crosshair`

// platform.rs:L3126:C0791
// /// A closed hand cursor

// platform.rs:L3127:C0792
// /// corresponds to the CSS cursor value `grabbing`

// platform.rs:L3130:C0793
// /// An open hand cursor

// platform.rs:L3131:C0794
// /// corresponds to the CSS cursor value `grab`

// platform.rs:L3134:C0795
// /// A pointing hand cursor

// platform.rs:L3135:C0796
// /// corresponds to the CSS cursor value `pointer`

// platform.rs:L3138:C0797
// /// A resize left cursor

// platform.rs:L3139:C0798
// /// corresponds to the CSS cursor value `w-resize`

// platform.rs:L3142:C0799
// /// A resize right cursor

// platform.rs:L3143:C0800
// /// corresponds to the CSS cursor value `e-resize`

// platform.rs:L3146:C0801
// /// A resize cursor to the left and right

// platform.rs:L3147:C0802
// /// corresponds to the CSS cursor value `ew-resize`

// platform.rs:L3150:C0803
// /// A resize up cursor

// platform.rs:L3151:C0804
// /// corresponds to the CSS cursor value `n-resize`

// platform.rs:L3154:C0805
// /// A resize down cursor

// platform.rs:L3155:C0806
// /// corresponds to the CSS cursor value `s-resize`

// platform.rs:L3158:C0807
// /// A resize cursor directing up and down

// platform.rs:L3159:C0808
// /// corresponds to the CSS cursor value `ns-resize`

// platform.rs:L3162:C0809
// /// A resize cursor directing up-left and down-right

// platform.rs:L3163:C0810
// /// corresponds to the CSS cursor value `nesw-resize`

// platform.rs:L3166:C0811
// /// A resize cursor directing up-right and down-left

// platform.rs:L3167:C0812
// /// corresponds to the CSS cursor value `nwse-resize`

// platform.rs:L3170:C0813
// /// A cursor indicating that the item/column can be resized horizontally.

// platform.rs:L3171:C0814
// /// corresponds to the CSS cursor value `col-resize`

// platform.rs:L3174:C0815
// /// A cursor indicating that the item/row can be resized vertically.

// platform.rs:L3175:C0816
// /// corresponds to the CSS cursor value `row-resize`

// platform.rs:L3178:C0817
// /// A text input cursor for vertical layout

// platform.rs:L3179:C0818
// /// corresponds to the CSS cursor value `vertical-text`

// platform.rs:L3182:C0819
// /// A cursor indicating that the operation is not allowed

// platform.rs:L3183:C0820
// /// corresponds to the CSS cursor value `not-allowed`

// platform.rs:L3186:C0821
// /// A cursor indicating that the operation will result in a link

// platform.rs:L3187:C0822
// /// corresponds to the CSS cursor value `alias`

// platform.rs:L3190:C0823
// /// A cursor indicating that the operation will result in a copy

// platform.rs:L3191:C0824
// /// corresponds to the CSS cursor value `copy`

// platform.rs:L3194:C0825
// /// A cursor indicating that the operation will result in a context menu

// platform.rs:L3195:C0826
// /// corresponds to the CSS cursor value `context-menu`

// platform.rs:L3199:C0827
// /// A clipboard item that should be copied to the clipboard

// platform.rs:L3202:C0828
// /// The entries in this clipboard item.

// platform.rs:L3206:C0829
// /// An error produced by [`Platform::read_from_clipboard_async`].

// platform.rs:L3207:C0830
// ///

// platform.rs:L3208:C0831
// /// Callers surface these failures to users, so the variants distinguish

// platform.rs:L3209:C0832
// /// conditions that call for different user-facing guidance.

// platform.rs:L3212:C0833
// /// The platform clipboard is not available in this context, e.g. the

// platform.rs:L3213:C0834
// /// browser does not expose the async clipboard API or the page is not a

// platform.rs:L3214:C0835
// /// secure context.

// platform.rs:L3216:C0836
// /// The platform refused access, e.g. the user declined the browser's

// platform.rs:L3217:C0837
// /// clipboard permission prompt or paste confirmation.

// platform.rs:L3219:C0838
// /// The clipboard contents could not be converted into a

// platform.rs:L3220:C0839
// /// [`ClipboardItem`].

// platform.rs:L3240:C0840
// /// Either a ClipboardString or a ClipboardImage

// platform.rs:L3243:C0841
// /// A string entry

// platform.rs:L3245:C0842
// /// An image entry

// platform.rs:L3247:C0843
// /// A file entry

// platform.rs:L3252:C0844
// /// Create a new ClipboardItem::String with no associated metadata

// platform.rs:L3259:C0845
// /// Create a new ClipboardItem::String with the given text and associated metadata

// platform.rs:L3269:C0846
// /// Create a new ClipboardItem::String with the given text and associated metadata

// platform.rs:L3278:C0847
// /// Create a new ClipboardItem::Image with the given image with no associated metadata

// platform.rs:L3285:C0848
// /// Concatenates together all the ClipboardString entries in the item.

// platform.rs:L3286:C0849
// /// Returns None if there were no ClipboardString entries.

// platform.rs:L3314:C0850
// /// If this item is one ClipboardEntry::String, returns its metadata.

// platform.rs:L3325:C0851
// /// Get the item's entries

// platform.rs:L3330:C0852
// /// Get owned versions of the item's entries

// platform.rs:L3374:C0853
// /// One of the editor's supported image formats (e.g. PNG, JPEG) - used when dealing with images in the clipboard

// platform.rs:L3377:C0854
// // Sorted from most to least likely to be pasted into an editor,

// platform.rs:L3378:C0855
// // which matters when we iterate through them trying to see if

// platform.rs:L3379:C0856
// // clipboard content matches them.

// platform.rs:L3380:C0857
// /// .png

// platform.rs:L3382:C0858
// /// .jpeg or .jpg

// platform.rs:L3384:C0859
// /// .webp

// platform.rs:L3386:C0860
// /// .gif

// platform.rs:L3388:C0861
// /// .svg

// platform.rs:L3390:C0862
// /// .bmp

// platform.rs:L3392:C0863
// /// .tif or .tiff

// platform.rs:L3394:C0864
// /// .ico

// platform.rs:L3396:C0865
// /// Netpbm image formats (.pbm, .ppm, .pgm).

// platform.rs:L3401:C0866
// /// Returns the mime type for the ImageFormat

// platform.rs:L3416:C0867
// /// Returns the file extension for this image format (without leading dot).

// platform.rs:L3431:C0868
// /// Returns the ImageFormat for the given mime type, including known aliases.

// platform.rs:L3439:C0869
// /// Non-canonical mime types that some producers use in the wild.

// platform.rs:L3440:C0870
// /// Unlike `mime_type()` which returns the single canonical form,

// platform.rs:L3441:C0871
// /// these are legacy or shortened variants we still need to recognize.

// platform.rs:L3451:C0872
// /// An image, with a format and certain bytes

// platform.rs:L3454:C0873
// /// The image format the bytes represent (e.g. PNG)

// platform.rs:L3456:C0874
// /// The raw image bytes

// platform.rs:L3458:C0875
// /// The unique ID for the image

// platform.rs:L3498:C0876
// // Convert from RGBA to BGRA.

// platform.rs:L3540:C0877
// /// An empty image containing no data

// platform.rs:L3545:C0878
// /// Create an image from a format and bytes

// platform.rs:L3554:C0879
// /// Get this image's ID

// platform.rs:L3559:C0880
// /// Use the GPUI `use_asset` API to make this image renderable

// platform.rs:L3570:C0881
// /// Use the GPUI `get_asset` API to make this image renderable

// platform.rs:L3581:C0882
// /// Use the GPUI `remove_asset` API to drop this image, if possible.

// platform.rs:L3586:C0883
// /// Check whether this image is present in GPUI's asset cache (loading or

// platform.rs:L3587:C0884
// /// loaded), without fetching it.

// platform.rs:L3593:C0885
// /// Convert the clipboard image to an `ImageData` object.

// platform.rs:L3614:C0886
// /// Get the format of the clipboard image

// platform.rs:L3619:C0887
// /// Get the raw bytes of the clipboard image

// platform.rs:L3625:C0888
// /// A clipboard item that should be copied to the clipboard

// platform.rs:L3628:C0889
// /// The text content.

// platform.rs:L3630:C0890
// /// Optional metadata associated with this clipboard string.

// platform.rs:L3635:C0891
// /// Create a new clipboard string with the given text

// platform.rs:L3643:C0892
// /// Return a new clipboard item with the metadata replaced by the given metadata,

// platform.rs:L3644:C0893
// /// after serializing it as JSON.

// platform.rs:L3650:C0894
// /// Get the text of the clipboard string

// platform.rs:L3655:C0895
// /// Get the owned text of the clipboard string

// platform.rs:L3660:C0896
// /// Get the metadata of the clipboard string, formatted as JSON

// platform.rs:L3671:C0897
// /// Compute a hash of the given text for clipboard change detection.
