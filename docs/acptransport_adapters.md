# ACP stdio transport translation — rank 902

The port preserves project-root selection, local/remote command construction,
literal non-interactive shell setup, piped stdio extraction, independent debug
logs, line handling, one-time remote command input, child cancellation and
installation-lease lifetime. `OwnedChild` kills its child when dropped; a plain
`Child` releases the external handle without adding that policy.

Required typed adapters represent GPUI project reads, the remote command builder,
ShellBuilder/process spawning, native handles, asynchronous pipe primitives and
the ACP debug log. Project and native callbacks receive retained `Handle` owners.
The spawn adapter must implement the explicit CommandSpec flags and return exactly
one child plus zero-or-one of each pipe. Missing pipes return the source errors.
Path strings are the source path display representation. The remote builder must
return zero or one template; its working directory is the project's first ordered
root, while the local subprocess cwd is set only for a local project.

`Incoming.next`, `Outgoing.start_send`/`poll_send`, `StderrTask.poll` and
`ProcessStatus.poll` are explicit resumable versions of the original futures.
The connection controls scheduling and cancellation by retaining or dropping
these owners. Read adapters return decoded read_line text including delimiters.
`Writer.poll_write` supports partial progress and pending states; a pending
return transfers no bytes. The callback uses this distinct name because the
current unmodified V compiler mis-resolves standard-library `io.Writer.write`
arguments when the ACP function-pointer field is also named `write` in the
combined program. The rename changes no callback signature or transport behavior. Outgoing sends the remote prefix once before logging and
sending the first JSON line, appends one newline to each payload, and destroys
its retained writer state on an I/O error. Stderr trims all trailing CR/LF and
finishes successfully on EOF or a read error, matching the original loop.

Native ownership is represented by Arc-backed handles. Zero-or-one arrays model
optional unique owners and support destructive transfers without duplicate field
destruction. The exit future releases its installation lease immediately on
success or wait failure; dropping an incomplete future also releases it. The
child owner can remain alive independently. Custom destructors directly release
their stored fields.

Behavior tests cover local and remote construction, pending/partial I/O, prefix
ordering, newline handling, stderr cancellation/error completion, debug records,
all missing-pipe paths, spawn errors, lease release, kill failures, and Weak expiry
for child/stdio/log/host resources. Native OS/process integration remains the
typed adapter boundary; no executable is launched by these tests.
