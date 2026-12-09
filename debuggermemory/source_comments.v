// SPDX-License-Identifier: GPL-3.0-or-later
module debuggermemory

//! This module defines the format in which memory of debuggee is represented.

//!

//! Each byte in memory can either be mapped or unmapped. We try to mimic that twofold:

//! - We assume that the memory is divided into pages of a fixed size.

//! - We assume that each page can be either mapped or unmapped.

//!

//! These two assumptions drive the shape of the memory representation.

//! In particular, we want the unmapped pages to be represented without allocating any memory, as *most*

//! of the memory in a program space is usually unmapped.

//! Note that per DAP we don't know what the address space layout is, so we can't optimize off of it.

//! Note that while we optimize for a paged layout, we also want to be able to represent memory that is not paged.

//! This use case is relevant to embedded folks. Furthermore, we cater to default 4k page size.

//! It is picked arbitrarily as a ubiquous default - other than that, the underlying format of Zed's memory storage should not be relevant

//! to the users of this module.

/// Represents the contents of a single page. We special-case unmapped pages to be allocation-free,

/// since they're going to make up the majority of the memory in a program space (even though the user might not even get to see them - ever).

/// Whole page is unreadable.

/// We hope for the whole page to be mapped in a single chunk, but we do leave the possibility open

/// of having interleaved read permissions in a single page; debuggee's execution environment might either

/// have a different page size OR it might not have paged memory layout altogether

/// (which might be relevant to embedded systems).

///

/// As stated previously, the concept of a page in this module has to do more

/// with optimizing fetching of the memory and not with the underlying bits and pieces

/// of the memory of a debuggee.

/// Most of the time there should be only one chunk (either mapped or unmapped),

/// but we do leave the possibility open of having multiple regions of memory in a single page.

/// Represents a single memory cell (or None if a given cell is unmapped/unknown).

// We already know the state of this page.

/// Builder for memory pages.

///

/// Memory reads in DAP are sequential (or at least we make them so).

/// ReadMemory response includes `unreadableBytes` property indicating the number of bytes

/// that could not be read after the last successfully read byte.

///

/// We use it as follows:

/// - We start off with a "large" 1-page ReadMemory request.

/// - If it succeeds/fails wholesale, cool; we have no unknown memory regions in this page.

/// - If it succeeds partially, we know # of mapped bytes.

///   We might also know the # of unmapped bytes.

///

/// However, we're still unsure about what's *after* the unreadable region.

/// This is where this builder comes in. It lets us track the state of figuring out contents of a single page.

/// Represents a chunk of memory of which we don't know if it's mapped or unmapped; thus we need

/// to issue a request to figure out it's state.

/// Drives the fetching of memory, in an iterator-esque style.

/// Defines an iteration over a range of memory. Some of this memory might be unmapped or straight up missing.

/// Thus, this iterator alternates between synthesizing values and yielding known memory.

// Skip ahead till our iterator is at the start of the range

//address: 20, start: 25

//
