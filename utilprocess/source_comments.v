// SPDX-License-Identifier: Apache-2.0
module utilprocess

// Original production comments, in source order.

/// A wrapper around `smol::process::Child` that attempts to clean up subprocess
/// trees: on Unix by using process groups, and on Windows by using job objects.
///
/// On Windows, if job setup and assignment succeed, dropping this struct
/// closes the job handle and terminates processes in the job. If either step
/// fails, the direct child remains usable but descendants are not tracked.
/// A descendant spawned before job assignment can also escape the job.
// Assign the child to a job object configured to kill the entire
// process tree when the last job handle is closed, so descendants
// (e.g. node workers and MCP servers spawned by agent servers) are
// reaped even if the direct child doesn't clean them up. Any process
// the child spawns after this assignment is automatically part of the
// job.
//
// There is a small race: descendants the child spawns between the
// `spawn()` call returning and the assignment below escape the job.
// Closing it fully would require creating the process suspended
// (`CREATE_SUSPENDED`), assigning it, then resuming it, which the
// std/smol process APIs don't support without reimplementing process
// creation. The window is normally short, but descendants created in
// it are not tracked by the job.
/// Consumes the child, draining its stdout/stderr and waiting for it to
/// exit, then returns the collected output.
// NOTE: Keep `self` alive across this await, do not destructure it to
// pull `process` out first. On Windows that drops the job object early,
// which triggers `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` and kills the
// child before `output()` finishes collecting its stdout/stderr.
/// Returns job activity, or `None` when descendant cleanup is unavailable.
///
/// The count includes descendants after the direct child exits. `None`
/// means job setup failed, not that the process tree is empty.
///
/// # Errors
///
/// Returns an error if Windows cannot query the owned job's activity.
/// A Win32 job object configured with `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`:
/// all processes assigned to the job (and their descendants) are terminated
/// when the last handle to the job is closed, which happens when this struct
/// is dropped, or when the OS closes the owning process's handles after it
/// exits for any reason.
// SAFETY: Job object handles can be used from any thread.
// SAFETY: self owns a valid job handle, and accounting is writable
// for the exact buffer size passed to this synchronous query.
