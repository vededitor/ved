module ptyinfo

// Original source comments preserved for audit; inline implementation comments
// explain the equivalent ownership and UI2 contracts.
// Negative pid means error.
// Zero pid means no foreground process group is set on the PTY yet.
// Avoid killing the current process by returning a zero pid.
// the GetProcessId may fail and returns zero, which will lead to a stack overflow issue
// in the builder process, there is a small chance, almost negligible,
// that this value could be zero, which means child_watcher returns None,
// GetProcessId returns 0.
/// Fetches Zed-relevant Pseudo-Terminal (PTY) process information
// Task enumeration is on by default and would retain a `Process` entry
// per thread, each pinning an open `/proc/<pid>/task/<tid>/stat` handle
// on Linux (#58651).
// `System::new_with_specifics` with a process refresh kind would
// snapshot every process on the machine into this terminal's `System`,
// retaining one open procfs handle per process for the lifetime of the
// terminal (#58651). Refresh only the spawned child so that
// `kill_child_process` works before the first foreground refresh.
// sysinfo never evicts processes that are absent from the refreshed pid
// set, so entries for former foreground processes (each pinning an open
// `/proc/<pid>/stat` handle on Linux) would otherwise accumulate for as
// long as this terminal lives (#58651). Rebuild the `System` whenever
// the foreground process changes to keep the map bounded.
/// Updates the cached process info, emitting a [`Event::TitleChanged`] event if the Zed-relevant info has changed
