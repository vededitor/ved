// SPDX-License-Identifier: GPL-3.0-or-later
module findpathtool

// /// Find file paths that match a given pattern.
// ///
// /// - Supports glob patterns like "**/*.js" or "src/**/*.ts"
// /// - Returns matching file paths sorted alphabetically
// /// - Prefer the `grep` tool to this tool when searching for symbols unless you have specific information about paths.
// /// - Use this tool when you need to find files by name patterns
// /// - Results are paginated with 50 matches per page. Use the optional 'offset' parameter to request subsequent pages.
// /// The glob to match against every path in the project.
// ///
// /// <example>
// /// If the project has the following root directories:
// ///
// /// - directory1/a/something.txt
// /// - directory2/a/things.txt
// /// - directory3/a/other.txt
// ///
// /// You can get back the first two paths by providing a glob of "*thing*.txt"
// /// </example>
// /// Optional starting position for paginated results (0-based).
// /// When not provided, starts from the beginning.
// // Sometimes models try to search for "". In this case, return all paths in the project.
