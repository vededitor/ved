# Key dispatch translation (rank 147)

Source: `crates/gpui/src/key_dispatch.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. The map records all 36 production
function bodies and all 76 production comment entries. Inline test modules are
excluded; original integration examples are retained with their V equivalents
explained in `source_comments.v`.

## Translated behavior

The port retains node/context/view stacks, active-node restoration, focus and
view ancestry, subtree reuse, ID relocation, node truncation, listener transfer,
action deduplication and ordering, unavailable-default-action filtering,
context/precedence filtering, pending sequences, shortest-to-longest replay
selection, recursive mismatched-prefix handling and timeout flushing. Reused
listener arrays move their entries out of the previous frame; they retain
shared callback identities and leave the source node's listeners empty.

All source-local dispatch decisions live in this module. `Services` is a typed
boundary for missing GPUI Keymap and ActionRegistry methods: construct an action,
find bindings for an action/input, and find possible continuation bindings.
The callback must implement the existing keymap's predicate/precedence rules
and see live keymap updates. The translation performs the source's shadowing
checks against the first highest-priority returned binding. An unconnected
service fails explicitly; only action construction failures are intentionally
silenced, matching the source.

## Ownership

`DispatchTree`, input arrays and dispatch results own their collections.
`dispatch_key`, `flush_dispatch` and service/tree construction consume inputs.
The tree destructor explicitly clears and frees its owned arrays/maps and
releases the retained service Arc; V custom Drop replaces default field cleanup.
Getter and filter methods borrow; `node` returns an explicit `&'a DispatchNode`
borrow tied to its tree. `active_node` returns a receiver-backed borrow. Rust
Rc callbacks and retained services become real `sync.arc.Arc` owners. A listener
clone retains the same owned callback state, and `invoke` borrows that state
and the event while mutably borrowing the runtime. Window/App/event payloads
are typed integration placeholders rather than unsafe raw pointers.

The external callback interfaces carry owned state strings and typed requests.
Native GPUI integration must supply actual action identities, events and runtime
behavior. Tests supply a small keymap fixture; the module does not claim that
its fixture replaces GPUI's full predicate parser.

## Validation

Unmodified V 0.5.2 at `23a9611d80cba890032708cc9743e115eca3b13e` compiles every
production declaration with `-ownership -W -gc none -no-parallel -cc gcc
-no-skip-unused -shared`. Five behavior groups cover frame/tree reuse and paths,
pending sequences/replay/timeouts, action precedence/filtering, Arc callback
sharing, and release of shared services/callbacks when a tree leaves scope. Ownership fixtures reject reuse of a service consumed by `new_tree`
and returning a node borrow from a local tree; their paired positive control
uses a real service clone and a node borrow within its owner's lifetime.

The five behavior groups also pass AddressSanitizer with `detect_leaks=0`.
The address check covers invalid accesses/frees; it does not certify leak freedom.
