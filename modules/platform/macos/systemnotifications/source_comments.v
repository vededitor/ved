// SPDX-License-Identifier: Apache-2.0
module systemnotifications

// Original production comments from the pinned Rust source.
//! System notifications through the `UNUserNotificationCenter` API.
//!
//! Everything here runs lazily: nothing touches the notification center (and
//! so nothing can trigger the authorization prompt or the framework's
//! not-in-a-bundle abort) until the application posts a notification or
//! registers a response callback.
//!
//! Notification-center calls can synchronously wait for the macOS service.
//! A single worker owns the center so those waits never block the UI, while
//! preserving the order of posting and dismissing notifications.
/// The center's `delegate` property is weak; keeping the delegate retained
/// here keeps response handling alive for the app's lifetime.
// UserNotifications aborts outside an app bundle. Checking the bundle
// does not contact the notification service.
// Install the delegate before returning so a response delivered right
// after registration (e.g. the click that launched the app) has
// somewhere to go. Setting the delegate doesn't wait on the
// notification service, unlike the calls handled by the worker.
// The caller may stop waiting without cancelling the operation.
// Responses arrive from the delegate on an arbitrary thread; this task
// hands them to the registered callback on the main thread.
// Take the callback out for the call: it may re-enter the
// platform (e.g. to dismiss the notification it was told
// about) or replace itself.
/// The union of every action set registered so far. Categories are shared
/// by notifications with identical actions because macOS replaces the
/// entire registered set whenever a category is added.
// SAFETY: when non-null, `error` is a valid `NSError` for the
// duration of the callback.
// A nil trigger delivers immediately. Reusing the tag as the request
// identifier makes a newer notification for the same tag replace the
// older one.
// SAFETY: when non-null, `error` is a valid `NSError` for the
// duration of the callback.
// SAFETY: `NSObject` has no subclassing requirements and
// `NotificationResponseDelegate` does not implement `Drop`.
// Called when the user activates a delivered notification, possibly on
// a non-main thread; the channel hop hands the response to the
// foreground task holding the receiver.
// The other well-known identifier, `UNNotificationDismissActionIdentifier`,
// is only delivered for categories opting into dismiss callbacks,
// which we never request.
// Without this, macOS suppresses banners while the app is frontmost.
// Posting is the application's decision; whether the app is focused is
// its criterion to apply, not the platform's.
// SAFETY: `NSObject`'s `init` is its designated initializer.
