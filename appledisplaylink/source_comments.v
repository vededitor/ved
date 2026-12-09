// Original logic and API comments retained with exact source provenance.
// V-specific ownership and boundary explanations are next to the implementation.
module appledisplaylink

// SAFETY: `NSObject` has no subclassing requirements.
// The callback may drop its `DisplayLink`, which calls `invalidate`
// and releases the link's strong reference to `self`.
// SAFETY: `NSObject`'s `init` is its designated initializer.
/// A main-run-loop `CADisplayLink` shared across Apple platforms (macOS 14+ and
/// iOS/iPadOS).
///
/// Unlike `CAMetalDisplayLink`, `CADisplayLink` only paces frames: the renderer
/// acquires drawables from `CAMetalLayer` and presents them immediately instead
/// of queuing them for a `targetPresentationTimestamp` several refreshes ahead.
/// Starts delivering vsync ticks on the main run loop in common modes using
/// the `CADisplayLink` returned by `create(target, selector)`.
/// Creates a `CADisplayLink` registered on the main run loop in common
/// modes, initially paused until [`Self::set_paused`] resumes it.
// SAFETY: `MainThreadMarker` confines `Self` to the main thread, and
// the main run loop outlives the link.
/// Starts delivering vsync ticks for the main display on iOS/iPadOS.
// SAFETY: `DisplayLink::new` supplies a target implementing `selector`.
/// Whether the owner currently permits display-link ticks (e.g. visible and
/// not inside a synchronous transaction draw).
/// Whether GPUI asked for a frame since the current tick began.
/// Whether GPUI has presented since the previous tick began.
/// Demand-driven `CADisplayLink` frame state shared with GPUI's frame waker so
/// that waking a paused link does not need to acquire a platform window lock.
///
/// The link is created once when the window opens and pauses after any tick in
/// which GPUI neither presented nor asked for another frame, so an idle window
/// receives no callbacks.
/// Whether an input-triggered draw can present immediately without
/// presenting more than once in the current refresh interval.
/// Ends a tick, pausing the link if GPUI neither presented nor asked for
/// another frame while it ran. Returns whether it paused.
