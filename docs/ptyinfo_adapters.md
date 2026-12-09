# PTY process information

Rank 950 translates foreground/fallback pid rules for Unix and Windows, cache
refresh, kill/terminate decisions, process-name/cwd/argv conversion and title
change detection, with all original production comments retained. The V port has
one mutable owner of the process cache, avoiding shared mutable aliases. The current compiler accepted an escaped reference to the nested scalar
`pid_getter` even with an explicit lifetime. The port therefore returns a
copyable getter snapshot instead of exposing a pointer into the cache. Its
fields are immutable scalar handle/pid values. The imported negative ownership
test rejects reuse after moving the actual owning cache; it does not claim
that the compiler rejects the observed nested-reference escape. Returned process
snapshots own cloned data.

`ProcessHost` is the sysinfo/native process boundary. It supplies `tcgetpgrp` or
Windows `GetProcessId`, process refresh, kill, and process-group signals. Refresh
must use cmd/cwd/exe Always, disable task enumeration, remove dead processes, and
reset the underlying system when requested. The local port refreshes only child
and foreground pids and resets when foreground pid changes.

UI2 serializes mutable cache access. An executor can run `begin_title_change` on
the worker and `finish_title_change` on the window thread while retaining the
cache owner; the pending task id suppresses overlapping requests. Title changes
compare cwd/name, not argv. `TerminalHost` records new cwd before emitting the
title event. Tests use deterministic native-service fixtures, not real signals.
The port does not claim sysinfo attachment or concurrent shared-cache execution.
