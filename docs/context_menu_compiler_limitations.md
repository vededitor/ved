# Context menu: pinned V ownership lowering

The module uses the unmodified ownership compiler built from `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, binary SHA256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. `docs/ranks_56_58_60_toolchain.json` records the bootstrap and flags. No compiler patch, ownership suppression or unsafe block is introduced by this module.

The following source shapes are chosen to preserve actual cleanup, not just pass the static checker:

1. Production logic and owning returns use ordinary functions. Required `IClone`/`Drop` methods are tiny forwarders to ordinary implementations, avoiding imported-module method cleanup/return-metadata defects found in earlier batches.
2. Owning `Option` payloads use zero-or-one owner arrays. Native weak upgrades return fresh owner arrays and immediately pass them to consuming ordinary helpers with `defer { drop_owned(owners) }`. Each such helper has one owning array parameter.
3. `MenuCore` and `GeometryCore` explicitly clear shared-state descendants during final Arc destruction. Shared storage otherwise follows V's GC allocation policy and would retain native descendants beyond the final owner.
4. Read functions borrow complete owner structs. Negative controls use direct `borrowed := &owner` lifetimes; they do not rely on an accessor returning a nested view to establish a borrow that this compiler might miss.
5. A returned rebuilt menu remains a temporary owning aggregate. The fields retained by the live menu are explicitly cloned. Initial field-by-field move assignments passed checking and ordinary tests, but AddressSanitizer showed the rebuilt temporary's cleanup freeing the items array subsequently retained by the live menu. Cloning the retained owner fields gives the destination independently owned snapshots and allows the temporary to clean up all its fields. This lowering covers items, action context, end-slot action, key-context text, and content-focus handles; scalar/Copy fields remain copied.
6. Appending an owning child/item into a consumed aggregate through a local alias can produce a false moved-value diagnostic at the enclosing return. Small ordinary `menu_push_item` and `append_child` mutation functions preserve the same ownership transfer without that false inference.
7. Passing literal `none` directly to the function-pointer handler's `?u64` argument compiled to an incompatible Result-shaped C value. `no_focus() ?u64` provides the explicit Option return type and compiles correctly without any unsafe conversion.
8. Missing map entries must explicitly return `none`; implicit lifting of a plain map index returns a present zero value. `trigger_bounds` checks membership before lifting a copied `Bounds` into the Option. Geometry maps hold Copy values, so there are no owning map-guard aliases.

The full native command includes `-no-skip-unused -shared`. The former is necessary: `-shared` by itself can omit unreferenced bodies. The module's validation script also checks each primary mapped V symbol in the resulting library with `nm --defined-only`.
