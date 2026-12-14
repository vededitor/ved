module rodioext

import math

#include "@VMODROOT/modules/platform/common/rodioext/ownership_checks/counters.h"
fn C.rodioext_reset()
fn C.rodioext_release(int)
fn C.rodioext_called(int)
fn C.rodioext_drop_count(int) int
fn C.rodioext_call_count(int) int

struct AddProcessor implements Owned, Drop {
 id int
 increment f32
mut:
 expected []f32
}
fn (mut callback AddProcessor) process(mut buffer []f32) {
 C.rodioext_called(callback.id)
 assert buffer == callback.expected
 for index in 0 .. buffer.len { buffer[index] += callback.increment }
}
fn (mut callback AddProcessor) drop() { C.rodioext_release(callback.id); unsafe { callback.expected.free() } }
struct CheckInspector implements Owned, Drop {
 id int
mut:
 expected []f32
}
fn (mut callback CheckInspector) inspect(buffer &[]f32) { C.rodioext_called(callback.id); assert *buffer == callback.expected }
fn (mut callback CheckInspector) drop() { C.rodioext_release(callback.id); unsafe { callback.expected.free() } }
struct CountSource implements Owned, Drop {
 id int
mut:
 inner Source
}
fn (mut source CountSource) drop() { C.rodioext_release(source.id); source.inner.drop() }
fn (mut source CountSource) next() ?f32 { return source.inner.next() }
fn (source &CountSource) size_hint() SizeHint { return source.inner.size_hint() }
fn (_ &CountSource) current_span_len() ?int { return 99 }
fn (source &CountSource) channels() u16 { return source.inner.channels() }
fn (source &CountSource) sample_rate() u32 { return source.inner.sample_rate() }
fn (source &CountSource) total_duration() ?u64 { return source.inner.total_duration() }
fn collect_processed(mut source ProcessBuffer) []f32 { mut result := []f32{}; for { value := source.next() or { break }; result << value }; return result }
fn collect_inspected(mut source InspectBuffer) []f32 { mut result := []f32{}; for { value := source.next() or { break }; result << value }; return result }
fn process_lifetime_case() {
 input := unsafe { native_source(CountSource{id:1,inner:samples([f32(0),1,2,3,4],1,1)}) }
 callback := unsafe { processor(AddProcessor{id:2,increment:1,expected:[f32(0),1,2,3,4]}) }
 mut converted := process_buffer(input,callback,5)
 assert converted.buffered().len == 5
 assert converted.channels() == 1 && converted.sample_rate() == 1
 assert converted.current_span_len() == none
 assert converted.total_duration() or { 0 } == 5000000000
 assert collect_processed(mut converted) == [f32(1),2,3,4,5]
 assert C.rodioext_call_count(2) == 1
}
fn test_process_complete_buffers_callbacks_and_owned_capture_drop() {
 C.rodioext_reset()
 process_lifetime_case()
 assert C.rodioext_drop_count(1) == 1 && C.rodioext_drop_count(2) == 1
 callback := unsafe { processor(AddProcessor{id:3,expected:[f32(0),1,2]}) }
 mut converted := process_buffer(samples([f32(0),1,2,3,4],1,1),callback,3)
 assert converted.next() or { -1 } == 0
 // The upstream iterator forwards the inner hint even while processed output remains.
 assert converted.size_hint().lower == 2
 assert collect_processed(mut converted) == [f32(1),2]
 assert C.rodioext_call_count(3) == 1
}
fn inspector_lifetime_case() {
 callback := unsafe { inspector(CheckInspector{id:4,expected:[f32(0),1,2]}) }
 mut converted := inspect_buffer(samples([f32(0),1,2,3,4],1,1),callback,3)
 assert converted.channels() == 1 && converted.sample_rate() == 1
 assert converted.current_span_len() == none
 assert converted.total_duration() or { 0 } == 5000000000
 assert converted.size_hint().lower == 5
 assert collect_inspected(mut converted) == [f32(0),1,2,3,4]
 assert C.rodioext_call_count(4) == 1
}
fn test_inspection_preserves_partial_tail_and_releases_callback() {
 C.rodioext_reset()
 inspector_lifetime_case()
 assert C.rodioext_drop_count(4) == 1
 callback := unsafe { inspector(CheckInspector{id:5,expected:[f32(0),1,2,3,4]}) }
 mut converted := inspect_buffer(samples([f32(0),1,2,3,4],1,1),callback,5)
 assert collect_inspected(mut converted).len == 5
 assert C.rodioext_call_count(5) == 1
}
fn test_take_samples_metadata_eof_decrement_and_duration_rounding() {
 mut source := take_samples(samples([f32(1),2,3],2,3),5)
 assert source.size_hint().lower == 0 && source.size_hint().upper or { -1 } == 5
 assert source.current_span_len() == none
 assert source.channels() == 2 && source.sample_rate() == 3
 assert source.total_duration() or { 0 } == 833333333
 assert source.next() or { 0 } == 1
 assert source.next() or { 0 } == 2
 assert source.next() or { 0 } == 3
 assert source.next() == none
 assert source.size_hint().upper or { -1 } == 1
 assert source.next() == none
 assert source.size_hint().upper or { -1 } == 0
 assert seconds_to_duration(0.0) == 0
 assert seconds_to_duration(0.25) == 250000000
 assert seconds_to_duration(1.0/3.0) == 333333333
 assert seconds_to_duration(1.0/1024.0) == 976562
 assert seconds_to_duration(3.0/1024.0) == 2929688
 assert seconds_to_duration(1e-100) == 0
}
fn test_mono_channel_means_previous_divisor_and_eight_channel_clamp() {
 mut mono := possibly_disconnected_channels_to_mono(samples([f32(2),4,6,8],2,48000))
 assert mono.channels() == 1 && mono.sample_rate() == 48000 && mono.current_span_len() == none
 assert mono.next() or { -1 } == 3
 assert mono.next() or { -1 } == 7
 assert mono.next() == none
 assert math.abs(update_mean(f32(0),f32(-5))-f32(0.01)) < 1e-8
 mut quiet := possibly_disconnected_channels_to_mono(samples([]f32{len:2600},2,48000))
 for _ in 0 .. 1300 { assert quiet.next() or { -1 } == 0 }
 assert quiet.connected_channels == 1
 mut clamped := possibly_disconnected_channels_to_mono(samples([f32(1),1,1,1,1,1,1,1,9,9,9,9,9,9,9,9],9,48000))
 assert clamped.input_channel_count == 8
 assert clamped.next() or { -1 } == 1
 assert clamped.next() or { -1 } == 9
}
fn test_replay_queue_fifo_force_push_and_separate_last_chunk_accounting() {
 queue := new_replay_queue(2,3)
 assert queue.len() == 0
 queue.push_normal([f32(1),2,3])
 assert queue.len() == 0
 queue.push_normal([f32(4),5,6])
 assert queue.len() == 3
 queue.push_normal([f32(7),8,9])
 queue.push_last([f32(10),11])
 assert queue.len() == 5
 assert queue.pop() or { []f32{} } == [f32(4),5,6]
 assert queue.pop() or { []f32{} } == [f32(7),8,9]
 assert queue.pop() == none
 assert queue.len() == 2
 queue.push_last([f32(12)])
 assert queue.len() == 1
}
fn test_replay_continues_after_history_and_keeps_only_latest() {
 mut replay, mut source := replayable(samples([f32(0),1,2,3,4],1,1),3000000000) or { panic(err) }
 for _ in 0 .. 3 { assert source.next() != none }
 for expected in [f32(0),1,2] { assert replay.next() or { -1 } == expected }
 for { _ := source.next() or { break } }
 assert replay.next() or { -1 } == 3
 assert replay.next() or { -1 } == 4
 assert replay.next() == none
 mut latest, mut producer := replayable(samples([f32(0),1,2,3,4],1,1),2000000000) or { panic(err) }
 for _ in 0 .. 5 { assert producer.next() != none }
 assert latest.next() or { -1 } == 3
 assert latest.next() or { -1 } == 4
 assert producer.next() == none
 assert latest.next() == none
}
fn test_replay_history_duration_metadata_and_source_flag_predicate() {
 mut replay, mut source := replayable(samples([]f32{len:40000},1,16000),2000000000) or { panic(err) }
 assert replay.samples_ready() == 0
 assert !replay.source_is_active()
 assert replay.channels() == 1 && replay.sample_rate() == 16000
 assert replay.total_duration() == none && replay.current_span_len() == none
 assert replay.size_hint().upper == none
 for _ in 0 .. 40000 { assert source.next() != none }
 ready := replay.samples_ready()
 assert ready >= 32000-1600
 for _ in 0 .. ready { assert replay.next() != none }
 assert source.next() == none
 assert !replay.source_is_active()
 mut partial, mut producer := replayable(samples([]f32{len:40000},1,16000),2000000000) or { panic(err) }
 for _ in 0 .. 8000 { assert producer.next() != none }
 producer.drop()
 assert partial.samples_ready() >= 8000-1600
 // The upstream expression is active && strong_count < 2; avoid its blocking empty-queue branch.
 assert partial.source_is_active()
 if _, _ := replayable(samples([]f32{},1,1),99999999) { assert false } else { assert err.msg().contains('100ms') }
}
fn test_replay_does_not_emit_or_flush_partial_chunk_and_eof_replaces_it() {
 mut replay, mut source := replayable(samples([f32(1),2,3],1,100),100000000) or { panic(err) }
 for _ in 0 .. 3 { assert source.next() != none }
 assert source.next() == none
 assert replay.samples_ready() == 3
 assert replay.next() == none
 assert source.next() == none
 assert replay.samples_ready() == 0
}
struct RecordingConversions {
mut:
 input u32
 target u32
 channels u16
 uniform bool
}
fn (mut api RecordingConversions) sample_rate_converter(source Source,input u32,target u32,channels u16) Source {
 api.input=input; api.target=target; api.channels=channels
 return source
}
fn (mut api RecordingConversions) uniform_source_iterator(source Source,channels u16,rate u32) Source {
 api.uniform=true; api.target=rate; api.channels=channels
 return source
}
fn test_external_converter_construction_keeps_local_metadata_and_ownership() {
 mut api := RecordingConversions{}
 mut converted := constant_samplerate(samples([f32(1),2],2,44100),48000,mut api)
 assert api.input == 44100 && api.target == 48000 && api.channels == 2
 assert converted.sample_rate() == 48000 && converted.channels() == 2
 assert converted.current_span_len() == none && converted.total_duration() == none
 assert converted.size_hint().lower == 2 && converted.next() or { 0 } == 1
 mut uniform := constant_params(samples([f32(3)],1,22050),2,48000,mut api)
 assert api.uniform && api.channels == 2 && api.target == 48000
 assert uniform.next() or { 0 } == 3
}

fn mono_chain_lifetime() {
 input := unsafe { native_source(CountSource{id:6,inner:samples([f32(1),3],2,4)}) }
 mono := possibly_disconnected_channels_to_mono(input)
 assert mono.size_hint().lower == 0 && mono.size_hint().upper == none
 boxed := unsafe { native_source(mono) }
 mut taken := take_samples(boxed,1)
 assert taken.channels() == 1 && taken.sample_rate() == 4
 assert taken.next() or { -1 } == 2
 assert taken.next() == none
}
fn test_mono_inherited_iterator_hint_source_api_chaining_and_drop() {
 C.rodioext_reset()
 mono_chain_lifetime()
 assert C.rodioext_drop_count(6) == 1
}
