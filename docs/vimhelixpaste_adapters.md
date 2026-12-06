# Helix paste translation boundaries

Both production functions are translated. `RegisterProvider.read_register`
represents the missing Vim global register service; its return transfers an
owned register to the transaction. `UnavailableRegisters` returns `none`, the
source's explicit no-register path. Tests inject a provider and verify that a
read-only editor never calls it.

`Editor` is a continuous UTF-8 buffer adapter with byte selections. It implements
the source-required right/line-start/line-end movement, stable simultaneous
insertions, and before/after anchor mapping. Native display wrapping, folded
text, excerpts, undo grouping, GPUI contexts and actual action/visual-mark
recorders are not connected. Counters retain their call sequencing; production
hosts can bind the same operations to their editor service. This module does
not claim to reproduce unrelated display-map algorithms.

The selected register and count use consuming `take` behavior. Text, clipboard
metadata and edit strings own their storage; mutable editor/provider references
borrow only for the call. The V implementation preserves linewise mode,
clipboard zipping, repetition, empty-line behavior, read-only ordering and the
source's clip-at-line-ends state. All original comments are retained in
`source_comments.v`.
