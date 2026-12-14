# Audio pipeline translation

Rank 873 translates every production function and logic comment from
`crates/audio/src/audio_pipeline.rs` at source revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The adjacent `audio.rs` was read at the
same revision to confirm the 48 kHz stereo constants and the eight `Sound`
variants and asset filenames. A reverse-audio block therefore has 960 samples.

`Backend` supplies typed placeholders for CPAL, rodio, asset loading, echo
cancellation, and the GPUI executors. `Request`/`Reply` preserve each operation's
data and failure result. Native device enumeration returns acquired handles;
the translation wraps all of them in owners before searching or filtering, so
skipped devices and early errors still release them. A selected input is found
by enumerating microphone inputs, and a missing selection falls back to the
default. Windows default resolution performs the additional concrete-endpoint
lookup. Input options retain the source's sample-rate order, channel order, and
512-frame lower bound. Output APIs use the native default buffer size.

Every `Object` shares an `Arc` owning one native resource. Callback, source, and
task adapters consume their arguments and must retain them for the complete
native lifetime. In particular, `open_output` must retain `ErrorCallback` until
the stream closes; `wrap_reverse` must retain the mixer source and
`ReverseInspector`; `add_source` must retain the source until it finishes or its
mixer closes. The reverse inspector converts float samples to signed 16-bit
samples and sends each complete 10 ms block to the echo canceller.

`App` shares locked audio state. `DeviceInitTask.discover` runs on the background
executor, and its returned `DevicePublishTask.publish` runs on the app executor;
`run` is the serial convenience for deterministic adapters. Discovery marks the
global as initialized before scheduling, caches the result once, and refreshes
after publishing. `ErrorPoll.run` must run on the same app executor as other
application updates. Native error callbacks may run concurrently and use a
locked one-shot state: recoverable errors are ignored, the first fatal error
schedules one poll, and cancellation prevents a stale callback from closing a
replacement stream.

The source's `ensure_output_exists` return borrow is expressed as initialization
followed by `Audio.output_mixer['a]`, which explicitly borrows the same stored
mixer. This keeps mutable initialization and the shared return lifetime separate
while preserving ownership. Optional owning globals and device settings use
zero-or-one arrays, avoiding destructive option extraction through mutable
storage. The source cache clones shared buffered-source handles and survives
`end_call`; stream and task owners do not. Custom destructors explicitly release
their nested Arc owners.

Tests exercise cache reuse, settings persistence across stream reopening, native
input preferences, selected/default/Windows device lookup, filtered discovery,
echo sample conversion, recoverable/fatal errors, one-shot delivery, cancelled
old callbacks, sender destruction, failed stream creation, and final release of
every acquired native handle. These are deterministic adapter tests and do not
claim that a physical audio device was opened.
