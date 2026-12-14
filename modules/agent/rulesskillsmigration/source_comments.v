// SPDX-License-Identifier: GPL-3.0-or-later
// Exact pinned production comment ledger; V adaptations accompany the implementation.
module rulesskillsmigration

// source line 1
//! One-time migration from Rules (stored in the user's `PromptStore`
// source line 2
//! LMDB database) to two destinations:
// source line 3
//!
// source line 4
//! * **Non-Default Rules → global Agent Skills** under
// source line 5
//!   `~/.agents/skills/<slug>/SKILL.md`. Non-Default Rules were only ever
// source line 6
//!   included in a conversation when the user explicitly invoked them by
// source line 7
//!   name, which maps cleanly onto Skills with
// source line 8
//!   `disable-model-invocation: true` (slash-only, never auto-suggested
// source line 9
//!   to the model). See [`migrate_non_default_rules_to_skills`].
// source line 10
//!
// source line 11
//! * **Default Rules → global AGENTS.md** at the platform-appropriate
// source line 12
//!   path (see [`paths::agents_file`]). Default Rules were auto-included
// source line 13
//!   in every conversation; the global AGENTS.md is loaded into the
// source line 14
//!   system prompt of every conversation, so the migration target
// source line 15
//!   preserves the behavior. Each rule is appended under an `## H2`
// source line 16
//!   heading containing the rule's title. See
// source line 17
//!   [`migrate_default_rules_to_agents_md`].
// source line 18
//!
// source line 19
//!   **Customized built-in prompts** (currently just
// source line 20
//!   [`BuiltInPrompt::CommitMessage`]) are treated the same as Default
// source line 21
//!   user Rules — if the user has edited the body away from the
// source line 22
//!   built-in's `default_content()`, the edited body is appended to
// source line 23
//!   AGENTS.md ahead of any user Default Rules. Uncustomized built-ins
// source line 24
//!   (still using Zed's shipped default content) are skipped so we don't
// source line 25
//!   pollute AGENTS.md with text the user never wrote.
// source line 26
//!
// source line 27
//! Both migrations are gated by a single global "migration already ran"
// source line 28
//! flag persisted in [`GlobalKeyValueStore`] — keyed by
// source line 29
//! [`MIGRATION_DONE_KEY`], so a shared home directory only gets
// source line 30
//! populated once per machine even across release channels.
// source line 31
//!
// source line 32
//! The migration is intentionally non-destructive: rule rows in the LMDB
// source line 33
//! database are left in place after the migration. That way users can
// source line 34
//! still see and edit their Rules via the existing UI, and a user who
// source line 35
//! downgrades to a Zed build without skills support won't lose anything.
// source line 56
/// Global KVP flag: set to `"1"` once the migration has been considered
// source line 57
/// for this machine, regardless of whether any rules were actually
// source line 58
/// migrated. Used to short-circuit the migration on every subsequent
// source line 59
/// launch.
// source line 62
/// Global KVP key for the JSON-serialized [`MigrationResult`] produced by
// source line 63
/// the most recent migration run — the lists of source-Rule titles that
// source line 64
/// were migrated to each destination. The skills announcement toast
// source line 65
/// reads this to decide whether to mention the migration in its copy.
// source line 68
/// A persistent record of what the rules-to-skills migration actually
// source line 69
/// migrated. Persisted in [`GlobalKeyValueStore`] under
// source line 70
/// [`MIGRATION_RESULT_KEY`] and read back by the skills announcement
// source line 71
/// toast so it can tailor its copy to users who actually had Rules to
// source line 72
/// migrate.
// source line 73
///
// source line 74
/// All three lists hold the *original* user-facing Rule titles, not the
// source line 75
/// derived skill slug or any other transformed identifier — those are
// source line 76
/// what users would recognize.
// source line 79
/// Non-Default Rules that were turned into global Skills under
// source line 80
/// `~/.agents/skills/`.
// source line 83
/// Default Rules that were appended to the global AGENTS.md.
// source line 86
/// Customized built-in prompts whose edited bodies were appended to
// source line 87
/// the top of the global AGENTS.md.
// source line 93
/// `true` if the migration didn't actually move any Rule anywhere —
// source line 94
/// i.e. the user had no Rules of any kind to migrate. The skills
// source line 95
/// announcement toast uses this to omit the migration-flavored
// source line 96
/// bullet for users who never had any Rules.
// source line 104
/// Read the most recently persisted [`MigrationResult`], if any. Returns
// source line 105
/// `None` when the migration hasn't run on this machine yet or the
// source line 106
/// persisted blob couldn't be parsed.
// source line 115
/// Placeholder description written into the YAML frontmatter of migrated
// source line 116
/// skills. Migrated skills are model-disabled, so the model never sees
// source line 117
/// this string — it exists only because the SKILL.md schema requires a
// source line 118
/// non-empty `description`.
// source line 121
/// Returns `true` if a previous launch has already completed the
// source line 122
/// rules-to-skills migration check.
// source line 131
/// Process-lifetime guard ensuring the migration task is spawned at most
// source line 132
/// once per process. The KVP-backed [`migration_done`] flag handles the
// source line 133
/// across-launch idempotency, but it isn't enough on its own: this
// source line 134
/// function is wired to `cx.on_flags_ready`, which is implemented via
// source line 135
/// `observe_global::<FeatureFlagStore>` and therefore fires every time
// source line 136
/// the flag store mutates. At startup that can happen several times in
// source line 137
/// rapid succession (window construction, settings observers touching
// source line 138
/// globals, etc.). Without this guard, each of those firings would see
// source line 139
/// `migration_done() == false` (because the first in-flight spawn hasn't
// source line 140
/// written the KVP yet), spawn its own task, and the tasks would race —
// source line 141
/// each one calling `pick_available_skill_dir` and dutifully picking the
// source line 142
/// next free `-N` suffix because its sibling task already created the
// source line 143
/// previous one. The visible result is N duplicate `<rule>-2`,
// source line 144
/// `<rule>-3`, … directories per rule, where N is the number of times
// source line 145
/// the callback fired before the first spawn finished writing
// source line 146
/// `MIGRATION_DONE_KEY`.
// source line 149
/// Migrate non-Default user rules to global Skills, if not already done.
// source line 150
///
// source line 151
/// Safe to call on every startup — short-circuits immediately when the
// source line 152
/// migration has already run or when another invocation in this process
// source line 153
/// has already started it.
// source line 159
// Atomically claim the right to spawn the migration task. If another
// source line 160
// invocation has already claimed it, we bail without spawning a
// source line 161
// second one — see the doc comment on `MIGRATION_TASK_SPAWNED` for
// source line 162
// why the KVP-backed check above isn't sufficient on its own.
// source line 202
// Snapshot the (id, title) pairs for every user rule, split by
// source line 203
// whether it's a Default rule or not. BuiltIn prompts (e.g. the
// source line 204
// commit-message prompt) are excluded — they're not user-facing
// source line 205
// "Rules" in the agent sense.
// source line 246
// Persist the result BEFORE the done flag: if we crash between
// source line 247
// these two writes the next launch will see `done == false` and
// source line 248
// re-run, picking up the same (deterministic) result. The AGENTS.md
// source line 249
// append path is idempotent, so a retry won't duplicate entries that
// source line 250
// were already written before the crash.
// source line 262
/// Returns `true` if `body` (the result of `PromptStore::load` for the
// source line 263
/// given built-in) differs from the built-in's shipped `default_content`.
// source line 264
/// Customization detection is done by trimmed-string comparison so that
// source line 265
/// whitespace-only differences (e.g. trailing newlines) don't count as a
// source line 266
/// customization.
// source line 271
/// Convert every non-Default user rule into a global Agent Skill on disk.
// source line 272
/// Returns the titles of rules that were successfully migrated (i.e. the
// source line 273
/// ones the user will recognize when the announcement modal lists
// source line 274
/// "these Rules have been migrated to Skills").
// source line 317
/// Append all auto-included Rules to the global `AGENTS.md`, creating it
// source line 318
/// if necessary. Each rule lands under an `## H2` heading containing its
// source line 319
/// title, with the rule body underneath.
// source line 320
///
// source line 321
/// The appended block contains, in order:
// source line 322
///
// source line 323
/// 1. Each [`BuiltInPrompt`] the user has customized (uncustomized
// source line 324
///    built-ins are skipped so we don't write Zed's shipped default text
// source line 325
///    into the user's personal AGENTS.md).
// source line 326
/// 2. Each user Default Rule, in the order given.
// source line 327
///
// source line 328
/// Returns `(default_user_rule_titles, customized_builtin_titles)` of
// source line 329
/// what actually got appended, for the announcement modal to surface.
// source line 339
// Customized built-ins come first.
// source line 352
// Then user Default Rules.
// source line 373
// Treat a write failure as "nothing was actually migrated" so the
// source line 374
// announcement modal doesn't lie about what's in AGENTS.md.
// source line 412
/// Build the markdown text to append for the given (title, body) rules
// source line 413
/// and write it to `agents_md_path`, preserving any existing AGENTS.md
// source line 414
/// content above the appended block. Returns the indices of rules that
// source line 415
/// were actually appended; entries already present verbatim are skipped.
// source line 425
// `fs.load` errors when the file is missing OR unreadable; treat both
// source line 426
// as "no existing content" so the file gets (re-)created from the
// source line 427
// migrated text.
// source line 468
/// Build the markdown text representing the migrated Default Rules block.
// source line 469
/// Each rule contributes an `## H2` heading followed by its body, with
// source line 470
/// rules separated by blank lines.
// source line 506
/// Write a single migrated rule to disk as `<skills_dir>/<name>/SKILL.md`.
// source line 507
///
// source line 508
/// Three cases:
// source line 509
///
// source line 510
/// 1. Any existing skill file already matches the content we'd write, or
// source line 511
///    already has the same instruction body as this rule. Skip silently;
// source line 512
///    don't create a duplicate skill.
// source line 513
/// 2. `<skills_dir>/<slug>/` doesn't exist — happy path. Create it and
// source line 514
///    write the SKILL.md there.
// source line 515
/// 3. `<skills_dir>/<slug>/` exists with *different* content (a real
// source line 516
///    name collision or a hand-edited skill we shouldn't touch). Pick
// source line 517
///    the first free `<slug>-2`, `<slug>-3`, … and write there with the
// source line 518
///    suffixed name baked into the SKILL.md frontmatter.
// source line 531
// Cases 2 and 3: find a free directory (the primary if free,
// source line 532
// otherwise a `-N` suffix) and write the SKILL.md there.
// source line 577
/// Build the SKILL.md file contents for a migrated rule.
// source line 592
/// Cap on how many suffixed variants we'll try before giving up. In
// source line 593
/// practice nobody has more than a handful of rules with the same slug;
// source line 594
/// the cap exists purely to bound the worst case if a user has somehow
// source line 595
/// filled `~/.agents/skills/` with thousands of `name-N` directories.
