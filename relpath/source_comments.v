// SPDX-License-Identifier: Apache-2.0
module relpath

// Complete original production comment archive. Implementation comments use V names.
// Rust source line 15
// /// A file system path that is guaranteed to be relative and normalized.
// Rust source line 16
// ///
// Rust source line 17
// /// This type can be used to represent paths in a uniform way, regardless of
// Rust source line 18
// /// whether they refer to Windows or POSIX file systems, and regardless of
// Rust source line 19
// /// the host platform.
// Rust source line 20
// ///
// Rust source line 21
// /// Internally, paths are stored in POSIX ('/'-delimited) format, but they can
// Rust source line 22
// /// be displayed in either POSIX or Windows format.
// Rust source line 23
// ///
// Rust source line 24
// /// Relative paths are also guaranteed to be valid unicode.
// Rust source line 30
// /// An owned representation of a file system path that is guaranteed to be
// Rust source line 31
// /// relative and normalized.
// Rust source line 32
// ///
// Rust source line 33
// /// This type is to [`RelPath`] as [`std::path::PathBuf`] is to [`std::path::Path`]
// Rust source line 39
// /// Creates an empty [`RelPath`].
// Rust source line 44
// /// Creates an empty [`RelPath`].
// Rust source line 50
// /// Converts a path with a given style into a [`RelPath`].
// Rust source line 51
// ///
// Rust source line 52
// /// Returns an error if the path is absolute, or is not valid unicode.
// Rust source line 53
// ///
// Rust source line 54
// /// This method will normalize the path by removing `.` components,
// Rust source line 55
// /// processing `..` components, and removing trailing separators. It does
// Rust source line 56
// /// not allocate unless it's necessary to reformat the path.
// Rust source line 117
// /// Converts a path that is already normalized and uses '/' separators
// Rust source line 118
// /// into a [`RelPath`] .
// Rust source line 119
// ///
// Rust source line 120
// /// Returns an error if the path is not already in the correct format.
// Rust source line 131
// // Safety: `RelPath` is a transparent wrapper around `str`.
// Rust source line 174
// /// Returns true if this path is a strict descendant of `ancestor`.
// Rust source line 175
// ///
// Rust source line 176
// /// Unlike `starts_with`, this returns false when `self == ancestor`
// Rust source line 177
// /// and false when `ancestor` is empty (since every path trivially
// Rust source line 178
// /// starts with the empty prefix).
// Rust source line 253
// /// Convert the path into a string with the given path style.
// Rust source line 254
// ///
// Rust source line 255
// /// Whenever a path is presented to the user, it should be converted to
// Rust source line 256
// /// a string via this method.
// Rust source line 265
// /// Get the internal unix-style representation of the path.
// Rust source line 266
// ///
// Rust source line 267
// /// This should not be shown to the user.
// Rust source line 272
// /// Interprets the path as a [`std::path::Path`], suitable for file system calls.
// Rust source line 273
// ///
// Rust source line 274
// /// This is guaranteed to be a valid path regardless of the host platform, because
// Rust source line 275
// /// the `/` is accepted as a path separator on windows.
// Rust source line 276
// ///
// Rust source line 277
// /// This should not be shown to the user.
// Rust source line 282
// /// Resolves this relative path against an absolute base path.
// Rust source line 313
// // Ranking `/` below every other byte orders paths by component.
// Rust source line 316
// // Read as little-endian, the XOR's lowest set bit is in the first difference.
// Rust source line 338
// // A window ending at `common_length` overlaps only matched bytes.
// Rust source line 489
// // SAFETY: `AbsPath` is a `repr(transparent)` wrapper around `Path`.
