# REPL toolbar menus

The translation implements all five source functions and each local callback:
visibility/project gating, selected-line versus selection actions, all kernel
execution states, launch/setup buttons, kernel discovery requests, assignment
with conditional ipykernel installation, and dropdown action routing. Dropdown
state is fetched again when opened, matching the live source callback.

`Services` supplies missing session/store/editor/native operations. Its missing
implementation returns explicit errors. The application supplies current
`Context` snapshots and mounts the structured toolbar/menu models through its UI
renderer. Refresh failures are ignored as upstream's detached logging operation
does; synchronous adapter errors are returned for the caller to log.

Editor IDs are weak native references, resolved for each service operation.
Active menus retain a real `sync.arc.Arc[SessionOwner]`; cloning the menu's session
retains the native GPUI entity until the last owner calls its required release
callback. Session text is copied into owned render state. Pure state/renderer
methods borrow inputs and receivers. Kernel assignment consumes the owned
specification. Button clicks dispatch the normal Run action; the dropdown's Run
action passes `advance=true`, preserving the distinct source routes.
