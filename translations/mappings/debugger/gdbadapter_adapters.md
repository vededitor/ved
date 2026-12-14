# GDB adapter (rank 924)

The adapter implements configuration conversion, the complete original DAP JSON
schema, executable/argument selection, DAP-interface insertion, cwd defaults,
environment overlays, and request construction. `ensure_dap_interface` consumes
its argument vector; config inputs are borrowed, and returned commands/configs
own their storage. JSON clones provide independent values where Rust clones.

The `Delegate` interface is the typed boundary for the missing DAP host:
filesystem existence, UTF-8 executable lookup, worktree root, shell environment,
and request-kind validation. Its implementation must schedule these operations
on the application's executor if asynchronous service access is needed. No
filesystem search, shell environment, or successful request is invented by a
placeholder. Tests inject deterministic delegates and cover lookup failures.

Executable precedence is config, existing user-installed path, then PATH. PATH
lookup still happens with a valid user setting, as in the source. Arguments
prefer a valid config array (filtering non-string entries), then user arguments.
Environment precedence is shell, user, config; non-string config values are
ignored. Invalid JSON shapes remain unchanged except object cwd augmentation.
