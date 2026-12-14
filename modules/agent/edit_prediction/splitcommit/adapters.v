// SPDX-License-Identifier: GPL-3.0-or-later
module splitcommit

import sync.arc
import modules.agent.edit_prediction.predictionworddiff

// Native context owns its release callback. Its Arc is retained by open readers
// and random sources; those unique handles close before releasing that Arc.
pub struct NativeState implements Drop {
pub:
	handle  u64
	release fn (u64) = no_release
}

fn (mut state NativeState) drop() { state.release(state.handle) }

fn no_release(_ u64) {}

pub struct Engine implements IClone, Drop {
pub mut:
	state arc.Arc[NativeState]
pub:
	api SiblingApi
}

fn (mut engine Engine) drop() { engine.state.drop() }

pub fn new_engine(handle u64, release fn (u64), api SiblingApi) Engine {
	return Engine{ state: arc.new(NativeState{ handle: handle, release: release }), api: api }
}

pub fn placeholder_engine() Engine { return new_engine(0, no_release, SiblingApi{}) }

pub struct ReadLine implements IClone {
pub:
	done bool
	text string
}

pub struct SiblingApi {
pub:
	parse_patch    fn (&NativeState, &string) !Patch                 = missing_parse
	render_patch   fn (&NativeState, &Patch) !string                 = missing_render
	extract_edits  fn (&NativeState, &Patch, &[]u64) !PatchPair      = missing_extract
	locate_edit    fn (&NativeState, &Patch, i64) !OptionalLocation  = missing_locate
	edit_locations fn (&NativeState, &Patch) ![]EditLocation         = missing_locations
	tokenize       fn (&NativeState, &string) ![]string              = tokenize_words
	diff_tokens    fn (&NativeState, &[]string, &[]string) ![]DiffOp = compare_words
	diff_chars     fn (&NativeState, &string, &string) ![]DiffOp     = missing_diff_chars
	new_rng        fn (&NativeState, ?u64) !u64                      = missing_rng
	close_rng      fn (&NativeState, u64)                        = no_close
	random_range   fn (&NativeState, u64, u64, u64) !u64         = missing_range
	random_bool    fn (&NativeState, u64, f64) !bool             = missing_bool
	shuffle        fn (&NativeState, u64, &[]u64) ![]u64         = missing_shuffle
	entropy_seed   fn (&NativeState) !u64                        = missing_entropy
	open_reader    fn (&NativeState, &string) !u64               = missing_open
	next_line      fn (&NativeState, u64) !ReadLine              = missing_line
	close_reader   fn (&NativeState, u64)                        = no_close
	decode_commit  fn (&NativeState, &string) !AnnotatedCommit   = missing_decode
	encode_example fn (&NativeState, &ExampleSpec, bool) !string = missing_encode
	write_output   fn (&NativeState, ?string, &string) !         = missing_write
	stderr         fn (&NativeState, &string, bool) !            = missing_stderr
}

fn missing_parse(_ &NativeState, _ &string) !Patch {
	return error('splitcommit: connect reorder_patch.Patch.parse_unified_diff')
}

fn missing_render(_ &NativeState, _ &Patch) !string {
	return error('splitcommit: connect reorder_patch.Patch.to_string')
}

fn missing_extract(_ &NativeState, _ &Patch, _ &[]u64) !PatchPair {
	return error('splitcommit: connect reorder_patch.extract_edits')
}

fn missing_locate(_ &NativeState, _ &Patch, _ i64) !OptionalLocation {
	return error('splitcommit: connect reorder_patch.locate_edited_line')
}

fn missing_locations(_ &NativeState, _ &Patch) ![]EditLocation {
	return error('splitcommit: connect reorder_patch.edit_locations')
}

fn tokenize_words(_ &NativeState, text &string) ![]string {
	return predictionworddiff.tokenize(text)
}

fn compare_words(_ &NativeState, old &[]string, new &[]string) ![]DiffOp {
	mut result := []DiffOp{}
	for op in predictionworddiff.diff_tokens(old, new) {
		tag := match op.tag {
			.equal { DiffTag.equal }
			.delete { DiffTag.delete }
			.insert { DiffTag.insert }
			.replace { DiffTag.replace }
		}
		result << DiffOp{tag, op.old_start, op.old_end, op.new_start, op.new_end}
	}
	return result
}

fn missing_diff_chars(_ &NativeState, _ &string, _ &string) ![]DiffOp {
	return error('splitcommit: connect similar.TextDiff.from_chars')
}

fn missing_rng(_ &NativeState, _ ?u64) !u64 {
	return error('splitcommit: connect rand StdRng/ThreadRng')
}

fn missing_range(_ &NativeState, _ u64, _ u64, _ u64) !u64 {
	return error('splitcommit: connect rand.random_range')
}

fn missing_bool(_ &NativeState, _ u64, _ f64) !bool {
	return error('splitcommit: connect rand.random_bool')
}

fn missing_shuffle(_ &NativeState, _ u64, _ &[]u64) ![]u64 {
	return error('splitcommit: connect rand.SliceRandom.shuffle')
}

fn missing_entropy(_ &NativeState) !u64 { return error('splitcommit: connect rand.random') }

fn missing_open(_ &NativeState, _ &string) !u64 {
	return error('splitcommit: connect stdin/filesystem BufRead')
}

fn missing_line(_ &NativeState, _ u64) !ReadLine {
	return error('splitcommit: connect BufRead.lines')
}

fn missing_decode(_ &NativeState, _ &string) !AnnotatedCommit {
	return error('splitcommit: connect serde AnnotatedCommit decoding')
}

fn missing_encode(_ &NativeState, _ &ExampleSpec, _ bool) !string {
	return error('splitcommit: connect serde ExampleSpec serialization')
}

fn missing_write(_ &NativeState, _ ?string, _ &string) ! {
	return error('splitcommit: connect filesystem/stdout write')
}

fn missing_stderr(_ &NativeState, _ &string, _ bool) ! {
	return error('splitcommit: connect stderr/flush')
}

fn no_close(_ &NativeState, _ u64) {}

pub struct RandomSource implements Drop {
mut:
	engine Engine
	handle u64
	active bool
}

fn (mut rng RandomSource) drop() {
	if rng.active {
		rng.engine.api.close_rng(rng.engine.state.get(), rng.handle)
		rng.engine.drop()
		rng.active = false
	}
}

pub fn (engine &Engine) random_source(seed ?u64) !RandomSource {
	handle := engine.api.new_rng(engine.state.get(), seed)!
	return RandomSource{ engine: engine.clone(), handle: handle, active: true }
}

fn (mut rng RandomSource) range(low u64, high u64) !u64 {
	assert rng.active && low <= high
	value := rng.engine.api.random_range(rng.engine.state.get(), rng.handle, low, high)!
	if value < low || value > high {
		return error('splitcommit: random adapter returned a value outside the inclusive range')
	}
	return value
}

fn (mut rng RandomSource) boolean(probability f64) !bool {
	assert rng.active
	return rng.engine.api.random_bool(rng.engine.state.get(), rng.handle, probability)
}

fn (mut rng RandomSource) shuffle(values &[]u64) ![]u64 {
	assert rng.active
	return rng.engine.api.shuffle(rng.engine.state.get(), rng.handle, values)
}

struct InputReader implements Drop {
mut:
	engine Engine
	handle u64
	active bool
}

fn (mut reader InputReader) drop() {
	if reader.active {
		reader.engine.api.close_reader(reader.engine.state.get(), reader.handle)
		reader.engine.drop()
		reader.active = false
	}
}

fn (engine &Engine) open_reader(path &string) !InputReader {
	handle := engine.api.open_reader(engine.state.get(), path)!
	return InputReader{ engine: engine.clone(), handle: handle, active: true }
}

fn (mut reader InputReader) next() !ReadLine {
	return reader.engine.api.next_line(reader.engine.state.get(), reader.handle)
}

fn (engine &Engine) parse(text &string) !Patch {
	return engine.api.parse_patch(engine.state.get(), text)
}

fn (engine &Engine) render(patch &Patch) !string {
	return engine.api.render_patch(engine.state.get(), patch)
}

fn (engine &Engine) locate(patch &Patch, index i64) !OptionalLocation {
	return engine.api.locate_edit(engine.state.get(), patch, index)
}

fn (engine &Engine) locations(patch &Patch) ![]EditLocation {
	return engine.api.edit_locations(engine.state.get(), patch)
}
