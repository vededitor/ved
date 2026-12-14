// SPDX-License-Identifier: Apache-2.0
// Exact source comment ledger; V algorithm commentary lives beside the translated bodies.
module utilpaths

// paths.rs:L22:C0001
// /// Returns the path to the user's home directory.

// paths.rs:L23:C0002
// ///

// paths.rs:L24:C0003
// /// This crate's own tests see a fixed fake path. Every other build, including

// paths.rs:L25:C0004
// /// builds with `test-support`, sees the real home directory.

// paths.rs:L45:C0005
// /// Compacts a given file path by replacing the user's home directory

// paths.rs:L46:C0006
// /// prefix with a tilde (`~`).

// paths.rs:L47:C0007
// ///

// paths.rs:L48:C0008
// /// # Returns

// paths.rs:L49:C0009
// ///

// paths.rs:L50:C0010
// /// * A `PathBuf` containing the compacted file path. If the input path

// paths.rs:L51:C0011
// ///   does not have the user's home directory prefix, or if we are not on

// paths.rs:L52:C0012
// ///   Linux or macOS, the original path is returned unchanged.

// paths.rs:L55:C0013
// /// Returns a file's extension or, if the file is hidden, its name without the leading dot

// paths.rs:L65:C0014
// /// Converts a local path to one that can be used inside of WSL.

// paths.rs:L66:C0015
// /// Returns `None` if the path cannot be converted into a WSL one (network share).

// paths.rs:L69:C0016
// /// Returns a file's "full" joined collection of extensions, in the case where a file does not

// paths.rs:L70:C0017
// /// just have a singular extension but instead has multiple (e.g File.tar.gz, Component.stories.tsx)

// paths.rs:L71:C0018
// ///

// paths.rs:L72:C0019
// /// Will provide back the extensions joined together such as tar.gz or stories.tsx

// paths.rs:L75:C0020
// /// Try to make a shell-safe representation of the path.

// paths.rs:L115:C0021
// // quite sketchy to convert this back to path at the end, but a lot of functions only accept paths

// paths.rs:L116:C0022
// // todo: ideally rework them..?

// paths.rs:L149:C0023
// // Skip the part with the file name extension

// paths.rs:L175:C0024
// /// Case-insensitive ASCII comparison of a path component to a literal

// paths.rs:L176:C0025
// /// folder name. macOS and Windows use case-insensitive filesystems by

// paths.rs:L177:C0026
// /// default, so a path like `.ZED/settings.json` resolves to the same

// paths.rs:L178:C0027
// /// inode as the lowercase form. A case-sensitive `==` check would miss

// paths.rs:L179:C0028
// /// those and let a malicious settings author bypass classifiers with

// paths.rs:L180:C0029
// /// unusual casing. Callers should restrict `name` to ASCII; for ASCII

// paths.rs:L181:C0030
// /// inputs `eq_ignore_ascii_case` is safe and stable across platforms.

// paths.rs:L209:C0031
// /// Normalizes a path by resolving `.` and `..` components without

// paths.rs:L210:C0032
// /// requiring the path to exist on disk (unlike `canonicalize`).

// paths.rs:L239:C0033
// /// In memory, this is identical to `Path`. On non-Windows conversions to this type are no-ops. On

// paths.rs:L240:C0034
// /// windows, these conversions sanitize UNC paths by removing the `\\\\?\\` prefix.

// paths.rs:L255:C0035
// // safe because `Path` and `SanitizedPath` have the same repr and Drop impl

// paths.rs:L260:C0036
// // safe because `Path` and `SanitizedPath` have the same repr and Drop impl

// paths.rs:L272:C0037
// // safe because `Path` and `SanitizedPath` have the same repr and Drop impl

// paths.rs:L285:C0038
// // safe because `Path` and `SanitizedPath` have the same repr and Drop impl

// paths.rs:L290:C0039
// // safe because `Path` and `SanitizedPath` have the same repr and Drop impl

// paths.rs:L346:C0040
// // safe because `Path` and `SanitizedPath` have the same repr and Drop impl

// paths.rs:L405:C0041
// /// Copied from stdlib where it's unstable.

// paths.rs:L406:C0042
// ///

// paths.rs:L407:C0043
// /// Normalize a path, including `..` without traversing the filesystem.

// paths.rs:L408:C0044
// ///

// paths.rs:L409:C0045
// /// Returns an error if normalization would leave leading `..` components.

// paths.rs:L410:C0046
// ///

// paths.rs:L411:C0047
// /// <div class="warning">

// paths.rs:L412:C0048
// ///

// paths.rs:L413:C0049
// /// This function always resolves `..` to the "lexical" parent.

// paths.rs:L414:C0050
// /// That is "a/b/../c" will always resolve to `a/c` which can change the meaning of the path.

// paths.rs:L415:C0051
// /// In particular, `a/c` and `a/b/../c` are distinct on many systems because `b` may be a symbolic link, so its parent isn't `a`.

// paths.rs:L416:C0052
// ///

// paths.rs:L417:C0053
// /// </div>

// paths.rs:L418:C0054
// ///

// paths.rs:L419:C0055
// /// [`path::absolute`](absolute) is an alternative that preserves `..`.

// paths.rs:L420:C0056
// /// Or [`Path::canonicalize`] can be used to resolve any `..` by querying the filesystem.

// paths.rs:L427:C0057
// // Find the root, if any, and add it to the lexical path.

// paths.rs:L428:C0058
// // Here we treat the Windows path "C:\" as a single "root" even though

// paths.rs:L429:C0059
// // `components` splits it into two: (Prefix, RootDir).

// paths.rs:L456:C0060
// // It's an error if ParentDir causes us to go above the "root".

// paths.rs:L469:C0061
// /// Insert `path` into a set of "subtree" grants, keeping the set minimal.

// paths.rs:L470:C0062
// ///

// paths.rs:L471:C0063
// /// A subtree grant covers a path and all of its descendants. Insertion is a

// paths.rs:L472:C0064
// /// no-op when `path` is already covered by an existing (equal-or-broader)

// paths.rs:L473:C0065
// /// entry; otherwise `path` is added and any now-subsumed descendant entries

// paths.rs:L474:C0066
// /// are pruned. Containment is purely lexical (component-wise `starts_with`),

// paths.rs:L475:C0067
// /// so callers should normalize paths (e.g. via [`normalize_lexically`]) before

// paths.rs:L476:C0068
// /// inserting, otherwise `..` components can defeat the containment checks.

// paths.rs:L485:C0069
// /// Whether `path` sits under (or exactly equals) any of the given subtree

// paths.rs:L486:C0070
// /// grants. As with [`insert_subtree`], containment is purely lexical, so

// paths.rs:L487:C0071
// /// callers should pass normalized paths.

// paths.rs:L492:C0072
// /// A delimiter to use in `path_query:row_number:column_number` strings parsing.

// paths.rs:L517:C0073
// /// A representation of a path-like string with optional row and column numbers.

// paths.rs:L518:C0074
// /// Matching values example: `te`, `test.rs:22`, `te:22:5`, `test.c(22)`, `test.c(22,5)`etc.

// paths.rs:L523:C0075
// // Absent if row is absent.

// paths.rs:L528:C0076
// /// Returns a PathWithPosition from a path.

// paths.rs:L537:C0077
// /// Parses a string that possibly has `:row:column` or `(row, column)` suffix.

// paths.rs:L538:C0078
// /// Parenthesis format is used by [MSBuild](https://learn.microsoft.com/en-us/visualstudio/msbuild/msbuild-diagnostic-format-for-tasks) compatible tools

// paths.rs:L539:C0079
// /// Ignores trailing `:`s, so `test.rs:22:` is parsed as `test.rs:22`.

// paths.rs:L540:C0080
// /// If the suffix parsing fails, the whole string is parsed as a path.

// paths.rs:L541:C0081
// ///

// paths.rs:L542:C0082
// /// Be mindful that `test_file:10:1:` is a valid posix filename.

// paths.rs:L543:C0083
// /// `PathWithPosition` class assumes that the ending position-like suffix is **not** part of the filename.

// paths.rs:L544:C0084
// ///

// paths.rs:L545:C0085
// /// # Examples

// paths.rs:L546:C0086
// ///

// paths.rs:L547:C0087
// /// ```

// paths.rs:L548:C0088
// /// # use util::paths::PathWithPosition;

// paths.rs:L549:C0089
// /// # use std::path::PathBuf;

// paths.rs:L550:C0090
// /// assert_eq!(PathWithPosition::parse_str("test_file"), PathWithPosition {

// paths.rs:L551:C0091
// ///     path: PathBuf::from("test_file"),

// paths.rs:L552:C0092
// ///     row: None,

// paths.rs:L553:C0093
// ///     column: None,

// paths.rs:L554:C0094
// /// });

// paths.rs:L555:C0095
// /// assert_eq!(PathWithPosition::parse_str("test_file:10"), PathWithPosition {

// paths.rs:L556:C0096
// ///     path: PathBuf::from("test_file"),

// paths.rs:L557:C0097
// ///     row: Some(10),

// paths.rs:L558:C0098
// ///     column: None,

// paths.rs:L559:C0099
// /// });

// paths.rs:L560:C0100
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs"), PathWithPosition {

// paths.rs:L561:C0101
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L562:C0102
// ///     row: None,

// paths.rs:L563:C0103
// ///     column: None,

// paths.rs:L564:C0104
// /// });

// paths.rs:L565:C0105
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:1"), PathWithPosition {

// paths.rs:L566:C0106
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L567:C0107
// ///     row: Some(1),

// paths.rs:L568:C0108
// ///     column: None,

// paths.rs:L569:C0109
// /// });

// paths.rs:L570:C0110
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:1:2"), PathWithPosition {

// paths.rs:L571:C0111
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L572:C0112
// ///     row: Some(1),

// paths.rs:L573:C0113
// ///     column: Some(2),

// paths.rs:L574:C0114
// /// });

// paths.rs:L575:C0115
// /// ```

// paths.rs:L576:C0116
// ///

// paths.rs:L577:C0117
// /// # Expected parsing results when encounter ill-formatted inputs.

// paths.rs:L578:C0118
// /// ```

// paths.rs:L579:C0119
// /// # use util::paths::PathWithPosition;

// paths.rs:L580:C0120
// /// # use std::path::PathBuf;

// paths.rs:L581:C0121
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:a"), PathWithPosition {

// paths.rs:L582:C0122
// ///     path: PathBuf::from("test_file.rs:a"),

// paths.rs:L583:C0123
// ///     row: None,

// paths.rs:L584:C0124
// ///     column: None,

// paths.rs:L585:C0125
// /// });

// paths.rs:L586:C0126
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:a:b"), PathWithPosition {

// paths.rs:L587:C0127
// ///     path: PathBuf::from("test_file.rs:a:b"),

// paths.rs:L588:C0128
// ///     row: None,

// paths.rs:L589:C0129
// ///     column: None,

// paths.rs:L590:C0130
// /// });

// paths.rs:L591:C0131
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs"), PathWithPosition {

// paths.rs:L592:C0132
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L593:C0133
// ///     row: None,

// paths.rs:L594:C0134
// ///     column: None,

// paths.rs:L595:C0135
// /// });

// paths.rs:L596:C0136
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs::1"), PathWithPosition {

// paths.rs:L597:C0137
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L598:C0138
// ///     row: Some(1),

// paths.rs:L599:C0139
// ///     column: None,

// paths.rs:L600:C0140
// /// });

// paths.rs:L601:C0141
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:1::"), PathWithPosition {

// paths.rs:L602:C0142
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L603:C0143
// ///     row: Some(1),

// paths.rs:L604:C0144
// ///     column: None,

// paths.rs:L605:C0145
// /// });

// paths.rs:L606:C0146
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs::1:2"), PathWithPosition {

// paths.rs:L607:C0147
// ///     path: PathBuf::from("test_file.rs"),

// paths.rs:L608:C0148
// ///     row: Some(1),

// paths.rs:L609:C0149
// ///     column: Some(2),

// paths.rs:L610:C0150
// /// });

// paths.rs:L611:C0151
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:1::2"), PathWithPosition {

// paths.rs:L612:C0152
// ///     path: PathBuf::from("test_file.rs:1"),

// paths.rs:L613:C0153
// ///     row: Some(2),

// paths.rs:L614:C0154
// ///     column: None,

// paths.rs:L615:C0155
// /// });

// paths.rs:L616:C0156
// /// assert_eq!(PathWithPosition::parse_str("test_file.rs:1:2:3"), PathWithPosition {

// paths.rs:L617:C0157
// ///     path: PathBuf::from("test_file.rs:1"),

// paths.rs:L618:C0158
// ///     row: Some(2),

// paths.rs:L619:C0159
// ///     column: Some(3),

// paths.rs:L620:C0160
// /// });

// paths.rs:L621:C0161
// /// ```

// paths.rs:L641:C0162
// // Let's avoid repeated init cost on this. It is subject to thread contention, but

// paths.rs:L642:C0163
// // so far this code isn't called from multiple hot paths. Getting contention here

// paths.rs:L643:C0164
// // in the future seems unlikely.

// paths.rs:L646:C0165
// // `Path::with_file_name` inserts the host's separator, which can

// paths.rs:L647:C0166
// // corrupt Unix paths when the editor runs on Windows.

// paths.rs:L676:C0167
// // The `ROW_COL_CAPTURE_REGEX` deals with separated digits only,

// paths.rs:L677:C0168
// // but in reality there could be `foo/bar.py:22:in` inputs which we want to match too.

// paths.rs:L678:C0169
// // The regex mentioned is not very extendable with "digit or random string" checks, so do this here instead.

// paths.rs:L750:C0170
// /// Parses a path containing a position (e.g. `path:line:column`)

// paths.rs:L751:C0171
// /// and returns its canonicalized string representation.

// paths.rs:L752:C0172
// ///

// paths.rs:L753:C0173
// /// If a part of path doesn't exist, it will canonicalize the

// paths.rs:L754:C0174
// /// existing part and append the non-existing part.

// paths.rs:L755:C0175
// ///

// paths.rs:L756:C0176
// /// This method must return an absolute path, as many zed

// paths.rs:L757:C0177
// /// crates assume absolute paths.

// paths.rs:L768:C0178
// // canonicalize handles './', and '/'.

// paths.rs:L773:C0179
// // The comparison to `curdir` is just a shortcut

// paths.rs:L774:C0180
// // since we know it is canonical. The other one

// paths.rs:L775:C0181
// // is if `argument_str` is a string that starts

// paths.rs:L776:C0182
// // with a name (e.g. "foo/bar").

// paths.rs:L801:C0183
// /*trailing separator*/

// paths.rs:L839:C0184
// /// Skips invalid globs, reporting each error to `on_error`.

// paths.rs:L840:C0185
// /// If the combined set cannot be built, reports the error and matches nothing.

// paths.rs:L943:C0186
// /// Compares two sequences of consecutive digits for natural sorting.

// paths.rs:L944:C0187
// ///

// paths.rs:L945:C0188
// /// This function is a core component of natural sorting that handles numeric comparison

// paths.rs:L946:C0189
// /// in a way that feels natural to humans. It extracts and compares consecutive digit

// paths.rs:L947:C0190
// /// sequences from two iterators, handling various cases like leading zeros and very large numbers.

// paths.rs:L948:C0191
// ///

// paths.rs:L949:C0192
// /// # Behavior

// paths.rs:L950:C0193
// ///

// paths.rs:L951:C0194
// /// The function implements the following comparison rules:

// paths.rs:L952:C0195
// /// 1. Different numeric values: Compares by actual numeric value (e.g., "2" < "10")

// paths.rs:L953:C0196
// /// 2. Leading zeros: When values are equal, longer sequence wins (e.g., "002" > "2")

// paths.rs:L954:C0197
// /// 3. Large numbers: Falls back to string comparison for numbers that would overflow u128

// paths.rs:L955:C0198
// ///

// paths.rs:L956:C0199
// /// # Examples

// paths.rs:L957:C0200
// ///

// paths.rs:L958:C0201
// /// ```text

// paths.rs:L959:C0202
// /// "1" vs "2"      -> Less       (different values)

// paths.rs:L960:C0203
// /// "2" vs "10"     -> Less       (numeric comparison)

// paths.rs:L961:C0204
// /// "002" vs "2"    -> Greater    (leading zeros)

// paths.rs:L962:C0205
// /// "10" vs "010"   -> Less       (leading zeros)

// paths.rs:L963:C0206
// /// "999..." vs "1000..." -> Less (large number comparison)

// paths.rs:L964:C0207
// /// ```

// paths.rs:L965:C0208
// ///

// paths.rs:L966:C0209
// /// # Implementation Details

// paths.rs:L967:C0210
// ///

// paths.rs:L968:C0211
// /// 1. Extracts consecutive digits into strings

// paths.rs:L969:C0212
// /// 2. Compares sequence lengths for leading zero handling

// paths.rs:L970:C0213
// /// 3. For equal lengths, compares digit by digit

// paths.rs:L971:C0214
// /// 4. For different lengths:

// paths.rs:L972:C0215
// ///    - Attempts numeric comparison first (for numbers up to 2^128 - 1)

// paths.rs:L973:C0216
// ///    - Falls back to string comparison if numbers would overflow

// paths.rs:L974:C0217
// ///

// paths.rs:L975:C0218
// /// The function advances both iterators past their respective numeric sequences,

// paths.rs:L976:C0219
// /// regardless of the comparison result.

// paths.rs:L984:C0220
// // Collect all consecutive digits into strings

// paths.rs:L1006:C0221
// // First compare lengths (handle leading zeros)

// paths.rs:L1009:C0222
// // Same length, compare digit by digit

// paths.rs:L1016:C0223
// // Different lengths but same value means leading zeros

// paths.rs:L1018:C0224
// // Try parsing as numbers first

// paths.rs:L1021:C0225
// // Same value, longer one is greater (leading zeros)

// paths.rs:L1025:C0226
// // If parsing fails (overflow), compare as strings

// paths.rs:L1032:C0227
// /// Performs natural sorting comparison between two strings.

// paths.rs:L1033:C0228
// ///

// paths.rs:L1034:C0229
// /// Natural sorting is an ordering that handles numeric sequences in a way that matches human expectations.

// paths.rs:L1035:C0230
// /// For example, "file2" comes before "file10" (unlike standard lexicographic sorting).

// paths.rs:L1036:C0231
// ///

// paths.rs:L1037:C0232
// /// # Characteristics

// paths.rs:L1038:C0233
// ///

// paths.rs:L1039:C0234
// /// * Case-sensitive with lowercase priority: When comparing same letters, lowercase comes before uppercase

// paths.rs:L1040:C0235
// /// * Numbers are compared by numeric value, not character by character

// paths.rs:L1041:C0236
// /// * Leading zeros affect ordering when numeric values are equal

// paths.rs:L1042:C0237
// /// * Can handle numbers larger than u128::MAX (falls back to string comparison)

// paths.rs:L1043:C0238
// /// * When strings are equal case-insensitively, lowercase is prioritized (lowercase < uppercase)

// paths.rs:L1044:C0239
// ///

// paths.rs:L1045:C0240
// /// # Algorithm

// paths.rs:L1046:C0241
// ///

// paths.rs:L1047:C0242
// /// The function works by:

// paths.rs:L1048:C0243
// /// 1. Processing strings character by character in a case-insensitive manner

// paths.rs:L1049:C0244
// /// 2. When encountering digits, treating consecutive digits as a single number

// paths.rs:L1050:C0245
// /// 3. Comparing numbers by their numeric value rather than lexicographically

// paths.rs:L1051:C0246
// /// 4. For non-numeric characters, using case-insensitive comparison

// paths.rs:L1052:C0247
// /// 5. If everything is equal case-insensitively, using case-sensitive comparison as final tie-breaker

// paths.rs:L1091:C0248
// /// Case-insensitive natural sort without applying the final lowercase/uppercase tie-breaker.

// paths.rs:L1092:C0249
// /// This is useful when comparing individual path components where we want to keep walking

// paths.rs:L1093:C0250
// /// deeper components before deciding on casing.

// paths.rs:L1118:C0251
// // Case 1: No dot was found. The entire name is the stem.

// paths.rs:L1121:C0252
// // Case 2: A dot was found.

// paths.rs:L1123:C0253
// // This is the crucial check for dotfiles like ".bashrc".

// paths.rs:L1124:C0254
// // If `before` is empty, the dot was the first character.

// paths.rs:L1125:C0255
// // In that case, we revert to the "whole name is the stem" logic.

// paths.rs:L1129:C0256
// // Otherwise, we have a standard stem and extension.

// paths.rs:L1136:C0257
// /// Controls the lexicographic sorting of file and folder names.

// paths.rs:L1139:C0258
// /// Case-insensitive natural sort with lowercase preferred in ties.

// paths.rs:L1140:C0259
// /// Numbers in file names are compared by value (e.g., `file2` before `file10`).

// paths.rs:L1143:C0260
// /// Uppercase names are grouped before lowercase names, with case-insensitive

// paths.rs:L1144:C0261
// /// natural sort within each group. Dot-prefixed names sort before both groups.

// paths.rs:L1146:C0262
// /// Lowercase names are grouped before uppercase names, with case-insensitive

// paths.rs:L1147:C0263
// /// natural sort within each group. Dot-prefixed names sort before both groups.

// paths.rs:L1149:C0264
// /// Pure Unicode codepoint comparison. No case folding, no natural number sorting.

// paths.rs:L1150:C0265
// /// Uppercase ASCII sorts before lowercase. Accented characters sort after ASCII.

// paths.rs:L1152:C0266
// /// Files are grouped by their last extension (case-insensitive) in ascending order,

// paths.rs:L1153:C0267
// /// with extensionless files, including dotfiles such as `.gitignore`, first.

// paths.rs:L1154:C0268
// /// Dotfiles with a further suffix, such as `.config.json`, keep that extension.

// paths.rs:L1155:C0269
// /// Within a group, names use the same natural sort as `Default`.

// paths.rs:L1159:C0270
// /// Controls how files and directories are ordered relative to each other.

// paths.rs:L1162:C0271
// /// Directories are listed before files at each level.

// paths.rs:L1165:C0272
// /// Files and directories are interleaved alphabetically.

// paths.rs:L1167:C0273
// /// Files are listed before directories at each level.

// paths.rs:L1244:C0274
// // Directories have no extension and must take part in this comparison too,

// paths.rs:L1245:C0275
// // otherwise mixed mode would produce an inconsistent (non-transitive) ordering.

// paths.rs:L1383:C0276
// // the reason this is an OsString and not any of the path types is that it needs to

// paths.rs:L1384:C0277
// // represent a unix path (with '/' separators) on windows. `from_path` does this by

// paths.rs:L1385:C0278
// // manually constructing it from the path components of a given windows path.

// paths.rs:L1442:C0279
// /// A version of `url::Url::to_file_path` that does platform handling based on the provided `PathStyle` instead of the host platform.

// paths.rs:L1443:C0280
// ///

// paths.rs:L1444:C0281
// /// Prefer using this over `url::Url::to_file_path` when you need to handle paths in a cross-platform way as is the case for remoting interactions.

// paths.rs:L1449:C0282
// // Copied from `url::Url::to_file_path`, but the `cfg` handling is replaced with runtime branching on `PathStyle`

// paths.rs:L1462:C0283
// // remove scheme: - has possible \\ for hostname

// paths.rs:L1465:C0284
// // remove scheme://

// paths.rs:L1497:C0285
// // A windows drive letter must end with a slash.

// paths.rs:L1562:C0286
// // Currently non-unicode windows paths cannot be represented

// paths.rs:L1568:C0287
// // ensure our estimated capacity was good

// paths.rs:L1588:C0288
// /// Converts the already-decoded path of a URL into a path on a host with `path_style`.

// paths.rs:L1589:C0289
// ///

// paths.rs:L1590:C0290
// /// URL paths keep a `/` before a Windows drive letter (`/C:/x`), which Windows cannot open.

// paths.rs:L1591:C0291
// /// The `/` is only dropped when what follows is an absolute drive path, so `/a:12` stays the

// paths.rs:L1592:C0292
// /// rooted file `/a` at line 12.

// paths.rs:L1593:C0293
// /// Unlike [`UrlExt::to_file_path_ext`], this takes a decoded path, not a whole URL, so it also

// paths.rs:L1594:C0294
// /// serves URLs whose authority is not a file host, such as `ssh://`.
