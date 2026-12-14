# Action log translation validation

The translation covers rank 71, `crates/action_log/src/action_log.rs`, at Zed
commit `1ee5d079e0c70319134f3579db345be210b808bb`. The pinned file SHA-256 is
`6d4f25936516270825545b6fde19d3573cdb5e5d00883e67faf889480b0f411a`.
Its crate license is GPL-3.0-or-later.

## Source coverage

The source inventory and translation map account for all 43 production functions,
56 comments, 8 macro invocations, 47 closures, 7 derives and 7 async blocks.
One test helper and the inline Rust test module are excluded under the repository
translation policy. The original comments are preserved in
`actionlog/source_comments.v`; adapted explanations are also located beside the
corresponding V logic. The source inventory, translation map, comment ledger and
upstream metadata can be regenerated with
`scripts/record_action_log_translation.py`.

## Compiler and ownership checks

Validation uses unmodified V 0.5.2, commit
`1d0a3348e75283bc7075de89fc8ea617294266e8`, with the ownership engine enabled,
the garbage collector disabled and GCC as the C compiler. No ownership bypasses
or unsafe blocks are used in the translation.

`scripts/check_action_log_ownership.py` passes its positive control and rejects all
seven negative controls at the annotated source lines. These cover moves of
`Host`, `Entity`, `ActionLog`, the retained project lease and `Snapshot`, plus
moving and reassigning owned snapshot data while it is borrowed. The generated
`docs/action_log_ownership_validation.json` records the flags, expected
diagnostics, fixture hashes and compiler-log hashes.

Public accessors return owned values: `ActionLog.project()` clones an Entity
lease and `Snapshot.data()` clones its data. The private snapshot projection is
used only within the module while its owner is alive. Explicit `&Entity` inputs
and clone-on-retention avoid moving caller handles into conditionally executed
tracking paths. Scoped snapshot, diff and Host owners have explicit cleanup;
this includes the created-file rejection snapshot and an update popped from the
diff queue before a potentially failing operation. These choices also avoid
depending on receiver-returned borrow cases that the pinned ownership compiler
did not reject during development.

## Behavior regressions

`scripts/test_actionlog.sh` compiles and executes 19 focused test groups with
`-ownership -gc none`. The final local run after the explicit cleanup changes
passed all 19 groups. They exercise:

1. UTF-8 byte columns, line endings, empty ranges and final-line row edits.
2. Rebase behavior for overlapping, touching and empty agent/user edits.
3. Commit matching that requires identical replacement text.
4. Linked read/edit forwarding, deletion ordering and read timestamps.
5. Preservation of user changes when rejecting a newly created file.
6. Deletion of an unchanged newly created file and pending task ownership.
7. Overwritten-file restoration and undo retained after a failed save.
8. Modified-buffer rejection, stable anchors, undo and telemetry.
9. Selective keep boundaries and conversion from created to modified status.
10. Buffer-update priority and stale worker generations.
11. Stale-file detection, resurrection, changed buffers and statistics.
12. Native strong-lease cleanup and weak-reference lifetime.
13. Explicit failures for missing required external adapters.
14. Weak upgrades across independent wrappers and native identifier reuse.
15. Joining all reject saves, preserving order, errors and the last undo.
16. Weak upgrades while the native editor still owns the buffer.
17. Tracker destruction, subscription cancellation and queued-owner cleanup.
18. Worker failure closing its update queue.
19. The returned project lease remaining valid after the ActionLog is dropped.

The cleanup regression checks equality of native Entity retains/releases and
snapshot retains/releases, all three tracker resource cancellations, and final
Host release. The weak-reference regressions use native allocation generations,
not the lifetime of one V wrapper. Fixture implementations supply only the
missing external operations; the actual translated action-log algorithms run in
these tests.

## Reproduction and integration gate

With `V_COMPILER` pointing to an ownership-enabled V executable:

```sh
V_COMPILER=/path/to/v_ownership bash scripts/test_actionlog.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_action_log_ownership.py
```

The integration gate also compiles every production declaration as a shared
module, including otherwise unused adapter branches:

```sh
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe \
  -enable-globals -nocache -no-parallel -no-skip-unused \
  -path "$PWD|@vlib|@vmodules" -shared -o /tmp/actionlog.so actionlog
```

AddressSanitizer checks use `-fsanitize=address -fno-omit-frame-pointer` and
`ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. They detect invalid memory access;
they are not a claim that all V runtime or fixture-global allocations are
leak-free. Native resource ownership has the explicit counter checks above.

## Integration limits

This is a compileable translation of the selected source file. Native GPUI,
Project, Buffer, Git, CRDT, filesystem, telemetry and scheduler implementations
remain typed adapter boundaries, documented in `action_log_adapters.md`.
Required missing fallible callbacks return errors. Task tickets preserve pending
work, completion errors and cancellation ownership; the worker boundary is
responsible for awaiting native diff work without reentering the same mutable
ActionLog. The full Zed application and its original GUI integration tests are
not supplied by this module.
