// SPDX-License-Identifier: GPL-3.0-or-later
// Native library boundaries for Zed crates/file_content/src/file_content.rs.
module filecontent

import sync.arc

pub const interrupted_error = 4
pub const out_of_memory_error = 12

pub enum EncodingKind {
	utf8
	utf16_be
	utf16_le
	native
}

// The source uses &'static Encoding. A registry descriptor is a Copy value;
// native_id must denote a stable, process-lifetime encoding registry entry.
pub struct Encoding implements Copy {
pub:
	kind      EncodingKind
	native_id u64
}

pub const utf8_encoding = Encoding{ kind: .utf8 }
pub const utf16be_encoding = Encoding{ kind: .utf16_be }
pub const utf16le_encoding = Encoding{ kind: .utf16_le }

pub interface Reader {
	// Like std::io::Read: return zero at EOF, and at most buffer.len bytes.
	// Interrupted failures use interrupted_error; all other failures propagate.
mut:
	read(mut buffer []u8) !int
	drop()
}

// A concrete owner gives the mutable reader stable identity. The only shared
// state is its ownership allocation, never a copied reader or I/O position.
pub struct ReaderOwner implements Drop, Reader {
mut:
	state arc.Arc[ReaderState]
}

struct ReaderState implements Drop {
mut:
	readers []Reader
	busy    arc.Atomic[bool]
}

pub fn new_reader_owner(reader Reader) ReaderOwner {
	return ReaderOwner{ state: arc.new(ReaderState{ readers: [reader], busy: arc.new_atomic(false) }) }
}

// Arc's generic destructor calls this concrete method; retain that indirect
// target when an importing executable prunes otherwise unused declarations.
@[markused]
fn (mut state ReaderState) drop() {
	for state.readers.len > 0 {
		reader := state.readers.pop()
		drop_owned(reader)
	}
	state.busy.drop()
	unsafe { state.readers.free() }
}

pub fn (mut owner ReaderOwner) drop() { owner.state.drop() }

fn (owner &'a ReaderOwner) reference['a]() &'a ReaderOwner { return owner }

pub fn (mut owner ReaderOwner) read(mut bytes []u8) !int {
	// This allocation is retained by owner. The atomic guard grants exactly one
	// mutable access; no reader state reference escapes the guarded operation.
	mut state := unsafe { owner.state.get() }
	if !state.busy.compare_and_swap(false, true) {
		return error('reader is already mutably borrowed')
	}
	defer { state.busy.store(false) }
	return state.readers[0].read(mut bytes)
}

// This is an owned mutable-borrow token, analogous to &'a mut dyn Read. The
// lifetime reference enforces owner escape checks. Its shared native lease also
// keeps the reader safe if current V accepts a move of a containing aggregate.
pub struct ReaderLease['a] implements Drop {
	origin &'a ReaderOwner
mut:
	state    arc.Arc[ReaderState]
	released bool
}

pub fn (mut owner ReaderOwner) borrow_mut['a]() !ReaderLease['a] {
	mut state := unsafe { owner.state.get() }
	if !state.busy.compare_and_swap(false, true) {
		return error('reader is already mutably borrowed')
	}
	return ReaderLease['a]{ origin: owner.reference(), state: owner.state.clone() }
}

fn (mut lease ReaderLease['a]) drop['a]() {
	if lease.released { return }
	lease.released = true
	mut state := unsafe { lease.state.get() }
	state.busy.store(false)
	lease.state.drop()
}

pub fn (mut lease ReaderLease['a]) read['a](mut bytes []u8) !int {
	if lease.released { return error('reader borrow was released') }
	// A live token exclusively owns the guard acquired by borrow_mut.
	mut state := unsafe { lease.state.get() }
	return state.readers[0].read(mut bytes)
}

pub interface EncodingDetector {
mut:
	feed(bytes &[]u8, last bool)
	guess(allow_utf8 bool) Encoding
	drop()
}

pub enum CoderResult {
	input_empty
	output_full
}

pub struct DecodeProgress implements Copy {
pub:
	result   CoderResult
	consumed int
	written  int
}

pub interface Decoder {
	encoding() Encoding
	max_utf8_buffer_length(input_bytes int) ?int
mut:
	decode_to_utf8(bytes &[]u8, mut output []u8, last bool) DecodeProgress
	drop()
}

// encoding_rs and chardetng are external libraries, not algorithms in the
// assigned file. These required methods have no successful default stubs.
// Returned decoder/detector implementations own their native state and declare
// Drop; their drop() methods must release native state and owned captures.
pub interface Codecs {
mut:
	new_detector() EncodingDetector
	decode(bytes &[]u8, encoding Encoding, remove_bom bool) string
	encode(text &string, encoding Encoding) []u8
	new_decoder(encoding Encoding) Decoder
}

pub struct ByteHeader {
pub:
	bytes []u8
	eof   bool
}

pub struct HeaderClassification implements Copy {
pub:
	bom_encoding ?Encoding
	content      ByteContent
}

pub enum DetectionPollKind {
	pending
	ready
}

pub struct DetectionPoll implements Copy {
pub:
	kind     DetectionPollKind
	encoding ?Encoding
}
