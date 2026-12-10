// SPDX-License-Identifier: Apache-2.0
module scapcapture

// Original production comments, in source order.

//! Screen capture for Linux and Windows
/// Populates the receiver with the screens that can be captured.
///
/// `scap_default_target_source` should be used instead on Wayland, since `scap_screen_sources`
/// won't return any results.
/// Starts screen capture for the default target, and populates the receiver with a single source
/// for it. The first frame of the screen capture is used to determine the size of the stream.
///
/// On Wayland (Linux), prompts the user to select a target, and populates the receiver with a
/// single screen capture source for their selection.
/// Populates the sender with the screens available for capture.
// Due to use of blocking APIs, a new thread is used.
// Due to use of blocking APIs, a dedicated thread is used.
// Sender populated by single call to `ScreenCaptureSource::stream`.
// Provides the result of `ScreenCaptureSource::stream`.
// Callback for frames.
/// Starts screen capture on the default capture target, and populates the sender with the source.
// Due to use of blocking APIs, a dedicated thread is used.
// Note: support could be added for being called again after end of prior stream.
// Note that the actual frame output type may differ.
/// This is used by `get_screen_targets` and `start_default_target_screen_capture` to turn their
/// results into `Rc<dyn ScreenCaptureSource>`. They need to `Send` their capture source, and so
/// the capture source structs are used as `Rc<dyn ScreenCaptureSource>` is not `Send`.
/// Same motivation as `to_dyn_screen_capture_sources` above.
