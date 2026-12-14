module settingsjson

// Complete production source comments; Rust symbols map to V in the translation map.

// Rust line 21
// If the old and new values are both objects, then compare them key by key,
// Rust line 22
// preserving the comments and formatting of the unchanged parts. Otherwise,
// Rust line 23
// replace the old value with the new value.
// Rust line 28
// Key exists in both old and new, recursively update
// Rust line 38
// Key was removed from new object, remove the entire key-value pair
// Rust line 103
// * `replace_key` - When an exact key match according to `key_path` is found, replace the key with `replace_key` if `Some`.
// Rust line 143
// Don't enter sub objects until we find an exact
// Rust line 144
// match for the current keypath
// Rust line 170
// Reset last value range when increasing in depth
// Rust line 194
// We found the exact key we want
// Rust line 216
// Look backward for a preceding comma first
// Rust line 219
// Check if there are only whitespace characters between the comma and our key
// Rust line 233
// Also consume whitespace after the comma
// Rust line 251
// We have key paths, construct the sub objects
// Rust line 253
// We don't have the key, construct the nested objects
// Rust line 271
// depth is 0 based, but division needs to be 1 based.
// Rust line 283
// We don't have the key, construct the nested objects
// Rust line 290
// best effort to keep comments with best effort indentation
// Rust line 375
// replace the full value if it wasn't an array
// Rust line 395
// remove indentation
// Rust line 443
// false if no children
// Rust line 444
//
// Rust line 671
// Infers the indentation size used in JSON text by analyzing the tree structure.
// Rust line 672
// Returns the detected indent size, or a default of 2 if no indentation is found.
// Rust line 689
// Traverse the tree to find indentation patterns
// Rust line 701
// For objects and arrays, check the indentation of their first content child
// Rust line 707
// Skip the opening bracket
// Rust line 712
// Look for the first actual content (pair for objects, value for arrays)
// Rust line 720
// Only count if the child is on a different line
// Rust line 738
// Recurse to children
// Rust line 752
// Find the indent size with the highest count
