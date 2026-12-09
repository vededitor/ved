module debuggermemory

import sync.arc

struct Executor {
mut:
	tasks []ClearTask
}
fn (mut executor Executor) detach(task ClearTask) { executor.tasks << task }
fn (mut executor Executor) run_all() {
	for executor.tasks.len > 0 { executor.tasks.pop().run() }
}

fn test_builder_requests_and_interleaved_memory() {
	mut builder := new_builder(PageAddress{value: 4096})
	assert builder.next_request() or { panic('request') } == UnknownMemory{address: 4096, size: 4096}
	builder.known(shared_bytes([]u8{}))
	builder.unknown(0)
	builder.known(shared_bytes([u8(1), 2]))
	builder.unknown(2)
	builder.known(shared_bytes([u8(3)]))
	assert builder.next_request() or { panic('request') } == UnknownMemory{address: 4101, size: 4091}
	builder.unknown(4091)
	assert builder.next_request() == none
	page := builder.build()
	assert page.contents.mapped_len() == 4096
	mut memory := new()
	memory.insert_page(page.address, page.contents.clone())
	assert memory.build_page(page.address) == none
	mut iter := memory.memory_range(AddressRange{start: 4096, end: 4101})
	expected := [MemoryCell{mapped: true, value: 1}, MemoryCell{mapped: true, value: 2}, MemoryCell{}, MemoryCell{}, MemoryCell{mapped: true, value: 3}, MemoryCell{}]
	for cell in expected { assert iter.next() or { panic('missing cell') } == cell }
	assert iter.next() == none
}
fn test_address_rounding_iteration_and_empty_ranges() {
	pages := memory_range_to_page_range(AddressRange{start: 4095, end: 8192})
	assert pages == PageRange{start: PageAddress{}, end: PageAddress{value: 8192}}
	mut addresses := iter_range(pages)
	for address in [u64(0), 4096, 8192] { assert (addresses.next() or { panic('address') }).value == address }
	assert addresses.next() == none
	mut empty := new_iterator(AddressRange{start: 9, end: 8}, []PageEntry{})
	assert empty.next() == none
}
fn test_page_replacement_order_and_mid_page_skip() {
	mut memory := new()
	memory.insert_page(PageAddress{value: 4096}, mapped([u8(8), 9]))
	memory.insert_page(PageAddress{}, mapped([u8(1), 2, 3]))
	memory.insert_page(PageAddress{}, mapped([u8(4), 5, 6]))
	assert memory.pages.len == 2 && memory.pages[0].address.value == 0
	mut iter := memory.memory_range(AddressRange{start: 1, end: 2})
	assert iter.next() or { panic('cell') } == MemoryCell{mapped: true, value: 5}
	assert iter.next() or { panic('cell') } == MemoryCell{mapped: true, value: 6}
	assert iter.next() == none
}
fn test_source_wholly_unknown_builder_representation() {
	mut builder := new_builder(PageAddress{})
	builder.unknown(page_size)
	page := builder.build()
	// The source compares the byte length with one; its mapped representation
	// is therefore retained even for a single 4096-byte unknown chunk.
	assert page.contents.is_mapped() && page.contents.mapped_len() == page_size
	mut memory := new()
	memory.insert_page(page.address, page.contents.clone())
	mut iter := memory.memory_range(AddressRange{start: 4095, end: 4095})
	assert iter.next() or { panic('cell') } == MemoryCell{}
}
fn populate(mut memory Memory) arc.Weak[ByteBuffer] {
	data := shared_bytes([u8(42)])
	weak := data.downgrade()
	mut builder := new_builder(PageAddress{})
	builder.known(data)
	builder.unknown(4095)
	page := builder.build()
	memory.insert_page(page.address, page.contents.clone())
	return weak
}
fn snapshot_survives(mut memory Memory, mut executor Executor) {
	mut iter := memory.memory_range(AddressRange{start: 0, end: 0})
	memory.clear(mut executor)
	assert memory.pages.len == 0 && executor.tasks.len == 1
	executor.run_all()
	assert iter.next() or { panic('cell') } == MemoryCell{mapped: true, value: 42}
}
fn alive(weak &arc.Weak[ByteBuffer]) bool {
	owner := weak.upgrade() or { return false }
	return owner.get().bytes.len > 0
}
fn test_clear_task_and_iterator_own_shared_bytes_until_final_release() {
	mut memory := new()
	mut executor := Executor{}
	weak := populate(mut memory)
	assert alive(&weak)
	snapshot_survives(mut memory, mut executor)
	assert !alive(&weak)
}
fn test_sparse_current_page_follows_pinned_iterator_control_flow() {
	// With one future page, source next() retains it while synthesizing the gap.
	mut iter := new_iterator(AddressRange{start: 0, end: 4}, [PageEntry{address: PageAddress{value: 3}, contents: mapped([u8(7), 8])}])
	for _ in 0 .. 3 { assert iter.next() or { panic('gap') } == MemoryCell{} }
	assert iter.next() or { panic('cell') } == MemoryCell{mapped: true, value: 7}
	assert iter.next() or { panic('cell') } == MemoryCell{mapped: true, value: 8}
	assert iter.next() == none
	// A subsequent future page replaces the current one when source next()
	// fetches again before reaching it. Preserve the source's actual ordering.
	mut multiple := new_iterator(AddressRange{start: 0, end: 5}, [PageEntry{address: PageAddress{value: 3}, contents: mapped([u8(7)])}, PageEntry{address: PageAddress{value: 5}, contents: mapped([u8(9)])}])
	for _ in 0 .. 5 { assert multiple.next() or { panic('gap') } == MemoryCell{} }
	assert multiple.next() or { panic('cell') } == MemoryCell{mapped: true, value: 9}
}
