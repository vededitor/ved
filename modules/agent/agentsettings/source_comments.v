module agentsettings

// Complete production comment ledger from agent_settings.rs. Rust references
// identify their V equivalents in docs/agentsettings_translation_map.json.

// Rust line 34
// Bounds on the width of the threads list. They constrain the configured
// Rust line 35
// default as well as the width the user drags to, so that no width the sidebar
// Rust line 36
// can hold is able to crowd out the editor or collapse the list.
// Rust line 150
// Compact once the context window is at least this full, as a fraction in
// Rust line 151
// the range `(0.0, 1.0]`.
// Rust line 153
// Compact once at least this many tokens have been used.
// Rust line 155
// Compact once fewer than this many tokens remain in the context window.
// Rust line 160
// The threshold used when none is configured, or when the configured value
// Rust line 161
// is invalid (90% of the context window).
// Rust line 427
// Persistent "allow always" sandbox grants for agent-run terminal commands.
// Rust line 428
//
// Rust line 429
// Coverage decisions for these grants are made in
// Rust line 430
// `agent::sandboxing::ThreadSandboxGrants::covers_with_persistent`, which
// Rust line 431
// combines them with the in-memory per-thread grants. `write_paths` are
// Rust line 432
// stored as minimal, lexically-normalized subtrees (see
// Rust line 433
// [`compile_sandbox_permissions`]).
// Rust line 436
// Allow sandboxed commands to reach any host over the network.
// Rust line 438
// Hosts sandboxed commands may always reach, in canonical form (exact
// Rust line 439
// hostnames or leading-`*.` subdomain wildcards). Parsed/validated where
// Rust line 440
// consumed (`agent::sandboxing`).
// Rust line 443
// Persistently run agent terminal commands outside the OS sandbox. This is
// Rust line 444
// the model-facing "off switch": when set, the sandboxed terminal tool is
// Rust line 445
// not exposed and the system prompt omits the sandbox section, so the
// Rust line 446
// model uses the plain `terminal` tool. Distinct from the model-requested
// Rust line 447
// `unsandboxed: true` escape approved "once" or "for this thread", which
// Rust line 448
// keeps the sandboxed tool/prompt in place — see `agent::sandboxing`.
// Rust line 450
// Directory subtree grants, each paired with the canonical
// Rust line 451
// (symlink-resolved) target established when the grant was approved.
// Rust line 453
// Whether sandbox escalation prompts warn about domains or write paths
// Rust line 454
// that contain potentially confusable Unicode characters (homoglyphs,
// Rust line 455
// invisible characters, or bidirectional overrides). Enabled by default.
// Rust line 467
// The confusable-Unicode warning is a safety net, so it defaults on.
// Rust line 475
// Global default permission when no tool-specific rules or patterns match.
// Rust line 481
// Returns all invalid regex patterns across all tools.
// Rust line 489
// Returns true if any tool has invalid regex patterns.
// Rust line 497
// Represents a regex pattern that failed to compile.
// Rust line 500
// The pattern string that failed to compile.
// Rust line 502
// Which rule list this pattern was in (e.g., "always_deny", "always_allow", "always_confirm").
// Rust line 504
// The error message from the regex compiler.
// Rust line 514
// Patterns that failed to compile. If non-empty, tool calls should be blocked.
// Rust line 558
// Security rules that are always enforced and cannot be overridden by any setting.
// Rust line 559
// These protect against catastrophic operations like wiping filesystems.
// Rust line 570
// Recursive deletion of root - "rm -rf /", "rm -rf /*"
// Rust line 576
// Recursive deletion of home via tilde - "rm -rf ~", "rm -rf ~/"
// Rust line 582
// Recursive deletion of home via env var - "rm -rf $HOME", "rm -rf ${HOME}"
// Rust line 588
// Recursive deletion of current directory - "rm -rf .", "rm -rf ./"
// Rust line 594
// Recursive deletion of parent directory - "rm -rf ..", "rm -rf ../"
// Rust line 604
// Checks if input matches any hardcoded security rules that cannot be bypassed.
// Rust line 605
// Returns the denial reason string if blocked, None otherwise.
// Rust line 606
//
// Rust line 607
// `terminal_tool_name` should be the tool name used for the terminal tool
// Rust line 608
// (e.g. `"terminal"`). `extracted_commands` can optionally provide parsed
// Rust line 609
// sub-commands for chained command checking; callers with access to a shell
// Rust line 610
// parser should extract sub-commands and pass them here.
// Rust line 775
// Clamped once here so that every reader gets a width the sidebar can
// Rust line 776
// actually hold, rather than each call site having to remember to.
// Rust line 857
// Normalize away `..`/`.` before storing, since coverage checks are
// Rust line 858
// purely lexical; drop entries whose requested (or resolved) path
// Rust line 859
// escapes the filesystem root.
// Rust line 890
// Subtree-insert mirroring [`util::paths::insert_subtree`], but over
// Rust line 891
// [`settings::GrantedWritePath`] entries compared by their canonical
// Rust line 892
// (symlink-resolved) grant path — the path actually enforced at write time.
// Rust line 893
//
// Rust line 894
// Insertion is a no-op when the new grant's canonical path is already covered
// Rust line 895
// by an existing entry; otherwise the new grant is added and any existing
// Rust line 896
// entries whose canonical path is a descendant of it are pruned. Containment
// Rust line 897
// is purely lexical, so callers should normalize paths first.
// Rust line 949
// Log invalid patterns for debugging. Users will see an error when they
// Rust line 950
// attempt to use a tool with invalid patterns in their settings.
// Rust line 962
// Preserve tool-specific default; None means fall back to global default at decision time
