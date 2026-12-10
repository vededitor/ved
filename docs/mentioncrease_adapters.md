# Mention crease (rank 841)

The consuming builders and render operation preserve sanitized labels, the
outlined compact button, accent toggling, current buffer font, line-height minus
one pixel, muted icon, repeated two-second opacity animation and image-tooltip
precedence. The result is an owned UI2 render description. Its callbacks retain
owned capture data; clicks keep a weak workspace reference and do nothing after
the last workspace owner dies. Animation uses the UI2 host's pulsating easing
between 0.4 and 0.8. Rust UI/GPUI is not imported.

Mention routing covers file/symbol/selection positions, directories, threads,
skills, migrated rules and URLs. The non-openable variants deliberately do
nothing, as in Rust. Migrated rules always show their toast first. Local projects
open an existing editable skill file. Remote projects read the local filesystem
and open an independent read-only Markdown buffer; unreadable files do nothing.
Embedded skills also open a local buffer. These buffers never enter the project
buffer store, and Markdown lookup is scheduled without delaying display.
The title uses the parent folder or `skill`. Thread lookup chooses the native
agent when metadata exists and otherwise falls back to session opening.

The UI2 host supplies the native workspace, editor, language lookup, agent-skills
helpers, filesystem, thread metadata and project entry methods. Each missing
operation fails explicitly. Buffer handles share an actual Arc resource;
EditorHandle retains its buffer. Native implementations must marshal the methods
onto their UI thread and respect the documented asynchronous language request.
Native windows/filesystem operations are not invoked by the focused tests.

All fifteen production functions and eighteen original comment tokens are mapped.
Tests cover rendering and consumed builders, weak expiry, URI branches, local vs
remote/builtin skills, read-only construction order, thread routing and tooltip
precedence. The shared controlcharacters module provides the completed label
replacement logic and its documented immutable-input ownership adaptation.
