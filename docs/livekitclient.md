# LiveKit client wrappers (`livekitclient`)

This module translates rank 671, `crates/livekit_client/src/livekit_client.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (source blob `fbad39880b3f82a3c53f4a2044e03ca3d8004703`). The inventory covers all 566 source lines, 43 production functions, all four source comment tokens, 22 supported event variants, and the unsupported-event logging/drop branch. The comments on Tokio statistics remain beside `Room.stats_task`.

## Implemented behavior

`connect` passes the supplied URL, token, and application TLS configuration to the Tokio adapter, awaits its connection, creates an unbounded event channel, and starts the conversion worker on the GPUI background executor. The room retains that worker's unique cancellation handle and its audio stack. The forwarding worker converts each SDK event, preserves array order, ignores a closed destination's send errors, and keeps receiving until the SDK stream closes. Unsupported events are logged and discarded. Subscription failure intentionally drops the SDK error payload, as in the Rust source; the participant and track SID remain in the converted event.

All room, participant, track, and publication accessors call their corresponding SDK boundary. Returned participant/publication maps retain independent shared handles. `ParticipantIdentity` and `TrackSid` are string aliases, preserving string equality, hashing, and ordering while remaining distinct API names. The four connection-quality values and local/remote participant, publication, audio, and video variants are converted explicitly.

Microphone publication captures the track before publishing with the microphone source and default codec. Screen sharing publishes with the screenshare source and VP8. The Linux-only Wayland path retains its failure receiver, stop signal, and feed task. Dropping the returned screen stream first sets its stop flags and then releases the feed task and capture resources. Unpublish, mute, unmute, and enable changes call Tokio adapters; mute/unmute/enable tasks transfer ownership to the runtime's detach operation. `get_stats` awaits the SDK future directly, while `stats_task` clones the room handle and schedules the operation specifically on Tokio.

## Ownership and task contract

`Resource` owns one native token. Its `drop()` invokes the supplied release operation once. SDK `Handle` values contain `sync.arc.Arc[Resource]`; explicit `clone()` shares the native allocation, while by-value parameters transfer ownership. Wrapper accessors borrow their receiver. `Handle.borrow_native['a]` returns a named-lifetime borrow that cannot outlive its handle. No native SDK handle, task, stream, or callback owner is marked `Copy`.

The consuming conversion entry points build their result through borrowed helpers, cloning shared handles and owned value payloads before dropping the input. This preserves the same final SDK allocation ownership while avoiding the current compiler's premature cleanup of fields moved directly into a sum literal. Unique native tokens use explicit mutable transfer guards: the old guard becomes inert and the returned guard is the sole active owner. Capture scopes and awaited tasks have explicit deferred cleanup so errors release every remaining stream, track, and task. Final-release tests cover both the original and converted values, including nested connection/speaker lists and returned maps.

`Task[T]` is a unique owner. `await_task(task)` consumes it and transfers its single completed result to the caller; `detach_task(task)` consumes it and transfers its native cancellation token to the runtime. Dropping an unfinished task must cancel it and destroy its captured values. Releasing a completed task must free its completed task storage without cancelling unrelated work. A native task's `poll` callback must return its result only once. Pending polls carry no value, and a ready poll carries exactly one value.

V's selected native runtime bridge expresses the Rust async methods as cooperative result-returning functions. The host must invoke them in a cancellable executor context; each task's `wait_io` yields to that executor and reports cancellation as an error. This unwinds the V owner scopes and releases unfinished native work. It must not busy-wait or block the GUI thread. Captures passed to Tokio and background scheduling callbacks are owned values, never borrowed function-local pointers. A scheduler must retain those captures until completion or cancellation. The typed callback tables themselves contain only function pointers and are copyable.

Runtime join errors use `TaskFailure{kind: .runtime}` and retain their original message. SDK publication errors receive the source's `publishing a track` or `unpublishing a track` context. The explicit `!Task`/`!` return on scheduling entry points also reports an unavailable native runtime; an installed runtime should schedule the same infallible task creation that GPUI/Tokio provides in Rust.

## Missing external modules

`Sdk`, `Tokio`, `Playback`, `AppContext`, and the channel/stream types are typed integration boundaries for the LiveKit SDK, GPUI, Tokio, audio settings, TLS configuration, native capture/playback, and futures channels. Their defaults report named errors or panic for an unavailable infallible accessor. They do not claim that a network connection or media device exists. Native adapters must provide thread-safe SDK access, runtime scheduling, cancellation, event-stream polling, owned channel endpoints, and native-resource release. `NativeDisconnected.reason` carries the SDK disconnect reason's `as_str_name()` result.

`SessionStats`, `RtcStats`, and `RemoteVideoFrame` own opaque native payloads because this selected source only re-exports those external types. `play_remote_video_track` delegates to the playback boundary. The Linux capture implementation and the playback implementation are outside this source file; this module preserves their ownership contracts and all wrapper orchestration.

## Validation

The source inventory is checked by `scripts/audit_after600_batch2.py`. Focused behavior tests cover final Arc release, unique-task cancellation and detach, borrowed SDK accessors, microphone/video options, mutation routing, Tokio statistics, Wayland stop/feed cleanup, event payload/order/drop behavior, continued reception after send errors, connect/TLS/background routing, and error-path media cleanup. Imported fixtures contain a successful borrow/clone/move example and rejected handle moves, task moves, and escaping native borrows.

Run the common gate with the latest unmodified managed compiler:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_after600_batch2.py build/upstream --module livekitclient --sanitizers --output build/livekitclient_after600_gate.json
```

The gate records the actual compiler version and revision and uses `-ownership -gc none -no-skip-unused`. The adapters in the behavior tests are deterministic native-boundary fixtures; they do not establish end-to-end network, device, or GUI integration. Validation results are recorded by the common batch receipt after execution.
