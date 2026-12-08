module macosdisplaylink

// Original production comments, retained with pinned Rust line numbers.
// Rust line 1
// //! Frame pacing for macOS windows.
// Rust line 2
// //!
// Rust line 3
// //! On macOS 14 and later a window is paced by its view's `CADisplayLink`
// Rust line 4
// //! ([`gpui_apple::display_link::DisplayLink`]). Earlier systems use the shared
// Rust line 5
// //! `CVDisplayLink` registry described below ([`WindowFrameSource`]).
// Rust line 6
// //!
// Rust line 7
// //! CVDisplayLink has no safe teardown: `CVDisplayLinkStop` merely flags the
// Rust line 8
// //! link's io thread to exit "soon" and returns immediately, and there is no
// Rust line 9
// //! way to learn when (or whether) a final output callback has finished. Two
// Rust line 10
// //! crash classes came from ignoring this:
// Rust line 11
// //!
// Rust line 12
// //! * releasing the link after `stop` let the still-running io thread read the
// Rust line 13
// //!   freed link's internals (segfault in `CVHWTime::reset`, fixed by leaking
// Rust line 14
// //!   the link in #32116);
// Rust line 15
// //! * releasing the dispatch source that the output callback dereferenced via
// Rust line 16
// //!   its context pointer let a straggler callback read freed memory (segfault
// Rust line 17
// //!   in `dispatch_source_merge_data`, Sentry issue ZED-7XR).
// Rust line 18
// //!
// Rust line 19
// //! Instead of leaking one link and one source per teardown (and teardown
// Rust line 20
// //! happens on every resize tick, activation, and occlusion change), we keep a
// Rust line 21
// //! single immortal `CVDisplayLink` per display in a static registry and have
// Rust line 22
// //! windows subscribe to it:
// Rust line 23
// //!
// Rust line 24
// //! * Links are created lazily and never released, so the release race cannot
// Rust line 25
// //!   occur. The output callback's context is the display id (an integer, not
// Rust line 26
// //!   a pointer), and the only memory the callback dereferences is the static
// Rust line 27
// //!   registry, so a straggler callback after `stop` is a harmless no-op.
// Rust line 28
// //! * Each window owns one dispatch source for the life of the window. On
// Rust line 29
// //!   window close it is removed from the registry under the lock (making it
// Rust line 30
// //!   unreachable from the callback), cancelled, and genuinely released.
// Rust line 31
// //! * A display's link runs iff it has subscribers; windows never start or
// Rust line 32
// //!   stop links directly, so interleaved starts/stops of windows sharing a
// Rust line 33
// //!   display cannot conflict.
// Rust line 34
// //!
// Rust line 35
// //! One tradeoff of immortal entries: a link created for a given
// Rust line 36
// //! `CGDirectDisplayID` is reused forever, including after the display is
// Rust line 37
// //! unplugged and one reappears with the same id, or after mode/refresh-rate
// Rust line 38
// //! changes. `CVDisplayLink` looks up display timing dynamically, so a cached
// Rust line 39
// //! link keeps pacing correctly; if that ever proves untrue the fix is to
// Rust line 40
// //! also refresh entries from a display-reconfiguration callback, not to
// Rust line 41
// //! release links (which would reintroduce the teardown race).
// Rust line 42
// //!
// Rust line 43
// //! Lock ordering: the output callback runs on the link's io thread and takes
// Rust line 44
// //! the registry lock, possibly while holding CVDisplayLink-internal locks. To
// Rust line 45
// //! avoid a lock cycle through those (undocumented) internals, we never call a
// Rust line 46
// //! CoreVideo function while holding the registry lock. Registry mutations and
// Rust line 47
// //! link start/stop happen on the main thread only, which keeps the `running`
// Rust line 48
// //! flag and the link's actual state consistent without holding the lock
// Rust line 49
// //! across the calls.
// Rust line 50
// //!
// Rust line 51
// //! `std::sync::Mutex` rather than `parking_lot` is deliberate: on macOS it is
// Rust line 52
// //! currently backed by `os_unfair_lock`, whose priority donation resolves
// Rust line 53
// //! inversions between the high-priority io thread and the main thread. (That
// Rust line 54
// //! is a std implementation detail, not a guarantee; if it changes, the cost
// Rust line 55
// //! is added latency under contention, not incorrectness.)
// Rust line 101
// // SAFETY: Both fields wrapping raw pointers are refcounted handles to
// Rust line 102
// // thread-safe objects that are valid on any thread: `sys::DisplayLink` to a
// Rust line 103
// // CoreVideo object, and each subscriber's `DispatchRetained<DispatchSource>`
// Rust line 104
// // to a GCD object (which the display's io thread really does use, calling
// Rust line 105
// // `merge_data` from the output callback). All mutation of the entry itself
// Rust line 106
// // is serialized by the registry lock.
// Rust line 113
// // Proceeding past poison is safe here (the map's invariants hold after
// Rust line 114
// // any partial mutation), and panicking instead would abort the process
// Rust line 115
// // when this is reached from the extern "C" output callback.
// Rust line 136
// // Instant cannot be constructed from Mach ticks, so sample both clock domains.
// Rust line 140
// // SAFETY: CoreVideo owns this timestamp for the lifetime of the callback.
// Rust line 164
// /// Maps a CoreVideo host timestamp using a paired clock sample.
// Rust line 165
// ///
// Rust line 166
// /// Invalid timestamps or clock conversions fall back to callback receipt time.
// Rust line 199
// // Created outside the registry lock; see the lock ordering note above.
// Rust line 217
// // If an entry appeared since the check above, dropping `new_link`
// Rust line 218
// // is safe: a never-started link has no io thread, so releasing it
// Rust line 219
// // doesn't race.
// Rust line 227
// // Entries are never removed, so an entry observed above cannot
// Rust line 228
// // have disappeared while subscriptions stay on the main thread.
// Rust line 241
// // Clone the refcounted handle so the CVDisplayLinkStart call can
// Rust line 242
// // happen after the lock is released.
// Rust line 289
// // A final output callback can still fire after this returns; it finds
// Rust line 290
// // no subscribers for this display and does nothing.
// Rust line 295
// /// A per-window source of frame requests, paced by the display the window is
// Rust line 296
// /// on. The wrapped dispatch source coalesces vsync ticks from the display's
// Rust line 297
// /// io thread and invokes `callback(data)` on the main queue.
// Rust line 315
// // Resume before this source can ever be dropped: destroying a
// Rust line 316
// // suspended dispatch source is undefined behavior (#50875).
// Rust line 358
// // Unsubscribing makes this source unreachable from the output
// Rust line 359
// // callback, so unlike before (ZED-7XR) it is safe to actually release
// Rust line 360
// // it. Cancelling first guarantees the event handler never runs again;
// Rust line 361
// // its context points at the window's native view, which may be
// Rust line 362
// // deallocated after this.
// Rust line 368
// //! Derived from display-link crate under the following license:
// Rust line 369
// //! <https://github.com/BrainiumLLC/display-link/blob/master/LICENSE-MIT>
// Rust line 370
// //! Apple docs: [CVDisplayLink](https://developer.apple.com/documentation/corevideo/cvdisplaylinkoutputcallback?language=objc)
// Rust line 461
// // A pointer to the current timestamp. This represents the timestamp when the callback is called.
// Rust line 463
// // A pointer to the output timestamp. This represents the timestamp for when the frame will be displayed.
// Rust line 465
// // Unused
// Rust line 467
// // Unused
// Rust line 469
// // A pointer to app-defined data.
// Rust line 496
// /// Apple docs: [CVDisplayLinkCreateWithCGDisplay](https://developer.apple.com/documentation/corevideo/1456981-cvdisplaylinkcreatewithcgdisplay?language=objc)
// Rust line 526
// /// Apple docs: [CVDisplayLinkStart](https://developer.apple.com/documentation/corevideo/1457193-cvdisplaylinkstart?language=objc)
// Rust line 535
// /// Apple docs: [CVDisplayLinkStop](https://developer.apple.com/documentation/corevideo/1457281-cvdisplaylinkstop?language=objc)
