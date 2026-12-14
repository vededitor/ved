# SCAP screen capture adapters

Rank 876 translates every production function and comment for Linux/Windows.
Enumeration filters windows out, retains display metadata, and creates owned
sources. Default-target startup begins capture and consumes the first frame to
measure stream dimensions, then rejects a missing or non-display target. A shared
atomic single-use claim transfers the already running native capturer to the
first stream; subsequent calls fail with the original diagnostic.

Each native capturer is an Owned/Drop resource. Stream publication precedes frame
capture, a dropped stream flips a real Arc-backed atomic cancellation flag, frame
errors log and halt capture, and the worker stops the capturer. All seven SCAP
frame variants preserve dimensions. Default-source metadata omits the label as
Rust does; stream metadata uses the selected display's dimensions and title.
Releasing an unclaimed default source stops/releases its capturer.

SCAP's native API and ui2's background/foreground scheduler are explicit required
adapter contracts. `CaptureApi` and `Capturer` require native callbacks; they do
not claim to implement Linux portals, Windows APIs or permission dialogs.
`Ui2Executor` consumes owned SourcesJob/StreamJob objects, runs their translated
worker bodies off the UI thread, and returns owned oneshot-like request handles.
The executor must retain early replies, propagate failed/canceled replies, publish
stream handles before invoking the worker frame loop, and marshal delivery to the
ui2 foreground thread. Request callbacks must implement one-shot take semantics
for owned stream results. There is no GPUI import or Rust UI implementation.
All native callbacks are static functions over explicitly owned handles, without
borrowed captures. API and callback contexts remain alive through real Arc clones.

The native bodies are testable independently from scheduling. Five behavior groups
cover filtering, all frame sizes, publication ordering, callback delivery/error
termination, cancellation and rejected receivers, deferred worker scheduling,
default-target dimensions/single-use behavior, and native error cleanup. Imported
fixtures exercise borrowed capturer reuse and rejected duplicate ownership.
