# Native view example

The port retains the exact HTML pages and background reporter JavaScript as
embedded assets. V implements palette focus save/restore, keyboard and pointer
listeners, the eight-key history, sidebar clamps, web-view visibility, page
switching, computed-color parsing and the complete element tree locally.

`Host` exposes the missing WebKit/Objective-C, GPUI compositor, application and
font-loader operations. A native attachment must run them on the macOS main
thread, install the reporter class once with the supplied sender ivar and method
selector, register its `background` script handler, decode native C strings with
lossy UTF-8 semantics, and drive `poll_backgrounds` when the owned task wakes.
Rendering consumes the typed `Element` tree and routes its action values into
`Example.handle`. Native operations default to explicit missing-service errors.

`NativeObject` clones share an Arc and release the native handle once. Trees
retain their native view and focus handles, so they remain valid for the frame.
The reporter and task share a synchronized mailbox; dropping the receiver closes
delivery, while late native callbacks can safely own a remaining sender. This
makes the source's retained sender lifetime explicit instead of relying on a
leaked Box. Platform integration is still required to open a live WKWebView.
