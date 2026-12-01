// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Exact production comments retained verbatim.
module vimobject

// object.rs:L51:C001
// /// Selects a word text object.

// object.rs:L60:C002
// /// Selects a subword text object.

// object.rs:L68:C003
// /// Selects text at the same indentation level.

// object.rs:L90:C004
// /// Operates on text within or around parentheses `()`.

// object.rs:L99:C005
// /// Operates on text within or around square brackets `[]`.

// object.rs:L108:C006
// /// Operates on text within or around angle brackets `<>`.

// object.rs:L117:C007
// /// Operates on text within or around curly brackets `{}`.

// object.rs:L165:C008
// // 1) covering -> smallest width

// object.rs:L173:C009
// // 2) next -> closest by start

// object.rs:L205:C010
// /// The innermost pair from the language's bracket queries that surrounds

// object.rs:L206:C011
// /// `relative_to` and whose delimiters form a known single-character surround

// object.rs:L207:C012
// /// pair, like Helix's tree-sitter based closest-pair matching. Returns None

// object.rs:L208:C013
// /// in buffers without bracket queries.

// object.rs:L245:C014
// // `mam` after `mim` changes the form of the current pair;

// object.rs:L246:C015
// // every other exact match expands to the enclosing pair.

// object.rs:L275:C016
// /// Bracket queries can also match multi-character delimiters (e.g. HTML

// object.rs:L276:C017
// /// element tags), which Helix's pair matching rejects.

// object.rs:L416:C018
// /// Selects a sentence text object.

// object.rs:L418:C019
// /// Selects a paragraph text object.

// object.rs:L420:C020
// /// Selects text within single quotes.

// object.rs:L422:C021
// /// Selects text within backticks.

// object.rs:L424:C022
// /// Selects text within the nearest quotes (single or double).

// object.rs:L426:C023
// /// Selects text within any type of quotes.

// object.rs:L428:C024
// /// Selects text within double quotes.

// object.rs:L430:C025
// /// Selects text within vertical bars (pipes).

// object.rs:L432:C026
// /// Selects text within the nearest brackets.

// object.rs:L434:C027
// /// Selects text within any type of brackets.

// object.rs:L436:C028
// /// Selects text within the closest surrounding pair of any type

// object.rs:L437:C029
// /// (brackets, quotes, backticks, or vertical bars), based on the

// object.rs:L438:C030
// /// language's bracket queries, like Helix's `m` text object.

// object.rs:L440:C031
// /// Selects a function argument.

// object.rs:L442:C032
// /// Selects an HTML/XML tag.

// object.rs:L444:C033
// /// Selects a method or function.

// object.rs:L446:C034
// /// Selects a class definition.

// object.rs:L448:C035
// /// Selects a comment block.

// object.rs:L450:C036
// /// Selects the entire file.

// object.rs:L570:C037
// // Shouldn't execute a text object in insert mode. Ignoring

// object.rs:L689:C038
// // For iw with count > 1, vim includes trailing whitespace

// object.rs:L707:C039
// //change others later

// object.rs:L718:C040
// // Find innermost range directly without collecting all ranges

// object.rs:L722:C041
// // First pass: find innermost enclosing range

// object.rs:L749:C042
// // Fallback: find nearest pair if not inside any quotes

// object.rs:L792:C043
// // Find innermost enclosing bracket range

// object.rs:L822:C044
// // Fallback: find nearest bracket pair if not inside any

// object.rs:L912:C045
// /// Returns a range that surrounds the word `relative_to` is in.

// object.rs:L913:C046
// ///

// object.rs:L914:C047
// /// If `relative_to` is at the start of a word, return the word.

// object.rs:L915:C048
// /// If `relative_to` is between words, return the space between.

// object.rs:L916:C049
// /// If `times` > 1, extend to include additional words.

// object.rs:L923:C050
// // Use motion::right so that we consider the character under the cursor when looking for the start

// object.rs:L950:C051
// // Skip whitespace but not punctuation (punctuation is its own word unit).

// object.rs:L978:C052
// // Use motion::right so that we consider the character under the cursor when looking for the start

// object.rs:L1112:C053
// /// Returns a range that surrounds the word and following whitespace

// object.rs:L1113:C054
// /// relative_to is in.

// object.rs:L1114:C055
// ///

// object.rs:L1115:C056
// /// If `relative_to` is at the start of a word, return the word and following whitespace.

// object.rs:L1116:C057
// /// If `relative_to` is between words, return the whitespace back and the following word.

// object.rs:L1117:C058
// ///

// object.rs:L1118:C059
// /// if in word

// object.rs:L1119:C060
// ///   delete that word

// object.rs:L1120:C061
// ///   if there is whitespace following the word, delete that as well

// object.rs:L1121:C062
// ///   otherwise, delete any preceding whitespace

// object.rs:L1122:C063
// /// otherwise

// object.rs:L1123:C064
// ///   delete whitespace around cursor

// object.rs:L1124:C065
// ///   delete word following the cursor

// object.rs:L1125:C066
// /// If `times` > 1, extend to include additional words.

// object.rs:L1155:C067
// // Use motion::right so that we consider the character under the cursor when looking for the start

// object.rs:L1207:C068
// // For first word on line, trim indentation

// object.rs:L1478:C069
// // Loop backwards until we find a non-blank line with less indent

// object.rs:L1487:C070
// // When around is true, include the first line with less indent

// object.rs:L1495:C071
// // Loop forwards until we find a non-blank line with less indent

// object.rs:L1505:C072
// // When around is true and including below, include this line

// object.rs:L1530:C073
// // Search backwards for the previous sentence end or current sentence start. Include the character under relative_to

// object.rs:L1548:C074
// // Search forward for the end of the current sentence or if we are between sentences, the start of the next one

// object.rs:L1588:C075
// // We are at a double newline. This position is a sentence end.

// object.rs:L1593:C076
// // The next text is not a valid whitespace. This is not a sentence end

// object.rs:L1612:C077
// /// Expands the passed range to include whitespace on one side or the other in a line. Attempts to add the

// object.rs:L1613:C078
// /// whitespace to the end first and falls back to the start if there was none.

// object.rs:L1634:C079
// // Found non whitespace. Quit out.

// object.rs:L1656:C080
// /// If not `around` (i.e. inner), returns a range that surrounds the paragraph

// object.rs:L1657:C081
// /// where `relative_to` is in. If `around`, principally returns the range ending

// object.rs:L1658:C082
// /// at the end of the next paragraph.

// object.rs:L1659:C083
// ///

// object.rs:L1660:C084
// /// Here, the "paragraph" is defined as a block of non-blank lines or a block of

// object.rs:L1661:C085
// /// blank lines. If the paragraph ends with a trailing newline (i.e. not with

// object.rs:L1662:C086
// /// EOF), the returned range ends at the trailing newline of the paragraph (i.e.

// object.rs:L1663:C087
// /// the trailing newline is not subject to subsequent operations).

// object.rs:L1664:C088
// ///

// object.rs:L1665:C089
// /// Edge cases:

// object.rs:L1666:C090
// /// - If `around` and if the current paragraph is the last paragraph of the

// object.rs:L1667:C091
// ///   file and is blank, then the selection results in an error.

// object.rs:L1668:C092
// /// - If `around` and if the current paragraph is the last paragraph of the

// object.rs:L1669:C093
// ///   file and is not blank, then the returned range starts at the start of the

// object.rs:L1670:C094
// ///   previous paragraph, if it exists.

// object.rs:L1716:C095
// /// Returns a position of the start of the current paragraph, where a paragraph

// object.rs:L1717:C096
// /// is defined as a run of non-blank lines or a run of blank lines.

// object.rs:L1738:C097
// /// Returns a position of the end of the current paragraph, where a paragraph

// object.rs:L1739:C098
// /// is defined as a run of non-blank lines or a run of blank lines.

// object.rs:L1740:C099
// /// The trailing newline is excluded from the paragraph.

// object.rs:L1897:C100
// // Adjust selection to remove leading and trailing whitespace for multiline inner brackets
