// SPDX-License-Identifier: Apache-2.0
module ioswindow

// Original production comments, in source order.

//! iOS Window implementation using UIWindow and UIViewController.

//!

//! iOS windows are fundamentally different from desktop windows:

//! - Always fullscreen (or split-screen on iPad)

//! - No title bar or window chrome

//! - Touch-based input

//! - Safe area insets for notch/home indicator

//!

//! The window is backed by a UIWindow containing a UIViewController

//! whose view hosts a CAMetalLayer.

/// Global storage for the current status bar style.

/// 0 = default (dark content), 1 = light content.

/// Accessed from the main thread only.

// Keep callback storage and native objects alive even if the callback

// synchronously closes the platform window.

/// Set the iOS status bar content style (light or dark text/icons).

///

/// This updates the stored style and asks the root view controller

/// to re-query `preferredStatusBarStyle`.

// This public free function predates explicit platform ownership.

// Keep its single-application behavior without making runtime events global.

// This callback also covers iOS 15/16, before UIKit's trait-registration API.

// Only the back-gesture recognizer uses this view as its delegate.

/// The UIWindow object

/// The UIViewController

/// The Metal-backed UIView

/// The hidden text input view for keyboard input

/// Current bounds in pixels

/// Scale factor

/// Input handler for text input

/// Callback for input events

/// Callback for active status changes

/// Callback for hover status changes (not really applicable on iOS)

/// Callback for resize events

/// Callback for move events (not applicable on iOS)

/// Callback for should close

/// Callback for hit test

/// Callback for close

/// Callback for appearance changes

/// Where the back gesture an element claimed started, while it runs.

/// Current mouse position (from touch)

/// Current modifiers

// Window construction can precede scene connection.

// Create the window on the main screen

// Create UIWindow

// Auto-resize the Metal view when the parent view changes size

// (e.g. rotation). UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight

// Enable user interaction on the Metal view for touch handling

// UIKit has no public API for the display's corner radius, but since

// iOS 26 a view filling the window with a container-concentric corner

// configuration resolves its radii to the display's. This only sets the

// layer's corner radius; without `masksToBounds` the Metal drawable is

// not clipped.

// Trackpad and mouse-wheel scrolling reaches UIKit apps only through a

// pan recognizer that accepts scroll types. With no allowed touch types

// it never claims finger touches, so those keep reaching `touchesBegan`

// and GPUI's own recognizer.

// SAFETY: `MetalView` implements `handleScroll:` and owns the recognizer.

// The leading-edge swipe is iOS's back gesture. The delegate lets it

// begin only when an element claims it; it then cancels the touches it

// took over, so GPUI's own recognizer abandons any pan it had started.

// SAFETY: `MetalView` implements `handleBackGesture:` and owns the recognizer.

// Make the window visible

// Create a hidden text input view for keyboard handling.

// Uses our custom GPUITextInputView which implements UIKeyInput

// so iOS actually routes keyboard text to us.

/// Delivers a UIKit touch through GPUI's platform-neutral touch API.

// GPUI timestamps delivery itself. Replaying UIKit's historical coalesced

// samples here would make them appear simultaneous and distort fling velocity.

/// Delivers one step of a trackpad or mouse-wheel scroll gesture.

/// Offers a starting back gesture to GPUI, returning whether an element

/// claimed it.

/// Delivers a step of a claimed back gesture.

/// Query the safe area insets from the UIView.

///

/// Returns `(top, bottom, left, right)` in logical points.

/// These represent the areas occupied by system UI (status bar,

/// home indicator, camera notch) that content should avoid.

/// Notify the window when its UIKit scene becomes active or inactive.

// Update stored bounds (in logical pixels, matching GPUI convention).

// Update the Metal layer's contentsScale so the drawable has the

// correct pixel dimensions.

/// Whether UIKit can resolve corner configurations, which arrived in iOS 26.

// iOS windows are always "maximized"

// iOS windows cannot be resized programmatically

// Would need to check UIKeyModifierFlags

// Hover isn't really applicable on iOS

// iOS apps don't have window titles

// Could adjust view background color

// iOS apps cannot be minimized

// iOS apps cannot be zoomed

// iOS apps are always fullscreen

// iOS handles IME positioning automatically
