// SPDX-License-Identifier: GPL-3.0-or-later
module hyperlinks

// Exact pinned Rust URL_REGEX, passed unchanged to Alacritty RegexSearch.
pub const url_regex = '(ipfs:|ipns:|magnet:|mailto:|gemini://|gopher://|https://|http://|news:|file://|git://|ssh:|ftp://|zed://)[^\\u{0000}-\\u{001F}\\u{007F}-\\u{009F}<>"\\s{-}\\^⟨⟩`\']+'
