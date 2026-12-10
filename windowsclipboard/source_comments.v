// SPDX-License-Identifier: Apache-2.0
module windowsclipboard

// Original production comment ledger, in pinned-source order.

// Rust source line 158
// SetClipboardData succeeded — the system now owns the memory.

// Rust source line 181
// CF_UNICODETEXT is null-terminated, so replace embedded NUL characters with spaces.

// Rust source line 183
// Windows applications expect CRLF line endings in CF_UNICODETEXT.

// Rust source line 213
// Also provide a PNG copy for broad compatibility.

// Rust source line 214
// SVG can't be rasterized by the image crate, so skip it.

// Rust source line 237
// Normalize to LF so that apps the same line endings on every platform.

// Rust source line 279
/// DIB is BMP without the 14-byte BITMAPFILEHEADER. Prepend one.

// Rust source line 297
// BI_BITFIELDS

// Rust source line 308
// reserved
