// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module terminalelement

// terminal_element.rs:L34:C001
// /// The information generated during layout that is necessary for painting.

// terminal_element.rs:L52:C002
// /// Helper struct for converting terminal cursor points to displayed cursor points.

// terminal_element.rs:L96:C003
// /// A batched text run that combines multiple adjacent cells with the same style

// terminal_element.rs:L113:C004
// // Pre-allocate for typical line length

// terminal_element.rs:L182:C005
// /// Block element glyphs are painted on a subcell grid: each terminal cell is

// terminal_element.rs:L183:C006
// /// divided into 8 columns (for eighth blocks) and 24 lines (LCM of the 8-way

// terminal_element.rs:L184:C007
// /// splits of eighth blocks and the 3-way splits of sextants).

// terminal_element.rs:L270:C008
// /// Represents a rectangular region with a specific color on a logical grid.

// terminal_element.rs:L307:C009
// /// Check if this region can be merged with another region

// terminal_element.rs:L313:C010
// // Check if regions are adjacent horizontally

// terminal_element.rs:L318:C011
// // Check if regions are adjacent vertically with same column span

// terminal_element.rs:L326:C012
// /// Merge this region with another region

// terminal_element.rs:L360:C013
// /// Merge grid regions to minimize the number of rectangles.

// terminal_element.rs:L369:C014
// // Keep merging until no more merges are possible

// terminal_element.rs:L392:C015
// /// The GPUI element that paints the terminal.

// terminal_element.rs:L393:C016
// /// We need to keep a reference to the model for mouse events, do we need it for any other terminal stuff, or can we move that to connection?

// terminal_element.rs:L453:C017
// // A grid repeats few color pairs, and each contrast check costs several `powf` calls

// terminal_element.rs:L454:C018
// // (dozens when the color needs adjusting).

// terminal_element.rs:L457:C019
// // Pre-allocate with estimated capacity to reduce reallocations

// terminal_element.rs:L459:C020
// // Estimate ~10 cells per run

// terminal_element.rs:L460:C021
// // Estimate ~20 cells per background region

// terminal_element.rs:L466:C022
// // Collect background regions for efficient merging

// terminal_element.rs:L470:C023
// // First pass: collect all cells and their backgrounds

// terminal_element.rs:L475:C024
// // Flush any existing batch at line boundaries

// terminal_element.rs:L491:C025
// // Collect background regions (skip default background)

// terminal_element.rs:L496:C026
// // Try to extend the last region if it's on the same line with the same color

// terminal_element.rs:L508:C027
// // Skip wide character spacers - they're just placeholders for the second cell of wide characters

// terminal_element.rs:L517:C028
// // Skip spaces that follow cells with extras (emoji variation sequences)

// terminal_element.rs:L522:C029
// // Update tracking for next iteration

// terminal_element.rs:L526:C030
// //Layout current cell text

// terminal_element.rs:L557:C031
// // Try to batch with existing run

// terminal_element.rs:L569:C032
// // Flush current batch and start new one

// terminal_element.rs:L584:C033
// // Start new batch

// terminal_element.rs:L601:C034
// // Flush any remaining batch

// terminal_element.rs:L606:C035
// // Second pass: merge background regions and convert to layout rects

// terminal_element.rs:L609:C036
// // Estimate 2 rects per merged region

// terminal_element.rs:L611:C037
// // Convert merged regions to layout rects

// terminal_element.rs:L612:C038
// // Since LayoutRect only supports single-line rectangles, we need to split multi-line regions

// terminal_element.rs:L643:C039
// /// Computes the cursor position based on the cursor point and terminal dimensions.

// terminal_element.rs:L649:C040
// // When on pixel boundaries round the origin down

// terminal_element.rs:L659:C041
// /// Checks if a character is a decorative block/box-like character that should

// terminal_element.rs:L660:C042
// /// preserve its exact colors without contrast adjustment.

// terminal_element.rs:L661:C043
// ///

// terminal_element.rs:L662:C044
// /// This specifically targets characters used as visual connectors, separators,

// terminal_element.rs:L663:C045
// /// and borders where color matching with adjacent backgrounds is critical.

// terminal_element.rs:L664:C046
// /// Regular icons (git, folders, etc.) are excluded as they need to remain readable.

// terminal_element.rs:L665:C047
// ///

// terminal_element.rs:L666:C048
// /// Fixes https://github.com/zed-industries/zed/issues/34234

// terminal_element.rs:L670:C049
// // Unicode Box Drawing and Block Elements

// terminal_element.rs:L671:C050
// // Box Drawing (└ ┐ ─ │ etc.)

// terminal_element.rs:L672:C051
// // Block Elements (▀ ▄ █ ░ ▒ ▓ etc.)

// terminal_element.rs:L673:C052
// // Geometric Shapes (■ ▶ ● etc. - includes triangular/circular separators)

// terminal_element.rs:L674:C053
// // Symbols for Legacy Computing sextants used by terminal QR renderers

// terminal_element.rs:L676:C054
// // Private Use Area - Powerline separator symbols only

// terminal_element.rs:L677:C055
// // Powerline separators: triangles (E0B0-E0B3) and half circles (E0B4-E0B7)

// terminal_element.rs:L678:C056
// // Powerline separators: corner triangles

// terminal_element.rs:L679:C057
// // Powerline separators: flames (E0C0-E0C3), pixelated (E0C4-E0C7), and ice (E0C8 & E0CA)

// terminal_element.rs:L680:C058
// // Powerline separators: honeycombs (E0CC-E0CD) and lego (E0CE-E0D1)

// terminal_element.rs:L681:C059
// // Powerline separators: trapezoid (E0D2 & E0D4) and inverted triangles (E0D6-E0D7)

// terminal_element.rs:L685:C060
// /// Whether the application explicitly picked this foreground color and does not

// terminal_element.rs:L686:C061
// /// want it adjusted for contrast: 24-bit true color (`\e[38;2;R;G;Bm`) or a

// terminal_element.rs:L687:C062
// /// specific entry in the 256-color palette (`\e[38;5;Nm`) where N >= 16 (the

// terminal_element.rs:L688:C063
// /// 6x6x6 cube at 16..=231 and the 24-step grayscale ramp at 232..=255).

// terminal_element.rs:L689:C064
// /// Indices 0..=15 still go through contrast adjustment since those map to

// terminal_element.rs:L690:C065
// /// theme-defined ANSI colors that can clash with the theme background.

// terminal_element.rs:L695:C066
// /// Returns the filled subcells of a sextant character as a bitmap, where

// terminal_element.rs:L696:C067
// /// bit `row * 2 + column` is set when that 2x3 subcell is filled.

// terminal_element.rs:L697:C068
// ///

// terminal_element.rs:L698:C069
// /// U+1FB00..=U+1FB3B enumerate all 2x3 fill combinations except the four

// terminal_element.rs:L699:C070
// /// that already exist as Block Elements (empty, `▌` = 0b010101,

// terminal_element.rs:L700:C071
// /// `▐` = 0b101010, and `█` = 0b111111), hence the gap adjustments.

// terminal_element.rs:L710:C072
// /// Returns the filled quadrants of a quadrant character as a bitmap, where

// terminal_element.rs:L711:C073
// /// bit `row * 2 + column` is set when that 2x2 subcell is filled.

// terminal_element.rs:L728:C074
// /// Returns `(column, line, num_of_columns, num_of_lines)` in subcell units

// terminal_element.rs:L729:C075
// /// for block element characters that consist of a single rectangle.

// terminal_element.rs:L733:C076
// // ▀ upper half

// terminal_element.rs:L735:C077
// // ▁▂▃▄▅▆▇█ lower blocks of 1..=8 eighths

// terminal_element.rs:L740:C078
// // ▉▊▋▌▍▎▏ left blocks of 7..=1 eighths

// terminal_element.rs:L742:C079
// // ▐ right half

// terminal_element.rs:L744:C080
// // ▔ upper eighth

// terminal_element.rs:L746:C081
// // ▕ right eighth

// terminal_element.rs:L752:C082
// /// Approximates the shade characters `░▒▓` with the foreground color at

// terminal_element.rs:L753:C083
// /// reduced opacity instead of the stipple patterns fonts use, trading

// terminal_element.rs:L754:C084
// /// pattern fidelity for seamless cell coverage.

// terminal_element.rs:L843:C085
// // Extend the previous region when possible (e.g. runs of `█` in a QR

// terminal_element.rs:L844:C086
// // code) to keep the quadratic merge pass over a small input.

// terminal_element.rs:L876:C087
// /// Converts the Alacritty cell styles to GPUI text styles and background color.

// terminal_element.rs:L901:C088
// // Use a dim multiplier that stays close to the existing Alacritty look.

// terminal_element.rs:L1100:C089
// // Our default UI font size is 14px on a 16px base scale.

// terminal_element.rs:L1101:C090
// // This means the default UI font size is 0.875rems.

// terminal_element.rs:L1104:C091
// // We then determine the delta between a single rem and the default font

// terminal_element.rs:L1105:C092
// // size scale.

// terminal_element.rs:L1108:C093
// // Finally, we add this delta to 1rem to get the scale factor that

// terminal_element.rs:L1109:C094
// // should be used to scale up the UI.

// terminal_element.rs:L1144:C095
// // Round up to a whole device pixel to prevent pixel snapping from rounding down,

// terminal_element.rs:L1145:C096
// // which would result in the terminal being one row short after flooring.

// terminal_element.rs:L1261:C097
// // These are going to be overridden per-cell

// terminal_element.rs:L1286:C098
// // https://github.com/zed-industries/zed/issues/2750

// terminal_element.rs:L1287:C099
// // if the terminal is one column wide, rendering 🦀

// terminal_element.rs:L1288:C100
// // causes alacritty to misbehave.

// terminal_element.rs:L1328:C101
// // Snap to device pixels to avoid subpixel jitter while resizing.

// terminal_element.rs:L1329:C102
// // Terminal rendering is grid-based; allowing fractional origins can cause the

// terminal_element.rs:L1330:C103
// // glyph rasterization to shift between frames, which looks like flicker.

// terminal_element.rs:L1395:C104
// // searches, highlights to a single range representations

// terminal_element.rs:L1405:C105
// // then have that representation be converted to the appropriate highlight data structure

// terminal_element.rs:L1409:C106
// // Calculate the intersection of the terminal's bounds with the current

// terminal_element.rs:L1410:C107
// // content mask (the visible viewport after all parent clipping).

// terminal_element.rs:L1411:C108
// // This allows us to only render cells that are actually visible, which is

// terminal_element.rs:L1412:C109
// // critical for performance when terminals are inside scrollable containers

// terminal_element.rs:L1413:C110
// // like the Agent Panel thread view.

// terminal_element.rs:L1414:C111
// //

// terminal_element.rs:L1415:C112
// // This optimization is analogous to the editor optimization in PR #45077

// terminal_element.rs:L1416:C113
// // which fixed performance issues with large AutoHeight editors inside Lists.

// terminal_element.rs:L1421:C114
// // If the terminal is entirely outside the viewport, skip all cell processing.

// terminal_element.rs:L1422:C115
// // This handles the case where the terminal has been scrolled past (above or

// terminal_element.rs:L1423:C116
// // below the viewport), similar to the editor fix in PR #45077 where start_row

// terminal_element.rs:L1424:C117
// // could exceed max_row when the editor was positioned above the viewport.

// terminal_element.rs:L1431:C118
// // Fast path: terminal fully visible, no clipping needed.

// terminal_element.rs:L1432:C119
// // Avoid grouping/allocation overhead by streaming cells directly.

// terminal_element.rs:L1444:C120
// // Calculate which screen rows are visible based on pixel positions.

// terminal_element.rs:L1445:C121
// // This works for both Scrollable and Inline modes because we filter

// terminal_element.rs:L1446:C122
// // by screen position (enumerated line group index), not by the cell's

// terminal_element.rs:L1447:C123
// // internal line number (which can be negative in Scrollable mode for

// terminal_element.rs:L1448:C124
// // scrollback history).

// terminal_element.rs:L1456:C125
// // Group cells by line and filter to only the visible screen rows.

// terminal_element.rs:L1457:C126
// // skip() and take() work on enumerated line groups (screen position),

// terminal_element.rs:L1458:C127
// // making this work regardless of the actual cell.point.line values.

// terminal_element.rs:L1476:C128
// // Layout cursor. Rectangle is used for IME, so we should lay it out even

// terminal_element.rs:L1477:C129
// // if we don't end up showing it.

// terminal_element.rs:L1495:C130
// // For whitespace, use cell width to avoid cursor stretching.

// terminal_element.rs:L1496:C131
// // For other characters, use the larger of shaped width and cell width

// terminal_element.rs:L1497:C132
// // to properly cover wide characters like emojis.

// terminal_element.rs:L1694:C133
// // Paint batched text runs instead of individual cells

// terminal_element.rs:L1729:C134
// // Paint background to cover terminal text behind marked text

// terminal_element.rs:L1793:C135
// // Always return a valid selection for IME positioning,

// terminal_element.rs:L1794:C136
// // even in ALT_SCREEN mode (fullscreen TUI apps like opencode, vim, etc.)

// terminal_element.rs:L1795:C137
// // The terminal still has a cursor position that should be used for IME candidate window placement.

// terminal_element.rs:L1918:C138
// // Step 1. Normalize the points to be viewport relative.

// terminal_element.rs:L1919:C139
// // When display_offset = 1, here's how the grid is arranged:

// terminal_element.rs:L1920:C140
// //-2,0 -2,1...

// terminal_element.rs:L1921:C141
// //--- Viewport top

// terminal_element.rs:L1922:C142
// //-1,0 -1,1...

// terminal_element.rs:L1923:C143
// //--------- Terminal Top

// terminal_element.rs:L1924:C144
// // 0,0  0,1...

// terminal_element.rs:L1925:C145
// // 1,0  1,1...

// terminal_element.rs:L1926:C146
// //--- Viewport Bottom

// terminal_element.rs:L1927:C147
// // 2,0  2,1...

// terminal_element.rs:L1928:C148
// //--------- Terminal Bottom

// terminal_element.rs:L1930:C149
// // Normalize to viewport relative, from terminal relative.

// terminal_element.rs:L1931:C150
// // lines are i32s, which are negative above the top left corner of the terminal

// terminal_element.rs:L1932:C151
// // If the user has scrolled, we use the display_offset to tell us which offset

// terminal_element.rs:L1933:C152
// // of the grid data we should be looking at. But for the rendering step, we don't

// terminal_element.rs:L1934:C153
// // want negatives. We want things relative to the 'viewport' (the area of the grid

// terminal_element.rs:L1935:C154
// // which is currently shown according to the display offset)

// terminal_element.rs:L1942:C155
// // Step 2. Clamp range to viewport, and return None if it doesn't overlap

// terminal_element.rs:L1951:C156
// // Convert the start of the range to pixels

// terminal_element.rs:L1954:C157
// // Step 3. Expand ranges that cross lines into a collection of single-line ranges.

// terminal_element.rs:L1955:C158
// //  (also convert to pixels)

// terminal_element.rs:L1965:C159
// // +1 for inclusive

// terminal_element.rs:L1977:C160
// /// Converts a 2, 8, or 24 bit color ANSI color to the GPUI equivalent.

// terminal_element.rs:L1981:C161
// // Named and theme defined colors

// terminal_element.rs:L2013:C162
// // 'True' colors

// terminal_element.rs:L2015:C163
// // 8 bit, indexed colors
