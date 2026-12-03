// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module completionprovider

// completion_provider.rs:L193:C001
// /// A slash command that runs a local UI action against the conversation

// completion_provider.rs:L194:C002
// /// (sending feedback) instead of being sent to the agent as part of a prompt.

// completion_provider.rs:L195:C003
// /// Each variant maps to a method on `ThreadView`; the completion provider only

// completion_provider.rs:L196:C004
// /// surfaces them and emits an event, while `ThreadView` performs the actual

// completion_provider.rs:L197:C005
// /// work (see `handle_message_editor_event`).

// completion_provider.rs:L345:C006
// /// Scope prefix for this skill: empty for global skills, or the

// completion_provider.rs:L346:C007
// /// worktree root name for project-local skills.

// completion_provider.rs:L382:C008
// /// Source category used to group the command in the slash popup. `None`

// completion_provider.rs:L383:C009
// /// means the command came from an external ACP agent.

// completion_provider.rs:L396:C010
// /// Completion group key and header label for this command's category.

// completion_provider.rs:L427:C011
// /// Stable group identity for a slash completion: skills are one group, commands

// completion_provider.rs:L428:C012
// /// are grouped by category. This identifies which section header an entry sits

// completion_provider.rs:L429:C013
// /// under; the order the groups appear in is decided by relevance (see

// completion_provider.rs:L430:C014
// /// [`group_by_relevance`]).

// completion_provider.rs:L439:C015
// /// Reorders `items` (which must already be in relevance/score order, best

// completion_provider.rs:L440:C016
// /// first) so that each group's entries stay contiguous while the groups

// completion_provider.rs:L441:C017
// /// themselves are ordered by their best-ranked member. The sort is stable, so

// completion_provider.rs:L442:C018
// /// within a group the original order is preserved.

// completion_provider.rs:L471:C019
// /// Called once each time the user opens slash-command autocomplete

// completion_provider.rs:L472:C020
// /// in the editor this delegate serves. Implementations may use it

// completion_provider.rs:L473:C021
// /// to lazily kick off work that produces commands (for example,

// completion_provider.rs:L474:C022
// /// scanning the global skills directory). The default is a no-op.

// completion_provider.rs:L520:C023
// // This ensures that when a user accepts this completion, the

// completion_provider.rs:L521:C024
// // completion menu will still be shown after "@category " is

// completion_provider.rs:L522:C025
// // inserted

// completion_provider.rs:L861:C026
// // This ensures that when a user accepts this completion, the

// completion_provider.rs:L862:C027
// // completion menu will still be shown after "@category " is

// completion_provider.rs:L863:C028
// // inserted

// completion_provider.rs:L1016:C029
// // Notify the delegate that slash autocomplete is being

// completion_provider.rs:L1017:C030
// // invoked, so it can lazily kick off any work that produces

// completion_provider.rs:L1018:C031
// // additional commands or skills. Whatever it produces won't be

// completion_provider.rs:L1019:C032
// // visible in the current autocomplete pass (we read available

// completion_provider.rs:L1020:C033
// // items synchronously below), but will appear on the next

// completion_provider.rs:L1021:C034
// // invocation.

// completion_provider.rs:L1450:C035
// // Keep the category section headers visible while the user is

// completion_provider.rs:L1451:C036
// // still narrowing the command name (`/c`); only drop them once

// completion_provider.rs:L1452:C037
// // they've moved on to typing the command's argument, where

// completion_provider.rs:L1453:C038
// // grouping no longer applies.

// completion_provider.rs:L1514:C039
// // `slash_candidates` arrives in fuzzy-match order (best

// completion_provider.rs:L1515:C040
// // first). Keep each group's items contiguous so section

// completion_provider.rs:L1516:C041
// // headers render once, but order the groups by their

// completion_provider.rs:L1517:C042
// // best-scoring member. That way an exact/prefix match (e.g.

// completion_provider.rs:L1518:C043
// // `/compa` -> `compact`) floats its whole section to the top

// completion_provider.rs:L1519:C044
// // and becomes the default selection, instead of being

// completion_provider.rs:L1520:C045
// // buried under a less relevant skill. Within a group, the

// completion_provider.rs:L1521:C046
// // fuzzy-match order is preserved (the sort is stable).

// completion_provider.rs:L1622:C047
// // Local commands aren't part of the prompt;

// completion_provider.rs:L1623:C048
// // confirming one clears the typed text

// completion_provider.rs:L1624:C049
// // rather than leaving `/keyword` behind.

// completion_provider.rs:L1698:C050
// // Calculate maximum characters available for the full label (file_name + space + directory)

// completion_provider.rs:L1699:C051
// // based on maximum menu width after accounting for padding, spacing, and icon width

// completion_provider.rs:L1701:C052
// // Base06 left padding + Base06 gap + Base06 right padding + icon width

// completion_provider.rs:L1709:C053
// // Fallback em_width of 10px matches file_finder.rs fallback for TextSize::Small

// completion_provider.rs:L1715:C054
// // Calculate available pixels for text (file_name + directory)

// completion_provider.rs:L1716:C055
// // Using max width since dynamic_width allows the menu to expand up to this

// completion_provider.rs:L1719:C056
// // Convert to character count (total available for file_name + directory)

// completion_provider.rs:L1767:C057
// // If path is empty, this means we're matching with the root directory itself

// completion_provider.rs:L1768:C058
// // so we use the path_prefix as the name

// completion_provider.rs:L1883:C059
// // Since this does its own filtering (see `filter_completions()` returns false),

// completion_provider.rs:L1884:C060
// // there is no benefit to computing whether this set of completions is incomplete.

// completion_provider.rs:L1908:C061
// // Right now we don't support completing arguments of slash commands

// completion_provider.rs:L2083:C062
// // Find the rightmost '@' that has a boundary before it and no whitespace immediately after.

// completion_provider.rs:L2084:C063
// // A boundary is the start of the line, whitespace, or an opening bracket.

// completion_provider.rs:L2087:C064
// // No whitespace immediately after '@'.

// completion_provider.rs:L2120:C065
// // Safe since we check no leading whitespace above

// completion_provider.rs:L2133:C066
// // If mode wasn't recognized but we have an argument, don't suggest completions

// completion_provider.rs:L2134:C067
// // (e.g. '@something word')

// completion_provider.rs:L2144:C068
// // Rest of line is entirely whitespace

// completion_provider.rs:L2373:C069
// // Try to support rust-analyzer's path based symbols feature which

// completion_provider.rs:L2374:C070
// // allows to search by rust path syntax, in that case we only want to

// completion_provider.rs:L2375:C071
// // filter names by the last segment

// completion_provider.rs:L2376:C072
// // Ideally this was a first class LSP feature (rich queries)

// completion_provider.rs:L2381:C073
// // Note if you make changes to this filtering below, also change `project_symbols::ProjectSymbolsDelegate::filter`

// completion_provider.rs:L2541:C074
// // If path is empty, this means we're matching with the root directory itself

// completion_provider.rs:L2542:C075
// // so we use the path_prefix as the name

// completion_provider.rs:L2564:C076
// /// Build the autocomplete-popup label for a slash menu item, appending

// completion_provider.rs:L2565:C077
// /// the item origin after the name when one is present and non-empty.

// completion_provider.rs:L2566:C078
// /// The suffix is styled with the muted `variable` highlight and excluded

// completion_provider.rs:L2567:C079
// /// from the fuzzy filter range so typing the source doesn't match the entry.

// completion_provider.rs:L2581:C080
// // The filter range defaults to the entire label after `build()`,

// completion_provider.rs:L2582:C081
// // which would let the source text participate in fuzzy filtering.

// completion_provider.rs:L2583:C082
// // Slash commands are matched up-front in `search_slash_commands`

// completion_provider.rs:L2584:C083
// // against the command name, and the editor doesn't re-filter

// completion_provider.rs:L2585:C084
// // (`filter_completions()` is false), so this is mostly defensive

// completion_provider.rs:L2586:C085
// // — but it keeps the displayed filter consistent with what we

// completion_provider.rs:L2587:C086
// // actually matched against.

// completion_provider.rs:L2611:C087
// // Account for: file_name + space (ellipsis is handled by truncate_and_remove_front)
