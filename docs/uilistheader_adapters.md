# List header, rank 989

All consuming builders, optional slots, disclosure state/shape, selected and focus decorations, density-specific height, inset spacing, and component previews are translated. The owned Element tree describes the same outer group, label container, disclosure, end slot, and hover overlay. Comfortable density uses 1.25 rem and other densities use 1.75 rem unless an explicit height is supplied. Dock borders only apply when a focus option is present.

Rendering consumes the ListHeader. Label and disclosure event handlers share actual `arc.Arc[ToggleCallback]` owners, with owned capture data and a noncapturing invocation function. Slots move into their resulting tree. A UI2 renderer consumes that tree, resolves semantic colors/spacing, and delivers click events through the supplied Ui2Host. The hover slot remains an absolute right-aligned child visible on the list_header group hover. No Rust UI dependency is imported.

The source production comments are retained in source_comments.v and all functions, including the three preview groups, are mapped. Tests inspect the layout decisions and execute both shared callback entry points; they do not claim native drawing validation.
