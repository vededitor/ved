// SPDX-License-Identifier: Apache-2.0
// Original production comments from Zed Industries, Inc., preserved verbatim.
module randomizedelementtree

// randomized_element_tree.rs:L1:C001
// //! A seeded, mutable element tree for benchmarks and tests of GPUI rendering.

// randomized_element_tree.rs:L19:C002
// /// Dispatched to no one: the action generated elements register handlers for. Not

// randomized_element_tree.rs:L20:C003
// /// registered, so builds that enable `bench-support` through feature unification (such as

// randomized_element_tree.rs:L21:C004
// /// the workspace's tests) don't gain an action namespace.

// randomized_element_tree.rs:L26:C005
// /// The initial shape generated for a randomized element tree.

// randomized_element_tree.rs:L29:C006
// /// Every generated element is a direct child of the root.

// randomized_element_tree.rs:L31:C007
// /// Every generated element is the child of the previous element.

// randomized_element_tree.rs:L33:C008
// /// Generated elements choose parents throughout the existing tree.

// randomized_element_tree.rs:L35:C009
// /// Generated elements usually extend one deep branch, with occasional root children.

// randomized_element_tree.rs:L40:C010
// /// Every topology.

// randomized_element_tree.rs:L43:C011
// /// Whether the tree's depth grows with its element count. `Deep` nests every element

// randomized_element_tree.rs:L44:C012
// /// under the previous one and `Narrow` nests four in five, so both recurse once per

// randomized_element_tree.rs:L45:C013
// /// element through layout and paint; without gpui's `stacker` feature that overflows

// randomized_element_tree.rs:L46:C014
// /// a 2 MB thread stack somewhere between 384 and 512 elements in a release build.

// randomized_element_tree.rs:L61:C015
// /// Configuration for a reproducible randomized element-tree workload.

// randomized_element_tree.rs:L76:C016
// /// Creates an element-only workload whose topology is selected by `seed`.

// randomized_element_tree.rs:L91:C017
// /// Use definite-size cached entity boundaries in this separate workload variant.

// randomized_element_tree.rs:L97:C018
// /// Sets the probability that each entity-backed element shows a looping animation, like

// randomized_element_tree.rs:L98:C019
// /// a spinner, so its entity re-renders on every frame while the window is open.

// randomized_element_tree.rs:L104:C020
// /// Gives every element a hover style and a group-hover style keyed to the tree's root.

// randomized_element_tree.rs:L105:C021
// /// Off by default, so workloads that never move the pointer don't pay for them.

// randomized_element_tree.rs:L111:C022
// /// Whether elements paint vector paths. Path tessellation dominates the cost of

// randomized_element_tree.rs:L112:C023
// /// frames that draw them, so turning them off isolates layout and the rest of the

// randomized_element_tree.rs:L113:C024
// /// frame; elements keep the canvas that would have painted them, so layout is the same.

// randomized_element_tree.rs:L119:C025
// /// Selects the initial tree topology independently of the RNG seed.

// randomized_element_tree.rs:L125:C026
// /// Sets the probability that each generated element is backed by a persistent entity.

// randomized_element_tree.rs:L131:C027
// /// Sets the probability of each generated interaction feature on an element.

// randomized_element_tree.rs:L137:C028
// /// Returns the seed used for generation and subsequent random mutations.

// randomized_element_tree.rs:L142:C029
// /// Returns the requested number of initial descendants.

// randomized_element_tree.rs:L147:C030
// /// Returns the selected initial topology.

// randomized_element_tree.rs:L152:C031
// /// Returns the probability that a generated element is backed by an entity.

// randomized_element_tree.rs:L157:C032
// /// Returns the probability of each generated interaction feature.

// randomized_element_tree.rs:L163:C033
// /// Bounds an RNG is drawn against to produce a [`RandomizedElementTreeConfig`]: a family

// randomized_element_tree.rs:L164:C034
// /// of trees, such as "tall trees of 32 to 256 elements with up to half of them entities",

// randomized_element_tree.rs:L165:C035
// /// from which one draw picks one member. Every field of the resulting config, and the

// randomized_element_tree.rs:L166:C036
// /// tree built from it, follows from the RNG's state, so an RNG seeded by `#[gpui::bench]`

// randomized_element_tree.rs:L167:C037
// /// or `#[gpui::test]` samples the family across seeds and any one seed reproduces exactly.

// randomized_element_tree.rs:L177:C038
// /// Trees of any topology with `element_count` elements, no entities and no handlers.

// randomized_element_tree.rs:L187:C039
// /// Restricts the topologies a seed may pick. An empty list keeps them all.

// randomized_element_tree.rs:L199:C040
// /// The range a seed draws the share of entity-backed elements from.

// randomized_element_tree.rs:L206:C041
// /// The range a seed draws the per-feature handler probability from.

// randomized_element_tree.rs:L213:C042
// /// Draws one config from these bounds. The config's own seed, which drives the tree's

// randomized_element_tree.rs:L214:C043
// /// contents and mutation stream, is drawn from `rng` too, so all of it reproduces from

// randomized_element_tree.rs:L215:C044
// /// the seed `rng` started from.

// randomized_element_tree.rs:L234:C045
// /// Work performed while converting randomized entities and elements into an element tree.

// randomized_element_tree.rs:L235:C046
// ///

// randomized_element_tree.rs:L236:C047
// /// Recorded only in tests: benchmarks must not pay for bookkeeping, and the rendered-ID

// randomized_element_tree.rs:L237:C048
// /// history would otherwise grow for as long as a benchmark draws without resetting it.

// randomized_element_tree.rs:L279:C049
// /// Returns how many times the persistent root's `Render` implementation ran.

// randomized_element_tree.rs:L284:C050
// /// Returns how many randomized child entities rendered.

// randomized_element_tree.rs:L289:C051
// /// Returns how many randomized descendant elements were reconstructed.

// randomized_element_tree.rs:L294:C052
// /// Returns how many interaction handlers were registered while rendering.

// randomized_element_tree.rs:L299:C053
// /// Returns stable IDs for the randomized child entities that rendered, in render order.

// randomized_element_tree.rs:L313:C054
// /// A cloneable description of a randomized element tree's renderable state.

// randomized_element_tree.rs:L324:C055
// /// Returns the number of randomized elements below the persistent root.

// randomized_element_tree.rs:L335:C056
// /// Returns the deepest randomized element below the persistent root.

// randomized_element_tree.rs:L336:C057
// ///

// randomized_element_tree.rs:L337:C058
// /// A snapshot with no descendants has depth zero.

// randomized_element_tree.rs:L352:C059
// /// Returns the stable element IDs in depth-first order.

// randomized_element_tree.rs:L360:C060
// /// Returns the number of descendants backed by persistent child entities.

// randomized_element_tree.rs:L371:C061
// /// Returns the number of interaction handlers in the generated tree.

// randomized_element_tree.rs:L393:C062
// /// Returns element IDs for keyed nodes, matching the `"randomized-element"` entries

// randomized_element_tree.rs:L394:C063
// /// whose element state is recorded during `request_layout`.

// randomized_element_tree.rs:L409:C064
// /// A requested class of deterministic randomized-tree mutation.

// randomized_element_tree.rs:L412:C065
// /// Change the root background color.

// randomized_element_tree.rs:L414:C066
// /// Change the root opacity.

// randomized_element_tree.rs:L416:C067
// /// Change the root border.

// randomized_element_tree.rs:L418:C068
// /// Change the root width and height.

// randomized_element_tree.rs:L420:C069
// /// Toggle clipping on the root.

// randomized_element_tree.rs:L422:C070
// /// Toggle root visibility.

// randomized_element_tree.rs:L424:C071
// /// Change one field of the root's inherited default text style.

// randomized_element_tree.rs:L426:C072
// /// Cycle the root's optional scope wrapper element ID.

// randomized_element_tree.rs:L428:C073
// /// Change a seeded random descendant's colors.

// randomized_element_tree.rs:L430:C074
// /// Change a seeded random descendant's opacity.

// randomized_element_tree.rs:L432:C075
// /// Change a seeded random descendant's border.

// randomized_element_tree.rs:L434:C076
// /// Change a seeded random descendant's width and height.

// randomized_element_tree.rs:L436:C077
// /// Toggle clipping on a seeded random descendant.

// randomized_element_tree.rs:L438:C078
// /// Toggle visibility on a seeded random descendant.

// randomized_element_tree.rs:L440:C079
// /// Change a seeded random descendant's text, adding text to one that had none or

// randomized_element_tree.rs:L441:C080
// /// removing it from one that didn't always have it.

// randomized_element_tree.rs:L443:C081
// /// Toggle `Display::None` on a seeded random descendant.

// randomized_element_tree.rs:L445:C082
// /// Mutate layout properties (`auto` sizing, `rems`, margin, flex grow/shrink,

// randomized_element_tree.rs:L446:C083
// /// direction, wrap, alignment, aspect ratio, unkeyed ID) on a seeded random descendant.

// randomized_element_tree.rs:L448:C084
// /// Mutate text styling (`color`, `font_size`, `line_height`, `white_space`,

// randomized_element_tree.rs:L449:C085
// /// `text_overflow`, `line_clamp`, `text_align`, runs/interactive text) on a descendant.

// randomized_element_tree.rs:L451:C086
// /// Mutate a descendant's measured leaf or inferred-size list content.

// randomized_element_tree.rs:L453:C087
// /// Mutate a descendant's deferred anchored popup.

// randomized_element_tree.rs:L455:C088
// /// Reorder a seeded random descendant among its siblings.

// randomized_element_tree.rs:L457:C089
// /// Insert a generated descendant below a seeded random parent.

// randomized_element_tree.rs:L459:C090
// /// Remove a seeded random descendant and its subtree.

// randomized_element_tree.rs:L461:C091
// /// Remove a seeded random childless descendant. Unlike [`Self::Remove`] this changes

// randomized_element_tree.rs:L462:C092
// /// the element count by exactly one, so it can alternate with [`Self::Insert`] in a

// randomized_element_tree.rs:L463:C093
// /// long benchmark loop without the tree collapsing or growing.

// randomized_element_tree.rs:L468:C094
// /// Every supported mutation kind, suitable for parameterized tests and benchmarks.

// randomized_element_tree.rs:L497:C095
// /// A deterministic mutation applied to a [`RandomizedElementTree`].

// randomized_element_tree.rs:L500:C096
// /// Changed the root background color.

// randomized_element_tree.rs:L502:C097
// /// Changed the root opacity.

// randomized_element_tree.rs:L504:C098
// /// Changed the root border.

// randomized_element_tree.rs:L506:C099
// /// Changed the root width and height.

// randomized_element_tree.rs:L508:C100
// /// Toggled clipping on the root.

// randomized_element_tree.rs:L510:C101
// /// Toggled root visibility.

// randomized_element_tree.rs:L512:C102
// /// Changed the root's inherited default text style.

// randomized_element_tree.rs:L514:C103
// /// Changed the root's scope wrapper element ID.

// randomized_element_tree.rs:L516:C104
// /// Changed a descendant's colors.

// randomized_element_tree.rs:L518:C105
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L521:C106
// /// Changed a descendant's opacity.

// randomized_element_tree.rs:L523:C107
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L526:C108
// /// Changed a descendant's border.

// randomized_element_tree.rs:L528:C109
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L531:C110
// /// Changed a descendant's width and height.

// randomized_element_tree.rs:L533:C111
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L536:C112
// /// Toggled clipping on a descendant.

// randomized_element_tree.rs:L538:C113
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L541:C114
// /// Toggled a descendant's visibility.

// randomized_element_tree.rs:L543:C115
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L546:C116
// /// Changed a descendant's text.

// randomized_element_tree.rs:L548:C117
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L551:C118
// /// Toggled `Display::None` on a descendant.

// randomized_element_tree.rs:L553:C119
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L556:C120
// /// Changed a descendant's layout properties.

// randomized_element_tree.rs:L558:C121
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L561:C122
// /// Changed a descendant's text styling.

// randomized_element_tree.rs:L563:C123
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L566:C124
// /// Changed a descendant's measured leaf or list content.

// randomized_element_tree.rs:L568:C125
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L571:C126
// /// Changed a descendant's deferred anchored popup.

// randomized_element_tree.rs:L573:C127
// /// The stable ID of the mutated element.

// randomized_element_tree.rs:L576:C128
// /// Moved an element to a different position among its siblings.

// randomized_element_tree.rs:L578:C129
// /// The stable ID of the moved element.

// randomized_element_tree.rs:L580:C130
// /// The stable ID of its parent, or `None` for the persistent root.

// randomized_element_tree.rs:L582:C131
// /// The element's previous position.

// randomized_element_tree.rs:L584:C132
// /// The element's new position.

// randomized_element_tree.rs:L587:C133
// /// Inserted a newly generated element.

// randomized_element_tree.rs:L589:C134
// /// The stable ID of the inserted element.

// randomized_element_tree.rs:L591:C135
// /// The stable ID of its parent, or `None` for the persistent root.

// randomized_element_tree.rs:L593:C136
// /// The position of the inserted element.

// randomized_element_tree.rs:L596:C137
// /// Removed an element and all of its descendants.

// randomized_element_tree.rs:L598:C138
// /// The stable ID of the removed element.

// randomized_element_tree.rs:L600:C139
// /// The stable ID of its parent, or `None` for the persistent root.

// randomized_element_tree.rs:L602:C140
// /// The former position of the removed element.

// randomized_element_tree.rs:L604:C141
// /// The total number of elements removed with the subtree.

// randomized_element_tree.rs:L609:C142
// /// Where the elements changed by one frame sit relative to each other.

// randomized_element_tree.rs:L612:C143
// /// Inside one random entity's subtree, as a user action or one component's state

// randomized_element_tree.rs:L613:C144
// /// change would be; the change reaches the rest of the tree only if the subtree has

// randomized_element_tree.rs:L614:C145
// /// fewer elements than are changing (a common ancestor changing).

// randomized_element_tree.rs:L616:C146
// /// Anywhere in the tree, uniformly: the worst case for a renderer that reuses clean

// randomized_element_tree.rs:L617:C147
// /// subtrees, since every changed element may sit in a different one.

// randomized_element_tree.rs:L621:C148
// /// What [`RandomizedElementTree::recolor_children`] changed.

// randomized_element_tree.rs:L624:C149
// /// Descendants whose background changed.

// randomized_element_tree.rs:L626:C150
// /// Entity boundaries (or the root) notified, each once.

// randomized_element_tree.rs:L630:C151
// /// A persistent root view for randomized GPUI element-tree tests and benchmarks.

// randomized_element_tree.rs:L643:C152
// /// Generates a tree with `element_count` descendants and a mutation stream from `seed`.

// randomized_element_tree.rs:L644:C153
// ///

// randomized_element_tree.rs:L645:C154
// /// Different seeds deliberately produce wide, deep, mixed, and narrow initial topologies.

// randomized_element_tree.rs:L650:C155
// /// Generates a configured tree and creates its persistent child entities.

// randomized_element_tree.rs:L707:C156
// /// Reconstructs a tree from renderable state captured by [`Self::snapshot`].

// randomized_element_tree.rs:L721:C157
// /// Reconstructs a snapshot while preserving its randomized entity boundaries.

// randomized_element_tree.rs:L731:C158
// /// Captures all state that affects rendering and future element IDs.

// randomized_element_tree.rs:L736:C159
// /// Clears render work accumulated since construction or the previous reset.

// randomized_element_tree.rs:L742:C160
// /// Returns work accumulated since construction or the previous reset.

// randomized_element_tree.rs:L748:C161
// /// Applies one seeded random style or structural mutation.

// randomized_element_tree.rs:L749:C162
// ///

// randomized_element_tree.rs:L750:C163
// /// This does not notify persistent child entities. Entity-aware callers should use

// randomized_element_tree.rs:L751:C164
// /// [`Self::apply_random_mutation`] from an entity update instead.

// randomized_element_tree.rs:L759:C165
// /// Applies one seeded random mutation and notifies its nearest persistent entity boundary.

// randomized_element_tree.rs:L770:C166
// /// Applies a selected mutation kind and notifies its nearest persistent entity boundary.

// randomized_element_tree.rs:L784:C167
// /// Picks a seeded random element, at any depth, or `None` if the tree is empty.

// randomized_element_tree.rs:L791:C168
// /// Alternates an element's background between two colors without changing the tree's

// randomized_element_tree.rs:L792:C169
// /// shape, notifying its nearest persistent entity boundary. Returns `false` if the

// randomized_element_tree.rs:L793:C170
// /// element is no longer in the tree.

// randomized_element_tree.rs:L817:C171
// /// Gives every element a new ID, as when a list's items are keyed by data that

// randomized_element_tree.rs:L818:C172
// /// changes every frame, and re-renders the whole tree. Nothing else changes, so each

// randomized_element_tree.rs:L819:C173
// /// element's state is lost but its layout and paint are as before.

// randomized_element_tree.rs:L825:C174
// /// Generates and inserts an element below a seeded random parent.

// randomized_element_tree.rs:L826:C175
// ///

// randomized_element_tree.rs:L827:C176
// /// This does not synchronize or notify persistent child entities. Entity-aware callers should

// randomized_element_tree.rs:L828:C177
// /// use [`Self::apply_mutation`] with [`RandomizedElementTreeMutationKind::Insert`].

// randomized_element_tree.rs:L833:C178
// /// Removes a seeded random element and its subtree.

// randomized_element_tree.rs:L834:C179
// ///

// randomized_element_tree.rs:L835:C180
// /// This does not synchronize or notify persistent child entities. Entity-aware callers should

// randomized_element_tree.rs:L836:C181
// /// use [`Self::apply_mutation`] with [`RandomizedElementTreeMutationKind::Remove`].

// randomized_element_tree.rs:L1014:C182
// /// Recolors `count` distinct seeded random descendants in one pass and notifies each

// randomized_element_tree.rs:L1015:C183
// /// affected entity boundary once (the root, for descendants owned by no entity).

// randomized_element_tree.rs:L1016:C184
// /// Returns how many descendants changed and how many boundaries were notified.

// randomized_element_tree.rs:L1017:C185
// ///

// randomized_element_tree.rs:L1018:C186
// /// This is the "share of the scene changing per frame" knob: `count` calls to

// randomized_element_tree.rs:L1019:C187
// /// [`Self::apply_mutation`] would each walk the tree and notify separately, costing

// randomized_element_tree.rs:L1020:C188
// /// more than the frame being measured once `count` is a fair share of the tree.

// randomized_element_tree.rs:L1032:C189
// // Order the paths so one random entity's subtree comes first: the change

// randomized_element_tree.rs:L1033:C190
// // stays inside that entity unless there is more of it than the subtree.

// randomized_element_tree.rs:L1052:C191
// // A partial Fisher–Yates shuffle over the first `count` slots: for `Spread`, a

// randomized_element_tree.rs:L1053:C192
// // uniform sample of the tree; for `Localized`, a uniform sample of the chosen

// randomized_element_tree.rs:L1054:C193
// // subtree, spilling into the rest only once the subtree is exhausted.

// randomized_element_tree.rs:L1091:C194
// // Notifying a view also re-renders its ancestors, so this reaches the view that

// randomized_element_tree.rs:L1092:C195
// // passes a cached entity's size to `.cached(style)` too.

// randomized_element_tree.rs:L1114:C196
// // Occasionally collapse an axis to exercise empty bounds.

// randomized_element_tree.rs:L1327:C197
// // Shrinks with a window smaller than the root, so resizing it changes layout.

// randomized_element_tree.rs:L1344:C198
// /// Element IDs carry the tree's ID generation above this bit, so churning IDs never

// randomized_element_tree.rs:L1345:C199
// /// changes the element number the low bits identify.

// randomized_element_tree.rs:L1422:C200
// // Drawn only when enabled, so trees without animations keep the same RNG stream.

// randomized_element_tree.rs:L1491:C201
// /// Index into [`LABELS`] of the element's text. Not drawn when generating a tree, so

// randomized_element_tree.rs:L1492:C202
// /// adding it left every seed's tree as it was.

// randomized_element_tree.rs:L1494:C203
// /// Additional layout and measured-content state used when `rich_layout` is enabled.

// randomized_element_tree.rs:L1804:C204
// // Usually tweak a single field so minimal-change invalidation edge cases get tested.

// randomized_element_tree.rs:L2254:C205
// /// The texts an element can show. Elements whose number is 1 more than a multiple of 4

// randomized_element_tree.rs:L2255:C206
// /// show the first; others show text only once a mutation changes their label.
