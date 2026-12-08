# Browser platform (#448)

The translation implements WebGPU probing and WebGL2 fallback, canvas cleanup,
single-window lifecycle, launch completion/failure, callback replacement,
platform constants and unsupported operations, cursor mapping and restoration,
clipboard MIME filtering, partial-read behavior, and browser-error classification.
Original source comments are retained in `source_comments.v`.

`BrowserBindings` supplies typed calls into browser objects, WebDispatcher,
WebTextSystem, WebWindow, FetchHttpClient, and WgpuContext. Its handles are owning
Arc-backed native leases with explicit clone and release. GPU promise and
clipboard blob operations are awaited completion boundaries: the native binding
must drive them on the browser executor. Clipboard `begin` is a separate call
made synchronously before awaiting results, preserving browser user activation.
The standalone tests exercise these boundaries with deterministic native fixtures;
they do not instantiate a real browser or GPU.

Cursor listeners own shared visibility/style atoms and retain the browser binding.
Native listener registration consumes the callback and must retain it until its
returned event-listener lease is dropped. Window owners share lifecycle and active
window state, so destruction prevents reopening and clears the active handle.
Browser-only no-ops and unsupported errors follow the original source.

V result/option nesting is represented by concrete `Maybe*` result payloads.
Native image format recognition and decoding must use the documented MIME and
byte types. The host must preserve the original GUI thread affinity; atomics
protect shared scalar state but do not make browser objects thread-safe.
