# Project terminal creation (rank 403)

All 15 production functions are translated, including terminal task/shell creation, local escape from remote projects, cloning, shell execution, environment lookup and the prepared Windows command quoting rules. Production comments are retained verbatim, with relevant explanations beside their V logic.

`Project` and `Worktree` contain owning snapshots of the existing project/worktree/settings services. `terminal_settings` returns a borrow of the appropriate configuration. Toolchain activation is requested only for the destination worktree, preserving the fix that prevents one project's Python environment from leaking into another terminal. Environment overlays retain the source order: directory environment, terminal settings, then task variables.

The translation reuses the existing `shellutil` and `shellbuilder` modules for shell discovery, quoting, borrowed string views and process argument construction. Prepared `cmd /S /C` command strings are not quoted twice; PowerShell single quotes are doubled, cmd strings remain unchanged, and other shells use their normal quoting implementation.

`TerminalBackend` is the typed boundary for missing terminal builders, environment loaders, toolchain/language services, remote RPC and process creation. It must provide real terminal identities or return an error. The backend receives an owning `TerminalPlan`, including remote/local mode, task metadata, settings and activation commands. A native asynchronous executor may schedule its work when implementing the backend; the portable entry points run the orchestration in call order.

The project retains real `Weak` terminal handles and stable IDs, matching GPUI's weak entity identity after release. `observe_terminal_release` asks the host adapter to deliver release notifications to `Project.terminal_released`, which removes only that terminal and notifies observers. Strong returned `Arc` owners keep the terminal alive. Task terminals clone into a new interactive shell, avoiding a second execution of the task.

Remote interactive terminals request remote terminal shell settings and use interactive transport commands. `exec_in_shell` builds a non-interactive remote command without a remote cwd and requests a new process session. Local execution retains the first project directory. The local-terminal escape bypasses remote transport and remote paths, using the editor process's launch directory.

Behavior tests cover destination scoping, directory selection, environment precedence, activation composition, local tilde expansion, remote flags/title/env, force-local creation, cloning, error propagation, exact Windows quoting, and non-interactive shell execution. Ownership controls reject consumed task reuse and escaping a borrowed settings reference. Full terminal rendering and live remote processes require the host adapters.

`Project` has an explicit `Drop` implementation so returned settings references remain tied to the owner. The destructor resets each owned aggregate, optional string and string field, releasing all descendants through assignment cleanup. A sanitizer probe checks that backing storage for worktrees, entries, remote settings and nested terminal settings is freed at scope exit.
