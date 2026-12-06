// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

// Complete original production comment archive, including benchmark rationale.

//! Frame cost of seeded element trees, text panels, layout churn and scrolling.

//!

//! The `mixed` groups are the general benchmark: each iteration applies a fixed, seeded

//! sequence of many kinds of change to a freshly built [`RandomizedElementTree`], one per

//! frame. The other tree groups each measure frames in which exactly one kind of thing

//! happens, such as nothing (a notified root that re-renders an unchanged tree), one

//! element's style, a leaf's bounds, the root's layout, one structural change, a sibling

//! reorder or a pointer move, to explain where a difference in `mixed` comes from. The

//! same fixture runs on any GPUI revision, so it doubles as the before/after harness for

//! changes to rendering.

//!

//! Trees come from *families*: bounds on topology, element count and entity density that

//! a seeded RNG is drawn against (see [`RandomizedElementTreeBounds`]). Each family is an

//! input and `#[gpui::bench]` runs it once per seed, so an id like `tree/wide/seed-3`

//! names one tree whose whole shape follows from the seed, and a run over a family's

//! seeds is a sample of that family. `SEED` and `ITERATIONS` choose the seeds as for

//! `#[gpui::test]`. Filter by family to ask a narrower question, e.g.

//! `--bench randomized_element_tree -- 'tree/tall/'`. Each tree is described once, with

//! the heap its window holds after the first frame, before it is measured.

//!

//! Benchmarks don't check their output; the randomized tree's tests check that what these

//! workloads render is correct, so a faster frame here still needs those tests to pass.

//! The only assertions are one-time setup checks before timing.

/// A named family of trees: the bounds one seed's tree is drawn against.

/// Changes per measured iteration of the mixed workload, sized so one iteration of

/// this family's trees takes at most about half a second on an M-series Mac. Fixed per

/// family rather than calibrated at run time, so two revisions always measure the

/// same changes.

/// Draws this family's tree for the seed `rng` started from. Every family consumes

/// its RNG the same way, so drawing from `rng` directly would give each family the

/// same relative draw at a given seed (overlapping families the same tree); mixing in

/// the family's name gives each family its own stream for the same seed.

// FNV-1a, which unlike `DefaultHasher` is fixed across Rust releases, so a seed

// names the same tree on every toolchain.

/// One tree drawn from a family. Its `Display` describes the draw, which the benchmark

/// id (family and seed) does not.

/// Tall trees recurse once per element through layout and paint; without gpui's `stacker`

/// feature a chain of 384 draws and one of 512 overflows a 2 MB stack, so tall families

/// stop well short of that. Real UI is not hundreds of levels deep either.

/// Entities are how GPUI structures a UI, so every family has at least this share of its

/// elements backed by one; a tree with none is a single view, which no renderer can

/// partially reuse and which real UI never is.

/// The families every benchmark samples. Each is a question: what does this class of

/// change cost on a tree like *this*?

/// Builds the tree, draws it twice so layout, the scene and both frame buffers are warm,

/// and measures `mutate` once per frame.

/// Like [`measure_in_window`], with `prepare` reading the warm window once before timing

/// to build state that every measured frame uses.

// Warm both frame buffers and their scratch allocations. A short sample can

// otherwise measure only the cheaper first buffer after mounting the tree.

// From one iteration's start to the next is one whole iteration, the frame

// included, as Criterion times it; the reads add well under a microsecond.

/// Prints the tree and the heap its window holds after the first frame, once per run of

/// consecutive routine calls on the same tree: Criterion calls a benchmark's routine for

/// warm-up and every sample, and each call builds the same tree.

/// One seed's measured iterations, summed over every routine call Criterion makes for it.

/// Totals per group and family, each holding one entry per tree (seed), in run order.

/// Prints one line per group and family: the geometric mean across its seeds of the time

/// and allocations per iteration, so a family reads as one number while each seed stays

/// its own reproducible benchmark. Registered as the last target so it runs after every

/// group; prints nothing when a filter matched no randomized tree benchmark.

// A routine call measures from one iteration's start to the next, so a run with a

// single iteration per call, such as `--test`, has nothing to summarize.

/// A frame that rebuilds everything: `Window::refresh`, the fallback GPUI uses whenever

/// it cannot tell what changed (window activation, theme or settings changes via

/// `refresh_windows`, an inspector toggle). Nothing in the tree changes, so this is the

/// pure cost of the known-good path, and the renderer's worst case: every view and element

/// rendered again, none reused. Its difference between two GPUI revisions is the price of

/// a full refresh on the newer one.

/// Every element gets a new ID each frame and the whole tree renders again, as when a

/// list's items are keyed by data that changes every frame: nothing retained between

/// frames under an element's ID can be found again, so this is the price, on top of a full

/// refresh, of every keyed cache missing.

/// The same tree as `family` draws, with elements painting no vector paths. Tessellating

/// paths dominates the frames of trees that paint them, hiding everything else; without

/// them the rest of the frame, layout especially, is most of what is measured.

/// [`full_refresh`] on trees that paint no paths.

/// [`element_style`] on trees that paint no paths.

/// [`leaf_bounds`] on trees that paint no paths.

/// [`root_layout`] on trees that paint no paths.

/// [`id_churn`] on trees that paint no paths.

/// A frame in which the root is notified but nothing in the tree changed. On a renderer

/// that rebuilds every frame this is the whole tree's cost; on one that retains output

/// it is the floor for a frame that has to do nothing.

/// Alternates the background of one element, chosen at random per seed, at any depth.

/// Recoloring the same element every frame keeps short and long samples measuring the

/// same work.

/// One element's background color changes each frame: the smallest possible change,

/// confined to that element and, when it has one, its owning entity.

/// A descendant's width and height change each frame, so its siblings and ancestors

/// re-lay out even where their own content did not change.

/// The root's width and height change each frame: every element's layout is stale.

/// One element is inserted or removed per frame, alternating so the tree keeps its size

/// to within one element over the whole loop. Removal takes a leaf, never a subtree.

/// A descendant moves among its siblings each frame; the set of elements is unchanged

/// but their order, and therefore every sibling's position, is not.

// A `Deep` tree has no parent with two children until an insert creates one, so the

// tree inserts instead; every other shape reorders on every frame.

/// Where the pointer goes in hover workloads: the center of each painted quad's visible

/// part, sorted by position. Hairline quads are skipped: their centers sit on an element's

/// edge, where moving the pointer rarely changes what's hovered.

// Sorted by position so a change to scene order, which is renderer output, doesn't

// change where the pointer goes.

/// The pointer moves to a different painted element each frame, as when someone moves the

/// mouse over a window: event dispatch, hit-testing, hover styles turning on and off, and

/// the redraw that follows. A move whose set of hovered elements doesn't change draws

/// nothing, as in a real window; how often that happens depends on the tree's shape. The

/// pointer stays inside the root, so its group-hover styles switch on in setup and stay on.

/// A seeded stream of the changes a real window sees, one per frame: restyles, resizes,

/// structural edits, reorders, scattered recolors, pointer moves, scroll events, focus

/// moves, window resizes and bare notifies, on top of entities that animate every frame.

/// Draws pointer positions and scroll distances, separately from `rng`, so input

/// details never shift which changes come next.

// Hiding an ancestor of `.cached()` views reuses stale output, and can panic, on

// `main` today; the cached mix leaves it out until that's fixed.

/// A position over the tree's root, whose largest size is 980 × 760, or just past it.

/// Drawn from the model's coordinates rather than the rendered scene, so a renderer

/// change can't move the pointer.

/// Applies one change. Weights are percentages of changes. Returns a new window size

/// when the change is a resize, which the caller applies outside the window update.

// Inserts add one element and removals take a leaf or a whole subtree, so

// grow back toward the initial size after a large removal.

// Sizes on both sides of the tree's root, which shrinks to fit a smaller window.

/// One mixed-workload iteration's window, tree and workload, built before timing and

/// removed after it.

// Every iteration starts from the same freshly built tree and RNG state, so every

// iteration applies exactly the same changes, however many Criterion runs.

// A change that leaves the window clean draws nothing, as in a real window, so

// this counts changes, not frames. Animated entities make most changes draw.

/// The general benchmark: many kinds of change, one per frame, in a seeded random order,

/// with some entities animating every frame. One iteration applies the family's

/// `mixed_changes` changes to a freshly built tree; the single-change groups explain where

/// a difference here comes from.

/// The same tree with every entity boundary wrapped in a definite-size `.cached()` view,

/// as Zed does for panes and docks, so a frame can reuse clean entities' output.

/// A tree family, the share of its elements that change each frame, and where those

/// changes sit.

/// The share of elements recolored per frame, from one element to all of them. A renderer

/// that retains clean entity subtrees should fall toward the left of this axis; one that

/// redraws everything is flat across it, so the two curves' distance is what retention

/// buys at each share.

///

/// The main line keeps each frame's change inside one entity, as a user action does. Two

/// `spread` points scatter it uniformly instead: the pessimistic bound, where every

/// changed element may dirty a different subtree.

// One seed rather than two: every family is multiplied by seven shares.

/// Whether this build shapes and rasterizes text with the platform's real text system.

/// Without it, text workloads paint no glyphs, so they are skipped rather than measured.

/// A monospace family the text workloads name explicitly, so they measure shaping and

/// rasterization with one known font rather than whatever the platform's `monospace`

/// fallback resolves to. Linux machines must install it; macOS ships it.

/// Fails setup, before anything is measured, if the named font would fall back to another

/// family: the workload would then measure a different font than its name says.

/// Two panels' text changes each frame; the other panels are unchanged.

/// Keeps a populated window alive until Criterion drops the measured task's output,

/// so teardown isn't timed.

/// Mounting a window full of text and drawing its first frame, from layout through present.

// Font resolution above is shared setup, not memory the window holds.

// bench_batched_task delivers pending production frame callbacks

// before polling this ready task, so layout through present is timed.

// Checkpoints are multiples of ten, so their live shapes are identical.

/// A leak check, once per workload and process, before timing: runs a 500-frame window

/// lifetime and prints the live heap at checkpoints. Steady growth across checkpoints

/// means per-frame state, such as element state, layout nodes or text layouts, is being

/// kept alive.

// Logging allocates, so it waits until every heap reading is taken.

// Reverse before either boundary: every measured frame changes the viewport,

// even in long Criterion calibration runs.

/// Warm pixel scrolling, including the same owner notification as a wheel handler.

/// The text case deliberately materializes lines; the list case is viewport-bounded.

// Frames take 0.4 to 2.5 ms, so a 1 s measurement is already hundreds to thousands of

// frames; Criterion's 3 s warm-up and 5 s measurement per id would make the suite take

// most of an hour. Pass `ITERATIONS=6`, `--warm-up-time` or `--measurement-time` for a

// closer comparison.
