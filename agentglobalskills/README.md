# Global skills on local and remote machines

This module translates all twenty production functions and thirty comments from
rank 856. GlobalSkillFiles retains a local FsHandle or a remote Project owner.
Collaboration guests keep the local machine's path style for local global skills;
remote server projects use the remote machine's style.

Loading, creating and trashing remote skills starts a typed owned request before
returning its task. Waiting consumes the task. Dropping it cancels its native
request. Load errors retain their contextual chain, while create/trash errors
extract the first raw RPC message when present. Unknown protobuf result variants
are skipped, and known results reuse the existing agentskills conversions.

The target module implements path routing, descendant/root/linked guards, the
remote round-trip prefilter, file metadata/load behavior, directory result
filtering and remote-style joins. Missing local canonicalization and file
operations from the sibling global_skill_paths source remain explicit typed
callbacks; they must revalidate paths on the owning machine. Native GPUI, Fs and
RPC execution is supplied by adapters. Completion-returning callbacks run on the
host's asynchronous executor; they must not block the UI thread.

The task wrapper is kept intact while its request slot is drained. This avoids
an observed premature cleanup of a moved aggregate field in the current compiler.
Resource release and cancellation are checked with native counters and ASAN.
