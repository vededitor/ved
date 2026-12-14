# Skills settings page

All nine production source functions are translated. The module resolves local,
remote-global and worktree skill locations; disambiguates collab worktree IDs by
component-aware paths; filters skills by selected settings file and machine;
tracks pending deletion; rolls back on trash failure; renders row/page metadata;
and implements share, confirm-delete, open and create actions.

`Services` is the typed boundary for filesystem/project buffers, the existing
share-link encoder, clipboard, native open and trash operations. Missing services
return errors. The project entry lookup must return an error for a directory
outside the project's worktrees, and `EntryLookup{entry:none}` for a directory
already removed. Errors are logged, and failed trash restores the hidden key.
The share-link encoding itself belongs to the external `agent_skills` module;
the placeholder does not claim to produce a valid link.

Share and trash operations are move-only task values. The native executor can
schedule their `run` methods and connect modal prompt completion to
`SkillRow.confirm_delete`. Tasks and rows retain real `sync.arc.Arc` owners for
native project/worktree entities and owned path snapshots. A remote row keeps
the machine it was rendered for even if the active workspace changes while a
prompt is open. The required release callback releases the native strong handle.
Window update methods borrow the destination window and honor its `alive` flag.
UI mounting, asynchronous scheduling and prompt presentation remain native
integration boundaries; no source-local decision is delegated to placeholders.
