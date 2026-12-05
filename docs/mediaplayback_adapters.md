# Audio and video playback translation

`mediaplayback` translates every production function and all 30 comment tokens
from the pinned `playback.rs`, including both macOS and other-platform paths.

Audio sources share a synchronized queue through `sync.arc.Arc`; diagnostics and
input latency use reference-counted atomic values. Source clones share packets
and counters. The ten-frame receive limit drops the oldest frames and records
queue depth, high-water depth, drops and underflows. The output callback preserves
partial buffers, remixes with the device's channel count, and runs reverse APM.
The input callback assembles ten-millisecond packets, resamples and processes them,
then attempts a nonblocking send. Transmission records capture-to-send latency.

The microphone channel has separate owned `FrameSender` and `FrameReceiver`
endpoints. Its buffer size is one, matching `futures-channel` 0.3.34: each sender
also has one reserved slot, so one active sender can queue two packets. Cloning a
sender creates a fresh reservation. A send beyond the shared buffer parks that
sender; each receive wakes one parked sender in FIFO order, including consuming
the queue entries of senders that have already been dropped. The final sender's
drop closes the stream after queued packets drain. Dropping the unique receiver
discards its queue and makes all remaining senders fail. Endpoint drops are
idempotent, including explicit release followed by normal scope cleanup.
The corresponding dependency behavior is defined in the
[futures-channel 0.3.34 implementation](https://docs.rs/futures-channel/0.3.34/src/futures_channel/mpsc/mod.rs.html).

`TransmitAudioJob` preserves the asynchronous native capture boundary.
`begin_capture_frame` consumes an `AudioCaptureRequest` with shared owners of the
source and timestamped packet; its returned native lease represents the pending
future. `poll_capture_frame` returns false while pending, true on completion, or an
error. The job keeps its own packet owner and does not receive another packet or
update its latency while that future remains pending. Completion and failure
release the request and packet before the next receive. Cancellation releases the
same request; the adapter must stop native work before dropping the owners it was
given. No adapter needs to retain a borrowed frame across calls.

`capture_local_video_track` returns an owned `LocalVideoCaptureTask`. Its first
pending request creates the native video source on the Tokio executor. The second
starts the screen-capture stream with an owned callback and capture-source clone.
The task polls these requests in order and creates the local track only after
the stream is ready. `new_video_source` and `start_capture` return request leases;
their corresponding poll functions return a retained result owner when ready.
The completed capture stream must retain its callback, and the local track must
retain the video source. Failure or cancellation releases pending requests and
owners. Tests check both pending boundaries, result transfer, cancellation, and
failure at each stage, including track creation after the stream is acquired.

`AudioBackend`, `DeviceBackend`, and `VideoBackend` declare the missing CPAL,
CoreAudio/CoreVideo, WebRTC/libyuv, LiveKit, GPUI executor, and capture operations.
The default placeholders return explicit unavailable errors. A native backend
must supply lease release callbacks and synchronized APM/mixer operations. Its
scheduler takes ownership of `AudioTask`, polls it until completion, and cancels
and drops it when the returned native task handle is released. Native streams
retain the supplied renderer callback, invoke it at realtime-audio priority, and
release it before closing the stream. Device notification callbacks must wake the
waiting job. The same contract applies to the background video conversion job
and screen-capture callback. The module itself owns packetization, task state,
queueing, filtering, reconfiguration, and result handling.

macOS conversion retains native pixel buffers directly or acquires a pool buffer,
locks its planes, delegates the libyuv conversion, and unlocks it. Plane storage is
owned staging memory in the adapter contract; unlocking writes it back to the
native buffer. On other platforms conversion allocates an owned byte array and
produces an `Arc<RenderImage>`. This initializes the array before the external
conversion writes it, avoiding the source's raw allocation optimization. Capture
preserves BGRx/RGBx dispatch and YUV strides; macOS capture transfers a retained
native owner. Remote macOS playback recreates its pool on dimensions changing and
suppresses the small black frame sent while screen sharing ends.

## Ownership compatibility with the current compiler

Validation uses unmodified upstream V with `-ownership -gc none`. Native buffers
and deferred conversion handles use zero-or-one arrays instead of optional
owners where the compiler's cleanup of an extracted optional native owner caused
a sanitizer-detected use-after-free. The arrays retain the same absence/presence
semantics and real Arc retain/release behavior; no compiler patch or unsafe
ownership escape is used.

A direct method returning a raw reference to a frame's sample array was accepted
by this compiler even when the caller attempted to return it from a local frame.
The exported `SamplesBorrow['a]` therefore carries an explicit frame lifetime and
a scoped Drop guard. Its borrowed view cannot escape the guard; the ownership
negative fixture verifies rejection. Native lease escape and moved frame inputs
have separate rejection fixtures. These checks demonstrate the tested paths;
they do not claim that the compiler proves every possible program safe.

Tests also check reference counts and weak-owner expiry across asynchronous audio
completion, failure, and cancellation. On this compiler, an anonymous callback's
owned parameters and a successful temporary `weak.upgrade() != none` expression
did not receive the same cleanup as named local owners. Mock callbacks therefore
transfer their request to a named consuming helper, while the transmitter keeps
its explicit packet owner. Tests inspect that owner while pending and require the
weak handle to expire afterward. Native adapters must likewise move received
owners into their pending request state or a named consuming helper.

Owned native results inside a loop/match branch also needed named consuming
helpers: otherwise the current compiler omitted cleanup of the original result
or the already-acquired stream on a later error. The video task extracts native
results and finishes track construction through those helpers. Exact native
release counts cover success, each error path, explicit cancellation, and scope
exit. Mock pending requests store callback owners in synchronized owned slots
and drain them explicitly when the native request lease is released. Remote
video frames pass through named consuming helpers as well, so small-frame skips
and pixel-pool creation failure release the original native owner. Stream tests
check pool replacement, conversion cancellation, image/native result transfer,
and final weak-owner expiry.

Behavior tests and sanitizer checks use deterministic native adapters. Hardware,
CoreAudio/CoreVideo, media codecs, and the live application executor are not linked
by this focused translation batch.
