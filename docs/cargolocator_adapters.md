# Cargo debug locator (rank 997)

The five production functions in the pinned source are translated, with the
three production comment tokens retained. The owned task placeholders retain
command, arguments, environment, shell, working directory and extra task metadata.
`create_scenario` clones the complete placeholder before changing Cargo arguments.

`ProcessHost` is the missing task/shell/background-process integration. Its
`spawn_build` must invoke the configured noninteractive shell with the supplied
Cargo arguments/environment/working directory and piped stdout.
`spawn_test_listing` runs the executable with `--list` and piped stdout.
`read_stdout(child, none)` reads to EOF without a source-imposed deadline;
`read_stdout(child, 3000)` races that read with the three-second executor timer.
An absent stdout pipe is an empty successful read. A real host schedules these
waits on its background executor rather than blocking ui2's UI thread.

The V translation keeps build/error ordering, JSON artifact filtering by actual
boolean profile flags, first-executable fallback, reverse test-name extraction,
environment-variable substitution only for executable lookup, warnings, and
best-effort child termination. A successful listing match returns before kill,
as the Rust code does. Test-name launch arguments retain their original spelling.
The `--exact` flag requires both `--include-ignored` and a qualified name.

`MissingProcessHost` returns explicit errors for every missing process operation.
Build arguments and independent snapshots clone; the launch request owns its
arguments/environment. Read helpers borrow their inputs. The regressions exercise
delimiter placement, metadata retention, timeouts, multiple artifacts, and
qualified/unqualified test filters without starting real processes.
