module nativeviews

// Retained production comments from crates/gpui_macos/src/window/native_views.rs.
// Source line numbers refer to pinned Rust 1ee5d079.

// Rust L1
//! Composites platform views beneath a window's GPUI content.

// Rust L2
//!

// Rust L3
//! GPUI's focus decides which view receives keyboard input: the window's first

// Rust L4
//! responder is the native view whose handle GPUI has focused, and GPUI's own

// Rust L5
//! view otherwise. The overrides here keep AppKit from moving it anywhere else,

// Rust L6
//! except when the user clicks into a native view.

// Rust L7
//!

// Rust L8
//! A native view with keyboard input sees each key press first. GPUI is only

// Rust L9
//! offered a key ahead of it for a pending or reserved binding, and otherwise

// Rust L10
//! receives the keys that no view used, as AppKit passes them back up.

// Rust L43
/// The view GPUI has focused, which is the one that should be first responder.

// Rust L45
/// The view a mouse-down event is being delivered to, which may take

// Rust L46
/// first responder even though GPUI has not focused it yet.

// Rust L48
/// The view that was asked to take keyboard input and didn't. It isn't

// Rust L49
/// asked again until it takes keyboard input itself or GPUI's focus moves,

// Rust L50
/// and the GPUI view has keyboard input in its place.

// Rust L52
/// Set while first responder is being matched to GPUI's focus, so that

// Rust L53
/// the requests this makes don't each start matching it again.

// Rust L55
/// The mouse buttons, by number, whose presses went to a native view. GPUI

// Rust L56
/// was told of each press, and is owed its release.

// Rust L58
/// The keys, by key code, whose presses GPUI took ahead of a native view.

// Rust L59
/// Their releases are GPUI's too, and not the view's, which never saw them

// Rust L60
/// pressed.

// Rust L62
/// Whether the pointer is over a native view, which then sets the cursor.

// Rust L64
/// Whether a scene has been drawn since the pointer was last looked for.

// Rust L65
/// What is under a pointer that isn't moving can change with any scene.

// Rust L67
/// Set while the window routes a key equivalent between a native view and

// Rust L68
/// GPUI itself, so the GPUI view doesn't also handle it.

// Rust L70
/// Set while a key press is delivered to a native view, which can ask the

// Rust L71
/// window to perform the same key as an equivalent before it has decided

// Rust L72
/// whether to use it.

// Rust L74
/// The key equivalent GPUI was already offered once no view performed it.

// Rust L75
/// AppKit delivers it again as a key press, which must not reach GPUI twice.

// Rust L77
/// The views the last scene showed, from back to front.

// Rust L79
/// The color the window was last given behind its native views.

// Rust L89
/// The view's superview, which clips it to its element's content mask.

// Rust L91
/// Where the view was last placed, or `None` while it is hidden.

// Rust L95
/// Where a native view is shown, as `[x, y, width, height]` frames in points.

// Rust L98
/// The visible part of the view, in the window's content view.

// Rust L100
/// The whole view, in its container.

// Rust L105
/// Places a view with the given bounds and clip, both in device pixels

// Rust L106
/// from the top left of the GPUI view, whose frame is `gpui_frame`.

// Rust L107
/// Returns `None` if the clip leaves none of the view visible.

// Rust L118
// AppKit measures from the bottom left of the enclosing view.

// Rust L166
/// Returns whether GPUI is owed the release of `button`, which settles it.

// Rust L174
/// What `responder` is to the window whose own view is `gpui_view`.

// Rust L192
/// The attached view that contains `responder`, if it is a view inside one.

// Rust L193
///

// Rust L194
/// Attached views are assumed not to contain one another, which holds

// Rust L195
/// unless the app moves one after attaching it.

// Rust L200
// SAFETY: `responder` is a live object AppKit passed as a responder, and the

// Rust L201
// attached views are retained.

// Rust L241
// SAFETY: The window and both views are live, and attachments are dropped on

// Rust L242
// the main thread because `gpui::NativeView` is not `Send`.

// Rust L244
// AppKit would otherwise hand first responder to the window itself.

// Rust L252
/// Adds `view` beneath the window's GPUI view, hidden until a scene shows it.

// Rust L253
///

// Rust L254
/// # Safety

// Rust L255
///

// Rust L256
/// `view` must point to a live `NSView` that is not in another view hierarchy,

// Rust L257
/// and this must be called on the main thread.

// Rust L263
// SAFETY: The caller guarantees `view` is a live `NSView`.

// Rust L266
// SAFETY: The GPUI view is live and in the window's content view, and this

// Rust L267
// runs on the main thread. The window state is unlocked because AppKit calls

// Rust L268
// back into the window as its view hierarchy changes.

// Rust L295
/// The class of the view each native view is put inside.

// Rust L301
// Another copy of GPUI in this process has registered the class.

// Rust L304
// SAFETY: The function signature matches the selector's Objective-C signature.

// Rust L315
/// Keeps a key equivalent from the native view inside, which AppKit would

// Rust L316
/// otherwise offer it whether or not the view has keyboard input. The window

// Rust L317
/// offers key equivalents to the view that has keyboard input itself.

// Rust L322
/// Shows the scene's native view background behind the window's content.

// Rust L323
///

// Rust L324
/// A view's frame change reaches the screen a frame or two before the scene

// Rust L325
/// that moves its opening, so the opening briefly uncovers whatever is behind

// Rust L326
/// the views. That is the window's background, which is given the color the

// Rust L327
/// scene asks for. Presenting scenes in step with AppKit would close the gap,

// Rust L328
/// but costs every frame of a window that shows a native view.

// Rust L329
///

// Rust L330
/// The color stays until a scene without native views is drawn. The last

// Rust L331
/// view's opening is still on screen when the view goes, and would show the

// Rust L332
/// window's own black through it if the color went with the view.

// Rust L334
// The background of a transparent or blurred window is meant to show through.

// Rust L348
// SAFETY: The window is live for as long as its state.

// Rust L357
/// The background of an opaque window, which is black unless a native view asks for a color.

// Rust L363
/// What a scene changes about the window's attached views.

// Rust L366
/// Views to place somewhere new, or to hide for `None`.

// Rust L368
/// The views the scene shows, from back to front, if that order changed.

// Rust L372
/// Works out which attached views the scene moves, shows, hides, or restacks.

// Rust L378
// SAFETY: The GPUI view is live for as long as the window state.

// Rust L406
// The scene's native views are sorted by draw order, so the ones painted

// Rust L407
// later, which belong in front, come last.

// Rust L421
/// Applies a planned layout. The window state must be unlocked, because AppKit

// Rust L422
/// calls back into it when a view's frame or first responder changes.

// Rust L481
// SAFETY: The window and both views are live, and drawing runs on the main thread.

// Rust L490
// SAFETY: The GPUI view is live and in the content view, the comparison

// Rust L491
// function only reads `stacking`, which outlives the call, and sorting

// Rust L492
// reorders the subviews in place, so none of them leaves the window.

// Rust L508
// A view that GPUI focused while it was hidden can take keyboard input now.

// Rust L512
/// The order to give the content view's subviews.

// Rust L515
/// The containers of the views the scene shows, starting with the one painted last.

// Rust L518
/// The subviews as they are ordered now, from the back. Those that aren't

// Rust L519
/// native views keep their places among themselves and their side of the

// Rust L520
/// GPUI view.

// Rust L525
/// How far forward a subview belongs, with greater values in front.

// Rust L531
// Shown views sit above hidden ones, in the scene's order.

// Rust L536
// A view the app put in front of GPUI's content stays there.

// Rust L539
// Other views, such as the blur behind a translucent window, stay

// Rust L540
// at the back.

// Rust L551
// SAFETY: `apply_layout` passes a `Stacking` that outlives the sort.

// Rust L563
/// What has, or is asking for, a window's keyboard input.

// Rust L566
/// The window itself, which has it when no view does.

// Rust L568
/// The view GPUI draws its own content in.

// Rust L570
/// An attached native view, or a view inside it.

// Rust L572
/// A view GPUI didn't attach, such as a control the app or AppKit put in

// Rust L573
/// the titlebar. GPUI's focus says nothing about those.

// Rust L577
/// The native view GPUI has focused.

// Rust L581
/// Whether it is on screen. A view can be focused before it is shown, and

// Rust L582
/// stays focused when it is hidden.

// Rust L584
/// Whether it was asked to take keyboard input and didn't.

// Rust L588
/// A view keyboard input is moved to so that it matches GPUI's focus.

// Rust L595
/// Where keyboard input should move so that it matches GPUI's focus, or `None`

// Rust L596
/// to leave it with `current`.

// Rust L607
// A hidden view can't take keyboard input until it is shown, and a view

// Rust L608
// that declined it would only decline again.

// Rust L614
/// Whether `requested` may take keyboard input from `current` when AppKit or

// Rust L615
/// the view itself asks.

// Rust L616
///

// Rust L617
/// `clicked` is the native view a mouse press is being delivered to.

// Rust L618
/// `voice_over_reaches_it` is whether VoiceOver is on and `requested` is a

// Rust L619
/// native view on screen, which is where its cursor can go. A hidden view

// Rust L620
/// asking for keyboard input is a page script, VoiceOver or not.

// Rust L629
// AppKit offers the GPUI view keyboard input on every press inside it.

// Rust L630
// While GPUI's focus stays on a native view, taking it and handing it

// Rust L631
// straight back would make the native view lose and regain keyboard

// Rust L632
// input, so it is refused. A press that moves GPUI's focus does so

// Rust L633
// first, and is accepted.

// Rust L638
// Web views ask for keyboard input on their own, such as when a page

// Rust L639
// script focuses its window. Only GPUI's focus, a click, or VoiceOver's

// Rust L640
// cursor may move it.

// Rust L650
/// Records the view GPUI has focused and gives it keyboard input.

// Rust L663
/// Makes the window's first responder match the view GPUI has focused.

// Rust L664
///

// Rust L665
/// A responder that is neither the window, the GPUI view, nor inside an

// Rust L666
/// attached view is left with keyboard input, such as a control the app or

// Rust L667
/// AppKit put in the titlebar. GPUI's focus says nothing about those.

// Rust L669
// The window is asked to move first responder, and reconciles again as it

// Rust L670
// does. This call sees to whatever those requests leave.

// Rust L674
// One request gives keyboard input to the view GPUI has focused, and a

// Rust L675
// second returns it to the GPUI view if that view declined. Nothing takes

// Rust L676
// a third, so a responder that never settles can't keep this going.

// Rust L685
/// Asks the window to make the view GPUI has focused first responder, and

// Rust L686
/// returns whether there was anything to ask for.

// Rust L688
// SAFETY: The window and views are live, and this runs on the main thread. The

// Rust L689
// window state is unlocked for `makeFirstResponder:` because AppKit calls back

// Rust L690
// into it synchronously, and the target is retained in case that detaches it.

// Rust L717
/// Returns first responder to the GPUI view if it is inside `view`.

// Rust L718
///

// Rust L719
/// # Safety

// Rust L720
///

// Rust L721
/// All three objects must be live, and this must be called on the main thread

// Rust L722
/// without the window state locked.

// Rust L739
// SAFETY: The function signatures match the selectors' Objective-C signatures.

// Rust L761
// SAFETY: The function signatures match the selectors' Objective-C signatures.

// Rust L778
/// GPUI windows subclass either `NSWindow` or `NSPanel`.

// Rust L780
// SAFETY: `this` is a live window.

// Rust L789
/// Asks GPUI which native view, if any, a point in window coordinates reaches.

// Rust L794
// AppKit can hit-test while the state is locked for another call into it.

// Rust L808
/// Lets mouse events that GPUI routes to a native view fall through to it.

// Rust L810
// SAFETY: `this` is the live GPUI view, whose state outlives it.

// Rust L812
// AppKit can ask while the view is being torn down, after its state

// Rust L813
// has gone and it has left its superview.

// Rust L828
/// Notes which native view a mouse-down is headed for while AppKit delivers it,

// Rust L829
/// which is the only time a native view may take first responder on its own, and

// Rust L830
/// offers GPUI a key press ahead of the native view that would receive it.

// Rust L831
///

// Rust L832
/// GPUI is also given the mouse-down, which reaches nothing behind the view but

// Rust L833
/// lets the window's own content notice a press outside it.

// Rust L835
// SAFETY: `this` is a live GPUI window and `event` a live `NSEvent`.

// Rust L871
// The view with keyboard input is sent the change, and GPUI isn't,

// Rust L872
// though what GPUI draws can depend on the modifiers held.

// Rust L890
// GPUI knows where its own content leaves a native view uncovered,

// Rust L891
// but not what else AppKit has in front of the view there.

// Rust L902
// GPUI was told of the press, so it is told of the release too, or

// Rust L903
// it would go on treating the button as held.

// Rust L927
// GPUI goes first, so that focus it moves in response, such as a dismissed

// Rust L928
// popover restoring focus, doesn't take keyboard input back from the view.

// Rust L937
/// The native view that AppKit delivers a mouse press at this position to, if

// Rust L938
/// it delivers it to one.

// Rust L939
///

// Rust L940
/// # Safety

// Rust L941
///

// Rust L942
/// `window` must be a live GPUI window, and the window state must be unlocked,

// Rust L943
/// because hit-testing calls back into the GPUI view.

// Rust L949
// SAFETY: The caller guarantees that `window` is live, and its views are live

// Rust L950
// while they are in it.

// Rust L956
// The view around the content view holds the titlebar's controls too.

// Rust L957
// It has no superview, so it is asked in the window's coordinates.

// Rust L969
/// Notes whether the pointer is over a native view, and has AppKit rebuild the

// Rust L970
/// GPUI view's cursor rectangles when that changes.

// Rust L983
// SAFETY: The window and the GPUI view are live, and events are sent on the main

// Rust L984
// thread. The state is unlocked in case AppKit rebuilds the rectangles at once,

// Rust L985
// which calls back into the view.

// Rust L991
/// Notes that a scene was drawn, after which [`check_pointer_after_frame`]

// Rust L992
/// looks for the pointer again.

// Rust L995
// A scene that shows no view can only take the pointer off one.

// Rust L999
/// Looks again for whether the pointer is over a native view, if a scene was

// Rust L1000
/// drawn since it last moved: something GPUI drew may now be under it, or

// Rust L1001
/// may have gone from over the view.

// Rust L1002
///

// Rust L1003
/// This runs after a frame, not as its scene is drawn, because finding what

// Rust L1004
/// is under the pointer calls back into the window.

// Rust L1015
// SAFETY: The window is live for as long as its state, and frames are

// Rust L1016
// drawn on the main thread.

// Rust L1021
/// Whether a native view sets the cursor, because the pointer is over it.

// Rust L1022
///

// Rust L1023
/// The GPUI view lies over every native view, so its own cursor would

// Rust L1024
/// otherwise replace the one the native view chooses.

// Rust L1030
// SAFETY: `this` is a live GPUI window and `responder` is null or a live responder.

// Rust L1036
// The state is locked while a window is still being set up, before it has native views.

// Rust L1069
// AppKit reports success even when the view declines to become first

// Rust L1070
// responder, which leaves the window itself with keyboard input.

// Rust L1091
// GPUI records a view that took keyboard input as focused when it follows.

// Rust L1092
// If it could not, such as while the window's focus is disabled, this takes

// Rust L1093
// first responder back so the two never disagree. Anything else that moved

// Rust L1094
// first responder away from the view GPUI has focused is undone too, such as

// Rust L1095
// AppKit handing it to the window itself, or a full screen transition

// Rust L1096
// restoring it to the GPUI view. A view that declined keyboard input isn't

// Rust L1097
// asked again, and the GPUI view takes it.

// Rust L1103
/// Returns the key press `event` describes, if a native view would receive it.

// Rust L1104
///

// Rust L1105
/// # Safety

// Rust L1106
///

// Rust L1107
/// `window` must be a live GPUI window and `event` a live `NSEvent`.

// Rust L1113
// SAFETY: The caller guarantees that `window` and `event` are live.

// Rust L1123
// AppKit can move first responder without asking the window, such as when

// Rust L1124
// the responder leaves the view hierarchy. The press belongs to the view

// Rust L1125
// GPUI has focused, so first responder is returned to it before routing.

// Rust L1146
/// Records whether GPUI took the press of a key ahead of the native view,

// Rust L1147
/// which decides where the key's release goes.

// Rust L1161
/// Returns a change of modifiers for GPUI to hear of, if a native view has

// Rust L1162
/// keyboard input and GPUI hasn't heard of this change.

// Rust L1163
///

// Rust L1164
/// # Safety

// Rust L1165
///

// Rust L1166
/// `window` must be a live GPUI window and `event` a live `NSEvent`.

// Rust L1172
// SAFETY: The caller guarantees that `window` and `event` are live.

// Rust L1196
/// Offers GPUI a key press that a native view has not seen, and returns whether GPUI used it.

// Rust L1214
/// Dispatches a key press that no native view used, and returns whether GPUI used it.

// Rust L1215
///

// Rust L1216
/// This skips the input method handling a key press gets when the GPUI view

// Rust L1217
/// has keyboard input, because the native view has already done its own.

// Rust L1222
/// Dispatches input in GPUI, and returns whether GPUI used it.

// Rust L1232
/// Lets the native view with keyboard input perform a key equivalent before GPUI.

// Rust L1233
///

// Rust L1234
/// AppKit otherwise asks the views in an order that doesn't depend on which

// Rust L1235
/// one has keyboard input, so that view is asked here, and the containers of

// Rust L1236
/// the native views keep AppKit's own search out of them.

// Rust L1242
// SAFETY: `this` is a live GPUI window and `event` a live `NSEvent`.

// Rust L1267
// The rest of the window is asked next, such as a control in the titlebar.

// Rust L1275
// No view performed it. For a web view that means the page has already

// Rust L1276
// seen the key and left it, since a web view claims every key equivalent

// Rust L1277
// the first time and sends back the ones its page doesn't use.

// Rust L1283
/// The attached view that first responder is, or is inside.

// Rust L1284
///

// Rust L1285
/// # Safety

// Rust L1286
///

// Rust L1287
/// `window` must be a live GPUI window.

// Rust L1293
// SAFETY: The caller guarantees that `window` is live.

// Rust L1300
/// Gives GPUI a key press that came back up the responder chain unused.

// Rust L1302
// SAFETY: `this` is a live GPUI window and `event` a live `NSEvent`.

// Rust L1321
// The window's own handling of an unused key press is to beep.

// Rust L1325
/// Whether the window is routing the current key equivalent itself.

// Rust L1332
/// Whether assistive technology should treat the GPUI view as focused, which

// Rust L1333
/// it isn't while a native view has keyboard input.

// Rust L1342
// SAFETY: The window is live for as long as its state.

// Rust L1347
/// Tells the accessibility adapter whether the GPUI view is first responder,

// Rust L1348
/// which the window does not report correctly while that is changing.

// Rust L1365
// SAFETY: `this` is the live GPUI view, whose state outlives it.

// Rust L1371
// The state is locked while the window is still being set up.

// Rust L1378
// A native first responder consumes modifier changes, so GPUI may have missed

// Rust L1379
// some. GPUI can be in the middle of an update here, so report them afterwards.

// Rust L1414
// SAFETY: `this` is the live GPUI view, whose state outlives it.

// Rust L1424
// Keyboard input is leaving GPUI, so an unfinished composition ends here,

// Rust L1425
// as it would in a native text view.
