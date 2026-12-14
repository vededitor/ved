// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment tokens from pinned jsx_tag_auto_close.rs.
module jsxautoclose

// Source line 18
/// Index of the named child within an open or close tag

// Source line 19
/// that corresponds to the tag name

// Source line 20
/// Note that this is not configurable, i.e. we assume the first

// Source line 21
/// named child of a tag node is the tag name

// Source line 24
/// Maximum number of parent elements to walk back when checking if an open tag

// Source line 25
/// is already closed.

// Source line 26
///

// Source line 27
/// See the comment in `generate_auto_close_edits` for more details

// Source line 128
/*
         * Naive check to see if the tag is already closed
         * Essentially all we do is count the number of open and close tags
         * with the same tag name as the open tag just entered by the user
         * The search is limited to some scope determined by
         * `ALREADY_CLOSED_PARENT_ELEMENT_WALK_BACK_LIMIT`
         *
         * The limit is preferable to walking up the tree until we find a non-tag node,
         * and then checking the entire tree, as this is unnecessarily expensive, and
         * risks false positives
         * eg. a `</div>` tag without a corresponding opening tag exists 25 lines away
         *     and the user typed in `<div>`, intuitively we still want to auto-close it because
         *     the other `</div>` tag is almost certainly not supposed to be the closing tag for the
         *     current element
         *
         * We have to walk up the tree some amount because tree-sitters error correction is not
         * designed to handle this case, and usually does not represent the tree structure
         * in the way we might expect,
         *
         * We half to walk up the tree until we hit an element with a different open tag name (`doing_deep_search == true`)
         * because tree-sitter may pair the new open tag with the root of the tree's closing tag leaving the
         * root's opening tag unclosed.
         * e.g
         *      ```
         *      <div>
         *          <div>|cursor here|
         *      </div>
         *      ```
         *     in Astro/vue/svelte tree-sitter represented the tree as
         *      (
         *          (jsx_element
         *              (jsx_opening_element
         *                  "<div>")
         *          )
         *          (jsx_element
         *              (jsx_opening_element
         *                  "<div>") // <- cursor is here
         *              (jsx_closing_element
         *                  "</div>")
         *          )
         *      )
         *     so if we only walked to the first `jsx_element` node,
         *     we would mistakenly identify the div entered by the
         *     user as already being closed, despite this clearly
         *     being false
         *
         * The errors with the tree-sitter tree caused by error correction,
         * are also why the naive algorithm was chosen, as the alternative
         * approach would be to maintain or construct a full parse tree (like tree-sitter)
         * that better represents errors in a way that we can simply check
         * the enclosing scope of the entered tag for a closing tag
         * This is far more complex and expensive, and was deemed impractical
         * given that the naive algorithm is sufficient in the majority of cases.
         */

// Source line 194
// estimate of max, not based on any data,

// Source line 195
// but trying to avoid excessive reallocation

// Source line 200
// walk down the tree until we hit the open tag

// Source line 201
// note: this is what node.parent() does internally

// Source line 269
// perf: use cursor for more efficient traversal

// Source line 270
// if child -> go to child

// Source line 271
// else if next sibling -> go to next sibling

// Source line 272
// else -> go to parent

// Source line 273
// if parent == tree_root_node -> break

// Source line 289
// perf: filter only open,close,element,erroneous nodes

// Source line 295
// skip if already closed

// Source line 498
// check again after awaiting background task before applying edits

