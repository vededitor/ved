# DAP protocol conversions

This port translates rank 636, `crates/dap/src/proto_conversions.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob `051f1c21cb3ec1acb4ce6341b289c951b91906b3`. The completed map covers all 40 source declarations (including the two trait declarations and the generic vector implementation) and all ten comments.

## Behavior

All scope, variable, source, checksum, stack-frame, module-ID, module, output-event, completion, and thread fields are converted locally. Enum mappings and raw integer discriminants were checked against the pinned `crates/proto/proto/debugger.proto`; native field widths were checked against the exact `dap-types` revision in the pinned workspace manifest. In particular, module numbers are `u32`, thread IDs are signed `i64`, most DAP references are `u64`, and the output-event wire coordinates are `u32`.

The source's lossy behavior is preserved. Source vectors and checksums become empty protobuf lists when absent, and decode to present lists even when empty. Unrecognized optional enum integers disappear for source/scope/output metadata. An absent or unrecognized completion type defaults to `Method` and returns a present native type; the original TODO about this behavior remains next to the conversion. The wire enum deliberately has no completion value 18; custom color is 19. Output-event coordinates narrow modulo 2^32 and widen on decode. Telemetry and future output categories map to the wire Unknown category.

Module decoding reports the source's distinct outer-ID and inner-ID errors. The protobuf checksum accessor's unspecified/default value reaches the source's unreachable branch, which remains a panic. Source-only variable presentation/declaration metadata, source adapter data, stack module/presentation metadata, and output data/location metadata are discarded exactly where the Rust conversion discards them. Existing clone operations on frame names, output text, and completion text remain explicit.

## Ownership

Records, sum payloads, optional values, and vectors own their storage and are consumed by conversion. Results own their transferred or copied strings and recursively converted collections. The generic vector conversion reverses the consumed input storage once and pops each payload in original order into an exactly reserved result; converter invocation remains forward and each element moves once. The associated Rust ProtoType/Output types become explicit V type parameters and typed synchronous conversion functions. Converter callbacks are never retained.

The current compiler rejects a direct transfer from recursively nested `Option<Vec<Source>>` with a duplicate moved-child diagnostic. The two recursive Source converters therefore consume and release the input owner, construct the result through scoped borrows, and explicitly copy its string storage. This retains the consuming API and prevents borrowed storage from escaping, at the cost of extra copies compared with the Rust moves. A dedicated negative fixture verifies that the consumed recursive source cannot be reused.

The public source APIs return owned values. Internal borrows remain scoped to the conversion call; no borrowed getter is added. The current compiler does not reject every reference escape through an inferred-owner struct getter, so this port does not advertise such a lifetime guarantee. There are no erased native interfaces or unsafe ownership-admission constructors in this pure-data module. The fallible module decoder has its own `!Module` entrypoint; generic vector helpers take infallible converters, matching the Rust vector implementation’s `Output = T` bound.

## Missing sibling types

The local native and protobuf records are typed stand-ins for `dap-types` and the generated client protobuf model. Wire encoding/decoding remains the sibling protobuf service's responsibility. The two metadata shapes which this source only discards (`serde_json::Value` and `VariablePresentationHint`) are represented by owned opaque JSON strings; the conversion does not inspect or interpret them. The `unsupported` native enum values represent future variants handled by the Rust non-exhaustive match branches.

## Validation

Behavior groups cover exact wire values, optional presence, recursive sources and checksums, deliberate field loss, both module-ID errors, output-coordinate narrowing, completion defaults, and forward generic conversion order. Imported ownership controls reject moved records, moved recursive sources, and moved vectors, with a separate legal borrow/move control. The production gate compiles every declaration and runs behavior and positive controls normally and with ASan/UBSan, using unmodified upstream V 0.5.3 at `a941386592e1b408545ec158177e374dc485da0e` with `-ownership -gc none`.

A safe integration example is:

```v
import dapprotoconversions as dap

value := dap.Thread{id: -7, name: 'worker'.to_owned()}
wire := value.to_proto()
restored := dap.thread_from_proto(wire)
assert restored.id == -7
assert restored.name == 'worker'
```
