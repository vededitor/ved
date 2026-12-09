# snippetsui translation adapters

## Source and scope

`crates/snippets_ui/src/snippets_ui.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 882). All production functions and comments are mapped in the adjacent translation JSON.

## External integration

Scope/Cow conversion, action registration and modal toggle, directory filtering/error logging, candidate construction, icons, selection clamping, empty-query matches, nonempty fuzzy requests, highlighted match rows, confirmation and dismissal are implemented. Host supplies filesystem, GPUI/workspace events and native opening; FuzzyMatcher supplies the existing sibling fuzzy algorithm with the original false/true/100 arguments. MatchTask and OpenTask model detached asynchronous work with owned snapshots; the host schedules them, calls MatchTask.run then accept_matches, and logs failed OpenTask.run results. A task completion must be applied only while its picker entity is live, as in the source. The explicit host contract opens absolute snippet paths with visible_none=true and handles local-workspace routing.

## Ownership

Scope names and filenames consume their Cow-equivalent strings. Registry uses Arc; workspace and selector backreferences use Weak. Confirmation upgrades the workspace once and retains that strong lease in OpenTask until execution completes. Task run methods transfer their receivers through explicit by-value functions, preventing V from inferring a borrowing receiver; owner-count tests verify final release. Fuzzy tasks own cloned candidates and query data. Rendered labels and icons are copied out of borrowed state.

## Validation

Unmodified V 0.5.3 `cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`: production shared build with `-ownership -gc none -no-skip-unused -W`; 4 behavior groups compiled directly from `behavior_test.v` with ownership and ran successfully; imported positive fixture ran successfully; moved-owner fixture was rejected as expected. This validates the module and typed integration contracts, not native OS attachment.
