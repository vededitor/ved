# Journal creation

Rank 953 translates settings extraction, action registration, date paths, shell
expansion, workspace selection, entry creation, editor selection and insertion,
and all source production comments. `JournalTask` owns its text and retains
AppState with Arc while retaining the current workspace with Weak. It can safely
outlive the request's argument scope. Missing existing workspaces fail during the
weak upgrade. Native operations borrow task-owned strings.

`Ui2JournalHost` supplies filesystem and UI2 workspace/editor operations. File
creation must preserve existing contents. Visible worktree directories are the
source's depth-one directory enumeration. New-workspace startup and current
workspace opening remain separate paths. The task selects and centers the end of
the editor buffer, adds two newlines only for nonempty content, appends the heading
and two trailing newlines. `Environment` and `Clock` are typed inputs from the
native shell/clock services. Tests cover paths, formats, existing-workspace reuse
and append semantics without touching user files. UI2 worker scheduling is an
external adapter; `run` expresses its ordered operations.
