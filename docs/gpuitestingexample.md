# GPUI testing example

The production portion of the upstream example is translated, including its self-subscription,
increment/decrement actions, owned task handles, detached reloads, weak asynchronous updates,
focus handle cloning, complete styled render hierarchy, key bindings, and platform startup.
Inline Rust tests are excluded; independent V tests exercise the same observable behavior.

`Counter` owns an `arc.Arc` state, reference-counted focus token, and `Drop` subscription. Task
queue entries hold `arc.Weak` state references. A dropped task handle cancels pending work;
detaching preserves it. Dropped counters cannot be revived by queued tasks. State counters use
atomic shared storage so callback ownership remains explicit without unsafe pointer aliases.

`ApplicationHost` is the placeholder for font setup and native/WebAssembly window creation.
It receives owned view/focus values and typed window/key-binding descriptions. `Element`
preserves the complete UI hierarchy and styling; a native renderer must draw it and route
actions to `Counter.dispatch`. `TaskQueue` is a deterministic implementation of the missing
GPUI executor boundary, allowing all source-local asynchronous callback logic to run.
