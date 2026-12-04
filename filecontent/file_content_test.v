// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module filecontent

import sync.arc

struct ChunkReader implements Drop, Reader {
mut:
	bytes         []u8
	position      int
	chunk         int = 31
	interruptions int
	error_after   int = -1
	calls         int
}

fn (mut reader ChunkReader) read(mut output []u8) !int {
	reader.calls++
	if reader.interruptions > 0 {
		reader.interruptions--
		return error_with_code('interrupted', interrupted_error)
	}
	if reader.error_after >= 0 && reader.position >= reader.error_after {
		return error_with_code('reader failed', 71)
	}
	count := int_min(int_min(output.len, reader.chunk), reader.bytes.len - reader.position)
	for index in 0 .. count { output[index] = reader.bytes[reader.position + index] }
	reader.position += count
	return count
}

fn (mut reader ChunkReader) drop() {
	unsafe { reader.bytes.free() }
}

struct TestDetector implements Drop, EncodingDetector {
	answer Encoding
mut:
	context     arc.Arc[int]
	drops       arc.Atomic[int]
	feeds       arc.Atomic[int]
	final_feeds arc.Atomic[int]
	total_bytes arc.Atomic[int]
	checksum    arc.Atomic[int]
}

fn (mut detector TestDetector) feed(input &[]u8, last bool) {
	detector.feeds.add(1)
	if last { detector.final_feeds.add(1) }
	detector.total_bytes.add(input.len)
	for byte in *input { detector.checksum.add(int(byte)) }
}

fn (mut detector TestDetector) guess(allow_utf8 bool) Encoding {
	assert allow_utf8
	return detector.answer
}

fn (mut detector TestDetector) drop() {
	detector.drops.add(1)
	detector.context.drop()
	detector.drops.drop()
	detector.feeds.drop()
	detector.final_feeds.drop()
	detector.total_bytes.drop()
	detector.checksum.drop()
}

enum DecoderMode {
	plain
	delay_first
	fail_capacity
	output_full
	short_consume
}

struct TestDecoder implements Drop, Decoder {
	encoding_value Encoding
	mode           DecoderMode
	final_marker   bool
mut:
	context arc.Arc[int]
	drops   arc.Atomic[int]
	calls   int
	pending []u8
}

fn (decoder &TestDecoder) encoding() Encoding { return decoder.encoding_value }

fn (decoder &TestDecoder) max_utf8_buffer_length(input_bytes int) ?int {
	if decoder.mode == .fail_capacity { return none }
	return input_bytes + decoder.pending.len + 1
}

fn (mut decoder TestDecoder) decode_to_utf8(input &[]u8, mut output []u8, last bool) DecodeProgress {
	bytes := *input
	decoder.calls++
	if decoder.mode == .delay_first && decoder.calls == 1 && !last {
		decoder.pending = bytes.clone()
		return DecodeProgress{ consumed: bytes.len }
	}
	mut written := 0
	for byte in decoder.pending {
		output[written] = byte
		written++
	}
	decoder.pending.clear()
	for byte in bytes {
		output[written] = byte
		written++
	}
	if last && decoder.final_marker {
		output[written] = `!`
		written++
	}
	return DecodeProgress{ result: if decoder.mode == .output_full {
		.output_full
	} else {
		.input_empty
	}, consumed: if decoder.mode == .short_consume { int_max(0, bytes.len - 1) } else { bytes.len }, written: written }
}

fn (mut decoder TestDecoder) drop() {
	decoder.drops.add(1)
	decoder.context.drop()
	decoder.drops.drop()
	decoder.pending.clear()
}

struct CodecHarness implements Drop, Codecs {
mut:
	context         arc.Arc[int]    = arc.new(42)
	detector_drops  arc.Atomic[int] = arc.new_atomic(0)
	decoder_drops   arc.Atomic[int] = arc.new_atomic(0)
	feeds           arc.Atomic[int] = arc.new_atomic(0)
	final_feeds     arc.Atomic[int] = arc.new_atomic(0)
	total_bytes     arc.Atomic[int] = arc.new_atomic(0)
	checksum        arc.Atomic[int] = arc.new_atomic(0)
	detected        Encoding        = Encoding{ kind: .native, native_id: 17 }
	mode            DecoderMode
	final_marker    bool
	decode_calls    int
	encode_calls    int
	last_encoding   Encoding
	last_remove_bom bool
	last_bytes      []u8
}

fn (mut codecs CodecHarness) new_detector() EncodingDetector {
	return TestDetector{ answer: codecs.detected, context: codecs.context.clone(), drops: codecs.detector_drops.clone(), feeds: codecs.feeds.clone(), final_feeds: codecs.final_feeds.clone(), total_bytes: codecs.total_bytes.clone(), checksum: codecs.checksum.clone() }
}

fn (mut codecs CodecHarness) decode(bytes &[]u8, encoding Encoding, remove_bom bool) string {
	codecs.decode_calls++
	codecs.last_encoding = encoding
	codecs.last_remove_bom = remove_bom
	codecs.last_bytes = bytes.clone()
	return 'native-decoded'.to_owned()
}

fn (mut codecs CodecHarness) encode(text &string, encoding Encoding) []u8 {
	codecs.encode_calls++
	codecs.last_encoding = encoding
	return if encoding == utf8_encoding { text.bytes() } else { [u8(0x99), 0x77] }
}

fn (mut codecs CodecHarness) new_decoder(encoding Encoding) Decoder {
	return TestDecoder{ encoding_value: encoding, mode: codecs.mode, final_marker: codecs.final_marker, context: codecs.context.clone(), drops: codecs.decoder_drops.clone() }
}

fn (mut codecs CodecHarness) drop() {
	codecs.context.drop()
	codecs.detector_drops.drop()
	codecs.decoder_drops.drop()
	codecs.feeds.drop()
	codecs.final_feeds.drop()
	codecs.total_bytes.drop()
	codecs.checksum.drop()
	codecs.last_bytes.clear()
}

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn test_read_header_retries_interruptions_and_short_reads() {
	mut reader := new_reader_owner(ChunkReader{ bytes: 'abcdef'.bytes(), chunk: 2, interruptions: 2 })
	header := read_byte_header(mut reader) or { panic(err) }
	assert header.bytes == 'abcdef'.bytes() && header.eof
}

fn test_header_full_boundary_does_not_consume_the_next_byte() {
	mut reader := new_reader_owner(ChunkReader{ bytes: []u8{len: file_analysis_bytes + 1, init: 23}, chunk: 79 })
	header := read_byte_header(mut reader) or { panic(err) }
	assert header.bytes.len == file_analysis_bytes && !header.eof
	for byte in header.bytes {
		assert byte == 23
	}
	mut next := []u8{len: 1}
	assert reader.read(mut next) or { panic(err) } == 1
	assert next[0] == 23
}

fn test_header_propagates_non_interrupted_io_errors() {
	mut reader := new_reader_owner(ChunkReader{ bytes: 'abcdef'.bytes(), chunk: 2, error_after: 2 })
	read_byte_header(mut reader) or {
		assert err.code() == 71
		return
	}
	assert false
}

fn test_bom_precedes_binary_classification() {
	for item in [[u8(0xef), 0xbb, 0xbf, 0, 0], [u8(0xfe), 0xff, 0, 0], [u8(0xff), 0xfe, 0, 0]] {
		result := decode_byte_header(&item)
		assert result.bom_encoding != none && result.content == .unknown
	}
	empty := []u8{}
	assert decode_byte_header(&empty).bom_encoding == none
}

fn test_all_header_tables_are_sorted_and_every_complete_signature_matches() {
	for table in [&known_binary_headers, &additional_binary_headers] {
		for index, header in *table {
			if index > 0 {
				assert compare_bytes(&(*table)[index - 1], &header) < 0
			}
			assert has_binary_header(&header, table)
			mut extended := header.clone()
			extended << [u8(0x20), 0x21]
			assert has_binary_header(&extended, table)
		}
	}
	near := '%PDG-'.bytes()
	assert !has_binary_header(&near, &known_binary_headers)
}

fn test_binary_structured_headers_require_all_source_bytes() {
	gguf := [u8(`G`), `G`, `U`, `F`, 99, 0, 0, 0]
	bitmap := [u8(`B`), `M`, 1, 2, 3, 4, 0, 0, 0, 0]
	safetensors := [u8(1), 2, 3, 0, 0, 0, 0, 0, `{`]
	assert is_gguf_header(&gguf) && is_bitmap_header(&bitmap) && is_safetensors_header(&safetensors)
	assert !is_gguf_header(&gguf[..7]) && !is_bitmap_header(&bitmap[..9]) && !is_safetensors_header(&safetensors[..8])
	mut changed := safetensors.clone()
	changed[5] = 1
	assert !is_safetensors_header(&changed)
}

fn test_classification_text_binary_and_utf16_precedence() {
	mut codecs := CodecHarness{}
	ascii := 'ordinary text'.bytes()
	assert analyze_byte_content(&ascii) == .unknown
	all_controls_without_nuls := [u8(1), 2, 3, 4]
	assert analyze_byte_content(&all_controls_without_nuls) == .unknown
	pdf := '%PDF-'.bytes()
	assert analyze_byte_content(&pdf) == .binary
	for enc in [utf16be_encoding, utf16le_encoding] {
		bytes := encode_text('Hello Cyrillic Привет'.to_owned(), enc, false, mut codecs)
		assert analyze_byte_content(&bytes).encoding() or { panic('UTF-16 not recognized') } == enc
	}
	pcm := [u8(1), 0, 2, 0, 3, 0, 4, 0, 5, 0]
	assert analyze_byte_content(&pcm) == .binary
	punctuation := [u8(`!`), 0, `?`, 0, `;`, 0, `:`, 0]
	assert analyze_byte_content(&punctuation) == .binary
}

fn test_utf16_surrogates_and_control_word_thresholds() {
	valid := [u8(0x3d), 0xd8, 0x00, 0xde]
	assert is_plausible_utf16_text(&valid, true)
	lone_high := [u8(0x3d), 0xd8]
	lone_low := [u8(0), 0xdc]
	assert !is_plausible_utf16_text(&lone_high, true) && !is_plausible_utf16_text(&lone_low, true)
	empty := []u8{}
	assert !is_plausible_utf16_text(&empty, true)
	word_with_trailing_byte := [u8(`A`), 0, 255]
	assert is_plausible_utf16_text(&word_with_trailing_byte, true)
	mut threshold := []u8{}
	for _ in 0 .. 49 { threshold << [u8(`A`), 0] }
	threshold << [u8(1), 0]
	assert !is_plausible_utf16_text(&threshold, true)
	threshold << [u8(`A`), 0]
	assert is_plausible_utf16_text(&threshold, true)
}

fn test_only_first_analysis_block_is_used_for_null_heuristics() {
	mut bytes := []u8{len: file_analysis_bytes, init: `a`}
	bytes << []u8{len: file_analysis_bytes}
	assert analyze_byte_content(&bytes) == .unknown
}

fn test_decode_fast_utf8_escape_detection_and_binary_rejection() {
	mut codecs := CodecHarness{}
	plain := decode_text('Hi café 😀'.bytes(), mut codecs) or { panic(err) }
	assert plain.text == 'Hi café 😀' && plain.encoding == utf8_encoding && !plain.has_bom
	assert codecs.decode_calls == 0 && codecs.feeds.load() == 0
	escape := decode_text([u8(`a`), 0x1b, `b`], mut codecs) or { panic(err) }
	assert escape.encoding == codecs.detected && escape.text == 'native-decoded'
	assert codecs.feeds.load() == 1 && codecs.final_feeds.load() == 1 && codecs.detector_drops.load() == 1
	decode_text('%PDF-'.bytes(), mut codecs) or {
		assert err.msg() == 'Binary files cannot be decoded into text'
		return
	}
	assert false
}

fn test_decode_invalid_utf8_and_bom_pinned_encodings() {
	mut codecs := CodecHarness{}
	invalid := decode_text([u8(0xc0), 0xaf], mut codecs) or { panic(err) }
	assert invalid.encoding == codecs.detected && !invalid.has_bom
	assert codecs.last_bytes == [u8(0xc0), 0xaf]
	with_bom := decode_text([u8(0xfe), 0xff, 0, `A`], mut codecs) or { panic(err) }
	assert with_bom.has_bom && with_bom.encoding == utf16be_encoding && codecs.last_remove_bom
	pinned := decode_text([u8(`A`), 0, `B`, 0], mut codecs) or { panic(err) }
	assert !pinned.has_bom && pinned.encoding == utf16le_encoding && !codecs.last_remove_bom
}

fn test_encode_utf16_endianness_surrogates_and_bom_rules() {
	mut codecs := CodecHarness{}
	assert encode_text('A😀'.to_owned(), utf16be_encoding, true, mut codecs) == [
		u8(0xfe),
		0xff,
		0,
		0x41,
		0xd8,
		0x3d,
		0xde,
		0,
	]
	assert encode_text('A😀'.to_owned(), utf16le_encoding, false, mut codecs) == [
		u8(0x41),
		0,
		0x3d,
		0xd8,
		0,
		0xde,
	]
	assert codecs.encode_calls == 0
	assert encode_text('é'.to_owned(), utf8_encoding, false, mut codecs) == 'é'.bytes()
	assert codecs.encode_calls == 0
	assert encode_text('A'.to_owned(), utf8_encoding, true, mut codecs) == [u8(0xef), 0xbb, 0xbf,
		`A`]
	assert encode_text('A'.to_owned(), codecs.detected, true, mut codecs) == [
		u8(0x99),
		0x77,
	]
}

fn consume_task['a](task DetectionTask['a]) {}

fn consume_decoder['a](reader DecodingReader['a]) {}

fn test_detection_yields_per_full_block_then_feeds_final_tail() {
	mut codecs := CodecHarness{}
	mut reader := new_reader_owner(ChunkReader{ bytes: []u8{len: decoding_block_bytes * 2 + 5, init: 7}, chunk: 8191, interruptions: 3 })
	mut task := detect_encoding(reader.borrow_mut() or { panic(err) }, mut codecs)
	assert task.poll() or { panic(err) }.kind == .pending
	assert codecs.feeds.load() == 1 && codecs.final_feeds.load() == 0 && codecs.total_bytes.load() == decoding_block_bytes
	assert task.poll() or { panic(err) }.kind == .pending
	ready := task.poll() or { panic(err) }
	assert ready.kind == .ready && ready.encoding or { panic('missing encoding') } == codecs.detected
	assert codecs.feeds.load() == 3 && codecs.final_feeds.load() == 1
	assert codecs.total_bytes.load() == decoding_block_bytes * 2 + 5 && codecs.checksum.load() == (decoding_block_bytes * 2 + 5) * 7
	consume_task(task)
	assert codecs.detector_drops.load() == 1 && codecs.context.strong_count() == 1
}

fn test_detection_empty_final_block_and_error_propagation() {
	mut codecs := CodecHarness{}
	mut source := new_reader_owner(ChunkReader{ bytes: []u8{} })
	mut task := detect_encoding(source.borrow_mut() or { panic(err) }, mut codecs)
	assert task.poll() or { panic(err) }.kind == .ready
	assert codecs.final_feeds.load() == 1 && codecs.total_bytes.load() == 0
	consume_task(task)
	mut failing := new_reader_owner(ChunkReader{ bytes: 'abc'.bytes(), chunk: 1, error_after: 1 })
	mut failed_task := detect_encoding(failing.borrow_mut() or { panic(err) }, mut codecs)
	failed_task.poll() or {
		assert err.code() == 71
		return
	}
	assert false
}

fn detection_cancellation_context(counter arc.Atomic[int]) arc.Weak[int] {
	mut codecs := CodecHarness{ detector_drops: counter }
	weak := codecs.context.downgrade()
	mut source := new_reader_owner(ChunkReader{ bytes: []u8{len: decoding_block_bytes + 1}, chunk: decoding_block_bytes })
	mut task := detect_encoding(source.borrow_mut() or { panic(err) }, mut codecs)
	assert task.poll() or { panic(err) }.kind == .pending
	consume_task(task)
	assert codecs.context.strong_count() == 1
	return weak
}

fn test_cancelling_pending_detection_releases_captured_native_state() {
	count := arc.new_atomic(0)
	weak := detection_cancellation_context(count.clone())
	assert count.load() == 1 && weak.upgrade() == none
}

fn test_reader_lease_rejects_aliases_and_restores_access_after_cancellation() {
	mut codecs := CodecHarness{}
	mut source := new_reader_owner(ChunkReader{ bytes: []u8{len: decoding_block_bytes + 2, init: 9}, chunk: decoding_block_bytes })
	mut task := detect_encoding(source.borrow_mut() or { panic(err) }, mut codecs)
	mut bytes := []u8{len: 1}
	source.read(mut bytes) or { assert err.msg() == 'reader is already mutably borrowed' }
	source.borrow_mut() or { assert err.msg() == 'reader is already mutably borrowed' }
	assert task.poll() or { panic(err) }.kind == .pending
	consume_task(task)
	assert source.read(mut bytes) or { panic(err) } == 1
	assert bytes[0] == 9
}

struct CountedReader implements Drop, Reader {
mut:
	context  arc.Arc[int]
	drops    arc.Atomic[int]
	position int
}

fn (mut reader CountedReader) read(mut bytes []u8) !int {
	if reader.position > 0 || bytes.len == 0 { return 0 }
	bytes[0] = 65
	reader.position++
	return 1
}

fn (mut reader CountedReader) drop() {
	reader.drops.add(1)
	reader.context.drop()
	reader.drops.drop()
}

fn consume_source(source ReaderOwner) {}

fn retained_source_context(counter arc.Atomic[int]) arc.Weak[int] {
	context := arc.new(7)
	weak := context.downgrade()
	mut source := new_reader_owner(CountedReader{ context: context, drops: counter.clone() })
	mut codecs := CodecHarness{}
	mut task := detect_encoding(source.borrow_mut() or { panic(err) }, mut codecs)
	// Current V accepts moving an owner while a returned generic aggregate
	// holds its borrow. The retained native lease prevents a dangling reader.
	consume_source(source)
	assert counter.load() == 0
	assert task.poll() or { panic(err) }.kind == .ready
	consume_task(task)
	assert counter.load() == 1
	return weak
}

fn test_native_reader_is_released_only_after_its_last_active_lease() {
	count := arc.new_atomic(0)
	weak := retained_source_context(count.clone())
	assert count.load() == 1 && weak.upgrade() == none
}

fn test_decoding_reader_bounded_chunks_interruptions_and_eof_flush() {
	mut codecs := CodecHarness{ final_marker: true }
	mut source := new_reader_owner(ChunkReader{ bytes: 'abcdef'.bytes(), chunk: 3, interruptions: 2 })
	mut reader := new_decoding_reader(source.borrow_mut() or { panic(err) }, utf8_encoding, mut codecs)
	assert reader.encoding() == utf8_encoding
	mut empty := []u8{}
	assert reader.read(mut empty) or { panic(err) } == 0
	mut output := []u8{len: 2}
	mut all := []u8{}
	for {
		count := reader.read(mut output) or { panic(err) }
		if count == 0 { break }
		all << output[..count]
		assert reader.input.len == decoding_block_bytes && reader.output.len <= 4
	}
	assert all == 'abcdef!'.bytes()
	assert reader.read(mut output) or { panic(err) } == 0
	consume_decoder(reader)
	assert codecs.decoder_drops.load() == 1 && codecs.context.strong_count() == 1
}

fn test_decoding_reader_retries_when_decoder_temporarily_has_no_output() {
	mut codecs := CodecHarness{ mode: .delay_first }
	mut source := new_reader_owner(ChunkReader{ bytes: 'abcd'.bytes(), chunk: 2 })
	mut reader := new_decoding_reader(source.borrow_mut() or { panic(err) }, utf8_encoding, mut codecs)
	mut output := []u8{len: 8}
	assert reader.read(mut output) or { panic(err) } == 4
	assert output[..4] == 'abcd'.bytes()
}

fn decoder_error(mode DecoderMode) string {
	mut codecs := CodecHarness{ mode: mode }
	mut source := new_reader_owner(ChunkReader{ bytes: 'abc'.bytes() })
	mut reader := new_decoding_reader(source.borrow_mut() or { panic(err) }, utf8_encoding, mut codecs)
	mut output := []u8{len: 8}
	reader.read(mut output) or {
		if mode == .fail_capacity {
			assert err.code() == out_of_memory_error
		}
		return err.msg()
	}
	return 'no error'.to_owned()
}

fn test_decode_block_reports_capacity_and_incomplete_consumption_errors() {
	assert decoder_error(.fail_capacity) == 'decoded block is too large'
	assert decoder_error(.output_full) == 'decoder did not consume the whole block'
	assert decoder_error(.short_consume) == 'decoder did not consume the whole block'
}

fn decoder_context(counter arc.Atomic[int]) arc.Weak[int] {
	mut codecs := CodecHarness{ decoder_drops: counter }
	weak := codecs.context.downgrade()
	mut source := new_reader_owner(ChunkReader{ bytes: 'a'.bytes(), error_after: 0 })
	mut reader := new_decoding_reader(source.borrow_mut() or { panic(err) }, utf8_encoding, mut codecs)
	mut output := []u8{len: 1}
	reader.read(mut output) or { assert err.code() == 71 }
	consume_decoder(reader)
	assert codecs.context.strong_count() == 1
	return weak
}

fn test_decoding_error_and_cancellation_drop_decoder_context_once() {
	count := arc.new_atomic(0)
	weak := decoder_context(count.clone())
	assert count.load() == 1 && weak.upgrade() == none
}
