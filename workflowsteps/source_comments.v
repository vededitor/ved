module workflowsteps

// Original production comment tokens, retained with their pinned source locations.

// Rust source line 18
// https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idstepsshell

// Rust source line 90
/// Sets `fetch-depth` to `2` on the main branch and `350` on all other branches.

// Rust source line 127
// v5.0.1

// Rust source line 129
// prevent checkout action from running `git clean -ffdx` which

// Rust source line 130
// would delete the target directory

// Rust source line 153
// Audit mode: logs egress, blocks nothing. Namespace requires v2.19.0+.

// Rust source line 158
// v2.19.4

// Rust source line 167
// v4.4.0

// Rust source line 176
// v6.4

// Rust source line 209
// v2.84.0

// Rust source line 271
// v1

// Rust source line 290
// Use $env:RUSTC_WRAPPER (absolute path) because GITHUB_PATH changes

// Rust source line 291
// don't take effect until the next step in PowerShell.

// Rust source line 292
// Check if RUSTC_WRAPPER is set first (it won't be for fork PRs without secrets).

// Rust source line 304
// v1

// Rust source line 310
// On macOS, `/nix` is on a read-only root filesystem so nscloud's `cache: nix`

// Rust source line 311
// cannot mount or symlink there. Instead we cache a user-writable directory and

// Rust source line 312
// use nix-store --import/--export in separate steps to transfer store paths.

// Rust source line 316
// v1

// Rust source line 346
// impl NamedJob {

// Rust source line 347
//     pub fn map(self, f: impl FnOnce(Job) -> Job) -> Self {

// Rust source line 348
//         NamedJob {

// Rust source line 349
//             name: self.name,

// Rust source line 350
//             job: f(self.job),

// Rust source line 351
//         }

// Rust source line 352
//     }

// Rust source line 353
// }

// Rust source line 406
/// A helper trait for building complex objects with imperative conditionals in a fluent style.

// Rust source line 407
/// Copied from GPUI to avoid adding GPUI as dependency

// Rust source line 408
/// todo(ci) just put this in gh-workflow

// Rust source line 411
/// Imperatively modify self with the given closure.

// Rust source line 419
/// Conditionally modify self with the given closure.

// Rust source line 427
/// Conditionally modify self with the given closure.

// Rust source line 440
/// Conditionally unwrap and modify self with the given closure, if the given option is Some.

// Rust source line 453
/// Conditionally unwrap and modify self with the given closure, if the given option is None.

// Rust source line 462
// (janky) helper to generate steps with a name that corresponds

// Rust source line 463
// to the name of the calling function.

// Rust source line 467
/// Returns a uses step with the same name as the enclosing function.

// Rust source line 468
/// (You shouldn't inline this function into the workflow definition, you must

// Rust source line 469
/// wrap it in a new function.)

// Rust source line 474
/// Returns a bash-script step with the same name as the enclosing function.

// Rust source line 475
/// (You shouldn't inline this function into the workflow definition, you must

// Rust source line 476
/// wrap it in a new function.)

// Rust source line 481
/// Returns a pwsh-script step with the same name as the enclosing function.

// Rust source line 482
/// (You shouldn't inline this function into the workflow definition, you must

// Rust source line 483
/// wrap it in a new function.)

// Rust source line 488
/// Runs the command in either powershell or bash, depending on platform.

// Rust source line 489
/// (You shouldn't inline this function into the workflow definition, you must

// Rust source line 490
/// wrap it in a new function.)

// Rust source line 498
/// Returns a Workflow with the same name as the enclosing module with default

// Rust source line 499
/// set for the running shell.

// Rust source line 517
/// Returns a Job with the same name as the enclosing function.

// Rust source line 518
/// (note job names may not contain `::`)

// Rust source line 526
/// Returns the function name N callers above in the stack

// Rust source line 527
/// (typically 1).

// Rust source line 528
/// This only works because xtask always runs debug builds.

// Rust source line 569
// v7

// Rust source line 570
// v7.0.1

// Rust source line 571
// v8.0.1

// Rust source line 776
/// Non-exhaustive list of the permissions to be set for a GitHub app token.

// Rust source line 777
///

// Rust source line 778
/// See https://github.com/actions/create-github-app-token?tab=readme-ov-file#permission-permission-name

// Rust source line 779
/// and beyond for a full list of available permissions.

// Rust source line 947
// v2.3.0

// Rust source line 1140
// v7
