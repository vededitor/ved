// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/debugger/memory.rs.
module debuggermemory

import sync.arc

pub const page_size = u64(4096)
pub struct ByteBuffer implements Owned {
pub:
	bytes []u8
}
pub fn shared_bytes(bytes []u8) arc.Arc[ByteBuffer] { return arc.new(ByteBuffer{bytes: bytes}) }

pub struct PageChunk implements Owned, IClone {
	data []arc.Arc[ByteBuffer]
	size u64
}
pub fn (chunk &PageChunk) len() u64 {
	return if chunk.data.len > 0 { u64(chunk.data[0].get().bytes.len) } else { chunk.size }
}
pub struct MappedPageContents implements Owned {
	chunks []PageChunk
}
pub fn (contents &MappedPageContents) len() u64 {
	mut size := u64(0)
	for index in 0 .. contents.chunks.len { size += contents.chunks[index].len() }
	return size
}
// Zero or one owners distinguishes Unmapped from Mapped without allocating
// storage for an unmapped page. Arc clones share the original immutable bytes.
pub struct PageContents implements Owned, IClone {
	data []arc.Arc[MappedPageContents]
}
pub fn unmapped() PageContents { return PageContents{} }
pub fn mapped(bytes []u8) PageContents {
	chunk := PageChunk{data: [shared_bytes(bytes)]}
	return PageContents{data: [arc.new(MappedPageContents{chunks: [chunk]})]}
}
pub fn (page &PageContents) is_mapped() bool { return page.data.len != 0 }
pub fn (page &PageContents) mapped_len() u64 { return if page.data.len > 0 { page.data[0].get().len() } else { u64(0) } }

pub struct PageAddress implements Copy { pub: value u64 }
pub struct AddressRange implements Copy { pub: start u64 end u64 }
pub struct PageRange implements Copy { pub: start PageAddress end PageAddress }
pub struct PageAddressIterator implements Copy {
mut:
	current u64
	end u64
}
pub fn iter_range(range PageRange) PageAddressIterator { return PageAddressIterator{current: range.start.value, end: range.end.value} }
pub fn (mut iter PageAddressIterator) next() ?PageAddress {
	if iter.current > iter.end { return none }
	address := iter.current
	iter.current += page_size
	return PageAddress{value: address}
}
pub struct MemoryCell implements Copy {
pub:
	mapped bool
	value u8
}
pub struct PageEntry implements Owned, IClone {
pub:
	address PageAddress
	contents PageContents
}
pub struct Memory implements Owned {
mut:
	pages []PageEntry
}
pub fn new() Memory { return Memory{} }
pub fn memory_range_to_page_range(range AddressRange) PageRange {
	return PageRange{start: PageAddress{value: range.start / page_size * page_size}, end: PageAddress{value: range.end / page_size * page_size}}
}
pub fn (memory &Memory) build_page(address PageAddress) ?MemoryPageBuilder {
	for index in 0 .. memory.pages.len { if memory.pages[index].address == address { return none } }
	return new_builder(address)
}
pub fn (mut memory Memory) insert_page(address PageAddress, page PageContents) {
	mut position := memory.pages.len
	mut replace := false
	for index in 0 .. memory.pages.len {
		entry := &memory.pages[index]
		if entry.address.value >= address.value {
			position = index
			replace = entry.address == address
			break
		}
	}
	entry := PageEntry{address: address, contents: page}
	if replace { memory.pages[position] = entry }
	else if position == memory.pages.len { memory.pages << entry }
	else { memory.pages.insert(position, entry) }
}
pub fn (memory &Memory) memory_range(range AddressRange) MemoryIterator {
	pages := memory_range_to_page_range(range)
	assert pages.start.value <= pages.end.value, 'range start is greater than range end in BTreeMap'
	mut selected := []PageEntry{}
	for index in 0 .. memory.pages.len {
		entry := &memory.pages[index]
		if entry.address.value >= pages.start.value && entry.address.value <= pages.end.value {
			selected << entry.clone()
		}
	}
	return new_iterator(range, selected)
}
pub interface BackgroundExecutor {
mut:
	detach(task ClearTask)
}
pub struct ClearTask implements Owned {
	pages []PageEntry
}
pub fn (task ClearTask) run() { release_pages(task) }
fn release_pages(task ClearTask) { _ = task.pages.len }
pub fn (mut memory Memory) clear(mut executor BackgroundExecutor) {
	mut detached := []PageEntry{cap: memory.pages.len}
	for memory.pages.len > 0 { detached << memory.pages.pop() }
	executor.detach(ClearTask{pages: detached})
}

pub struct MemoryPageBuilder implements Owned {
	base_address PageAddress
mut:
	chunks []PageChunk
	left_to_read u64 = page_size
}
pub struct UnknownMemory implements Copy { pub: address u64 size u64 }
pub fn new_builder(base_address PageAddress) MemoryPageBuilder { return MemoryPageBuilder{base_address: base_address} }
pub fn (builder MemoryPageBuilder) build() PageEntry { return finish_builder(builder) }
fn finish_builder(builder MemoryPageBuilder) PageEntry {
	mut owned := builder
	assert owned.left_to_read == 0
	mut total := u64(0)
	for chunk in owned.chunks { total += chunk.len() }
	assert total == page_size, 'Expected `build` to be called on a fully-fetched page'
	// The pinned Rust uses MappedPageContents::len (byte count), not the
	// number of chunks, in this comparison. Preserve that exact branch.
	if owned.chunks.len > 0 && total == 1 && owned.chunks[0].data.len == 0 && owned.chunks[0].size == page_size {
		return PageEntry{address: owned.base_address, contents: unmapped()}
	}
	mut chunks := []PageChunk{cap: owned.chunks.len}
	for owned.chunks.len > 0 { chunks << owned.chunks.pop_left() }
	return PageEntry{address: owned.base_address, contents: PageContents{data: [arc.new(MappedPageContents{chunks: chunks})]}}
}
pub fn (builder &MemoryPageBuilder) next_request() ?UnknownMemory {
	if builder.left_to_read == 0 { return none }
	return UnknownMemory{address: builder.base_address.value + page_size - builder.left_to_read, size: builder.left_to_read}
}
pub fn (mut builder MemoryPageBuilder) unknown(bytes u64) {
	if bytes == 0 { return }
	assert bytes <= builder.left_to_read
	builder.left_to_read -= bytes
	builder.chunks << PageChunk{size: bytes}
}
pub fn (mut builder MemoryPageBuilder) known(data arc.Arc[ByteBuffer]) {
	size := u64(data.get().bytes.len)
	if size == 0 { return }
	assert size <= builder.left_to_read
	builder.left_to_read -= size
	builder.chunks << PageChunk{data: [data]}
}

pub struct PageCellIterator implements Owned {
	data arc.Arc[MappedPageContents]
mut:
	chunk int
	offset u64
}
pub fn page_contents_into_iter(data arc.Arc[MappedPageContents]) PageCellIterator { return PageCellIterator{data: data} }
pub fn (mut iter PageCellIterator) next() ?MemoryCell {
	contents := iter.data.get()
	for iter.chunk < contents.chunks.len {
		chunk := &contents.chunks[iter.chunk]
		if iter.offset < chunk.len() {
			offset := iter.offset
			iter.offset++
			if chunk.data.len == 0 { return MemoryCell{} }
			return MemoryCell{mapped: true, value: chunk.data[0].get().bytes[int(offset)]}
		}
		iter.chunk++
		iter.offset = 0
	}
	return none
}
struct CurrentPage implements Owned {
	address PageAddress
mut:
	cells PageCellIterator
}
pub struct MemoryIterator implements Owned {
mut:
	start u64
	end u64
	current []CurrentPage
	pages []PageEntry
}
pub fn new_iterator(range AddressRange, pages []PageEntry) MemoryIterator { return MemoryIterator{start: range.start, end: range.end, pages: pages} }
pub fn (mut iter MemoryIterator) fetch_next_page() bool {
	if iter.pages.len == 0 { return false }
	entry := iter.pages.pop_left()
	mut address := entry.address.value
	if entry.contents.data.len == 0 {
		drop_owned(entry)
		iter.current.clear()
		return true
	}
	mut cells := page_contents_into_iter(entry.contents.data[0].clone())
	drop_owned(entry)
	if address < iter.start {
		to_skip := iter.start - address
		address += to_skip
		mut skipped := u64(0)
		for skipped < to_skip {
			_ := cells.next() or { break }
			skipped++
		}
	}
	iter.current = [CurrentPage{address: PageAddress{value: address}, cells: cells}]
	return true
}
pub fn (mut iter MemoryIterator) next() ?MemoryCell {
	for {
		if iter.start > iter.end { return none }
		if iter.current.len > 0 && iter.current[0].address.value <= iter.start {
			if cell := iter.current[0].cells.next() {
				iter.start++
				return cell
			}
			iter.current.clear()
		}
		if !iter.fetch_next_page() {
			iter.start++
			return MemoryCell{}
		}
	}
}
