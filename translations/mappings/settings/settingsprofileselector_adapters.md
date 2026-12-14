# Settings profile selector

The complete production state machine is translated: disabled profile insertion, initial active selection, live preview, cancellation restoration, confirmation, fuzzy task application and result bounds. ProfileName explicitly distinguishes None from Some(empty string).

The missing GPUI host consumes Registration/RenderPlan/MatchView values and forwards action, focus and dismissal events. Fuzzy matching is injected through Matcher with exactly the source flags (false, true, limit 100); the unconnected implementation returns an error. Empty-query matching is implemented locally. MatchTask owns the query/candidate snapshot and holds a real Arc Weak selector handle. Its run method is the executor handoff; task application is skipped after selector expiry. Native window painting and scheduling are host boundaries.

All profile/match strings and arrays own their storage. Read APIs borrow; task invocation consumes the task. The selector retains an Arc token while delegates/tasks keep only Weak handles. Tests exercise preview restoration, confirmation, filtering, invalid indices, empty matches, unavailable matcher and expired weak task behavior.
