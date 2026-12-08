# Inline input boundaries

The rank 850 port implements thirteen production functions. Child entities,
callbacks, language handles and render captures use shared owners; subscriptions
and pending tasks have consuming native leases. Taking input state transfers
these owners, and taking its confirmation task removes that task from the state.

Each native subscription retains its own InputEventHandler, so a taken state
whose subscription remains alive keeps its original change callback when a
replacement input is active. V implements callback sequencing, history-index reset,
draft restoration, preview truncation/highlighting, block-height changes and
reveal decisions. A callback may remove or replace pending state. Confirm stores
only a returned task into a still-present state; a change callback replaces the
preview task, including clearing it when no new task is returned.

The Host supplies GPUI single-line editors, text/focus operations, subscriptions,
buffer snapshots and block operations. Insertion uses flex style below the given
anchor, height one and priority zero. Removal uses fit autoscroll; replacement
does not itself request autoscroll. Snapshot anchors preserve text positions.
The render command copies player colors, retains native syntax/status identity, clones the
complete text style and initializes remaining native EditorStyle fields to their
defaults. Preview colors and resolved syntax highlights are implemented here.

The public pending-state projection owns its read data and a retained input
handle because optional borrowed projections are not reliably checked by the
current compiler. Native rendering and event-loop attachment remain integration
work. Resource-count assertions and sanitizer tests cover view/closure survival,
callback replacement, insertion failure and task/subscription destruction.
