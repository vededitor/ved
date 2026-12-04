// SPDX-License-Identifier: GPL-3.0-or-later
module toolpermissions

// Source comments retained with their production Rust line numbers.
// V uses reference parameters for Rust borrows and owned values for Rust moves.

// Rust line 19:
// Security rules that are always enforced and cannot be overridden by any setting.

// Rust line 20:
// These protect against catastrophic operations like wiping filesystems.

// Rust line 26:
// Flag group matches any short flags (-rf, -rfv, -v, etc.) or long flags (--recursive, --force, etc.)

// Rust line 27:
// This ensures extra flags like -rfv, -v -rf, --recursive --force don't bypass the rules.

// Rust line 29:
// Trailing flags that may appear after the path operand (GNU rm accepts flags after operands)

// Rust line 34:
// Recursive deletion of root - "rm -rf /", "rm -rfv /", "rm -rf /*", "rm / -rf"

// Rust line 40:
// Recursive deletion of home - "rm -rf ~" or "rm -rf ~/" or "rm -rf ~/*" or "rm ~ -rf" (but not ~/subdir)

// Rust line 46:
// Recursive deletion of home via $HOME - "rm -rf $HOME" or "rm -rf ${HOME}" or "rm $HOME -rf" or with /*

// Rust line 52:
// Recursive deletion of current directory - "rm -rf ." or "rm -rf ./" or "rm -rf ./*" or "rm . -rf"

// Rust line 58:
// Recursive deletion of parent directory - "rm -rf .." or "rm -rf ../" or "rm -rf ../*" or "rm .. -rf"

// Rust line 68:
// Checks if input matches any hardcoded security rules that cannot be bypassed.

// Rust line 69:
// Returns a Deny decision if blocked, None otherwise.

// Rust line 75:
// Currently only terminal tool has hardcoded rules

// Rust line 84:
// First: check the original input as-is (and its path-normalized form)

// Rust line 91:
// Second: parse and check individual sub-commands (for chained commands)

// Rust line 108:
// Checks a single command against hardcoded patterns, both as-is and with

// Rust line 109:
// path arguments normalized (to catch traversal bypasses like `rm -rf /tmp/../../`

// Rust line 110:
// and multi-path bypasses like `rm -rf /tmp /`).

// Rust line 129:
// For rm commands, expands multi-path arguments into individual single-path

// Rust line 130:
// commands with normalized paths. This catches both traversal bypasses like

// Rust line 131:
// `rm -rf /tmp/../../` and multi-path bypasses like `rm -rf /tmp /`.

// Rust line 215:
// Determines the permission decision for a tool invocation based on configured rules.

// Rust line 216:
//

// Rust line 217:
// # Precedence Order (highest to lowest)

// Rust line 218:
//

// Rust line 219:
// 1. **Hardcoded security rules** - Critical safety checks (e.g., blocking `rm -rf /`)

// Rust line 220:
// that cannot be bypassed by any user settings.

// Rust line 221:
// 2. **`always_deny`** - If any deny pattern matches, the tool call is blocked immediately.

// Rust line 222:
// This takes precedence over `always_confirm` and `always_allow` patterns.

// Rust line 223:
// 3. **`always_confirm`** - If any confirm pattern matches (and no deny matched),

// Rust line 224:
// the user is prompted for confirmation.

// Rust line 225:
// 4. **`always_allow`** - If any allow pattern matches (and no deny/confirm matched),

// Rust line 226:
// the tool call proceeds without prompting.

// Rust line 227:
// 5. **Tool-specific `default`** - If no patterns match and the tool has an explicit

// Rust line 228:
// `default` configured, that mode is used.

// Rust line 229:
// 6. **Global `default`** - Falls back to `tool_permissions.default` when no

// Rust line 230:
// tool-specific default is set, or when the tool has no entry at all.

// Rust line 231:
//

// Rust line 232:
// # Shell Compatibility (Terminal Tool Only)

// Rust line 233:
//

// Rust line 234:
// For the terminal tool, commands are parsed to extract sub-commands for security.

// Rust line 235:
// All currently supported `ShellKind` variants are treated as compatible because

// Rust line 236:
// brush-parser can handle their command chaining syntax. If a new `ShellKind`

// Rust line 237:
// variant is added that brush-parser cannot safely parse, it should be excluded

// Rust line 238:
// from `ShellKind.supports_posix_chaining()`, which will cause `always_allow`

// Rust line 239:
// patterns to be disabled for that shell.

// Rust line 240:
//

// Rust line 241:
// # Pattern Matching Tips

// Rust line 242:
//

// Rust line 243:
// Patterns are matched as regular expressions against the tool input (e.g., the command

// Rust line 244:
// string for the terminal tool). Some tips for writing effective patterns:

// Rust line 245:
//

// Rust line 246:
// - Use word boundaries (`\b`) to avoid partial matches. For example, pattern `rm` will

// Rust line 247:
// match "storm" and "arms", but `\brm\b` will only match the standalone word "rm".

// Rust line 248:
// This is important for security rules where you want to block specific commands

// Rust line 249:
// without accidentally blocking unrelated commands that happen to contain the same

// Rust line 250:
// substring.

// Rust line 251:
// - Patterns are case-insensitive by default. Set `case_sensitive: true` for exact matching.

// Rust line 252:
// - Use `^` and `$` anchors to match the start/end of the input.

// Rust line 259:
// First, check hardcoded security rules, such as banning `rm -rf /` in terminal tool.

// Rust line 260:
// These cannot be bypassed by any user settings.

// Rust line 267:
// Check for invalid regex patterns before evaluating rules.

// Rust line 268:
// If any patterns failed to compile, block the tool call entirely.

// Rust line 291:
// No tool-specific rules, use the global default

// Rust line 302:
// For the terminal tool, parse each input command to extract all sub-commands.

// Rust line 303:
// This prevents shell injection attacks where a user configures an allow

// Rust line 304:
// pattern like "^ls" and an attacker crafts "ls && rm -rf /".

// Rust line 305:
//

// Rust line 306:
// If parsing fails or the shell syntax is unsupported, always_allow is

// Rust line 307:
// disabled for this command (we set allow_enabled to false to signal this).

// Rust line 309:
// Our shell parser (brush-parser) only supports POSIX-like shell syntax.

// Rust line 310:
// See the doc comment above for the list of compatible/incompatible shells.

// Rust line 312:
// For shells with incompatible syntax, we can't reliably parse

// Rust line 313:
// the command to extract sub-commands.

// Rust line 315:
// If the user has configured always_allow patterns, we must deny

// Rust line 316:
// because we can't safely verify the command doesn't contain

// Rust line 317:
// hidden sub-commands that bypass the allow patterns.

// Rust line 326:
// No always_allow rules, so we can still check deny/confirm patterns.

// Rust line 336:
// Expand each input into its sub-commands and check them all together.

// Rust line 348:
// If any command failed to parse, disable allow patterns for safety.

// Rust line 368:
// Evaluates permission rules against a set of commands.

// Rust line 369:
//

// Rust line 370:
// This function performs a single pass through all commands with the following logic:

// Rust line 371:
// - **DENY**: If ANY command matches a deny pattern, deny immediately (short-circuit)

// Rust line 372:
// - **CONFIRM**: Track if ANY command matches a confirm pattern

// Rust line 373:
// - **ALLOW**: Track if ALL commands match at least one allow pattern

// Rust line 374:
//

// Rust line 375:
// The `allow_enabled` flag controls whether allow patterns are checked. This is set

// Rust line 376:
// to `false` when we can't reliably parse shell commands (e.g., parse failures or

// Rust line 377:
// unsupported shell syntax), ensuring we don't auto-allow potentially dangerous commands.

// Rust line 385:
// Single pass through all commands:

// Rust line 386:
// - DENY: If ANY command matches a deny pattern, deny immediately (short-circuit)

// Rust line 387:
// - CONFIRM: Track if ANY command matches a confirm pattern

// Rust line 388:
// - ALLOW: Track if ALL commands match at least one allow pattern

// Rust line 396:
// DENY: immediate return if any command matches a deny pattern

// Rust line 404:
// CONFIRM: remember if any command matches a confirm pattern

// Rust line 409:
// ALLOW: track if all commands match at least one allow pattern

// Rust line 415:
// After processing all commands, check accumulated state

// Rust line 434:
// `always_allow` is intentionally not checked here: when the effective default

// Rust line 435:
// is already Allow and there are no deny/confirm restrictions, allow patterns

// Rust line 436:
// are redundant — the user has opted into allowing everything.

// Rust line 445:
// Checks if the tool rules contain any invalid regex patterns.

// Rust line 446:
// Returns an error message if invalid patterns are found.

// Rust line 462:
// Convenience wrapper that extracts permission settings from `AgentSettings`.

// Rust line 463:
//

// Rust line 464:
// This is the primary entry point for tools to check permissions. It extracts

// Rust line 465:
// `tool_permissions` from the settings and

// Rust line 466:
// delegates to [`ToolPermissionDecision.from_input`], using the system shell.

// Rust line 480:
// Normalizes a path by collapsing `.` and `..` segments without touching the filesystem.

// Rust line 512:
// Decides permission by checking both the raw input path and a simplified/canonicalized

// Rust line 513:
// version. Returns the most restrictive decision (Deny > Confirm > Allow).

// Rust line 544:
// Returns whether an `always_confirm` pattern for the tool matches the raw

// Rust line 545:
// input path or its normalized form.

// Rust line 546:
//

// Rust line 547:
// A `Confirm` decision doesn't say whether it came from such a pattern or

// Rust line 548:
// from a `confirm` default, and the file edit tools treat the two differently.
