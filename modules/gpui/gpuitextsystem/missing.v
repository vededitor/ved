module gpuitextsystem

import sync.arc
import time

pub struct MissingGlyph implements IClone, Drop {
mut:
	text  string
	class FallbackFontClass
}

pub fn new_missing_glyph(grapheme string, class FallbackFontClass) MissingGlyph {
	return MissingGlyph{grapheme, class}
}

pub fn (glyph &'a MissingGlyph) grapheme['a]() &'a string { return &glyph.text }

pub fn (glyph &MissingGlyph) font_class() FallbackFontClass { return glyph.class }

fn (glyph &MissingGlyph) key() string { return '${int(glyph.class)}:${glyph.text}' }

pub interface MissingGlyphSink {
	report(missing_glyphs []MissingGlyph)
}

pub fn report_missing(sink &MissingGlyphSink, glyphs []MissingGlyph) { sink.report(glyphs) }

struct QueuedMissingGlyph implements IClone {
	generation u64
	glyph      MissingGlyph
}

struct Mailbox {
mut:
	queue   []QueuedMissingGlyph
	closed  bool
	senders int = 1
}

struct GlyphChannel {
	wake chan bool
mut:
	mailbox shared Mailbox
}

struct MissingGlyphState {
mut:
	reported       map[string]bool
	reported_order []string
	generation     u64
}

fn (mut state MissingGlyphState) reset(generation u64) {
	state.reported.clear()
	state.reported_order.clear()
	state.generation = generation
}

pub struct MissingGlyphReporter implements Drop {
	generation arc.Atomic[u64]
	channel    arc.Arc[GlyphChannel]
mut:
	dropped bool
}

pub fn new_reporter() MissingGlyphReporter {
	return MissingGlyphReporter{ generation: arc.new_atomic(u64(0)), channel: arc.new(GlyphChannel{ wake: chan bool{cap: 1} }) }
}

pub fn (reporter &MissingGlyphReporter) clone() MissingGlyphReporter {
	channel := reporter.channel.get()
	lock channel.mailbox {
		channel.mailbox.senders++
	}
	return MissingGlyphReporter{ generation: reporter.generation.clone(), channel: reporter.channel.clone() }
}

pub fn (reporter &MissingGlyphReporter) reset() { reporter.generation.add(1) }

pub fn (reporter &MissingGlyphReporter) report(glyphs []MissingGlyph) {
	channel := reporter.channel.get()
	generation := reporter.generation.load()
	mut unique := map[string]bool{}
	lock channel.mailbox {
		if channel.mailbox.closed { return }
		// Repetitions within a line must not fill the queue before its other
		// missing glyphs. Cross-report deduplication belongs to the receiver.
		for glyph in glyphs {
			key := glyph.key()
			if key in unique { continue }
			unique[key] = true
			if channel.mailbox.queue.len == max_reported_missing_glyphs { break }
			channel.mailbox.queue << QueuedMissingGlyph{generation, glyph.clone()}
		}
		select {
			channel.wake <- true {
			}
			else {
			}
		}
	}
}

pub struct MissingGlyphReceiver implements Drop {
	generation arc.Atomic[u64]
	channel    arc.Arc[GlyphChannel]
mut:
	state   MissingGlyphState
	dropped bool
}

pub fn new_receiver(reporter &MissingGlyphReporter) MissingGlyphReceiver {
	return MissingGlyphReceiver{ generation: reporter.generation.clone(), channel: reporter.channel.clone() }
}

// A nonblocking poll is exposed for host executors. recv below preserves the
// source's wait-until-a-new-report contract by waiting on the notification channel.
pub fn (mut receiver MissingGlyphReceiver) poll_recv() ![]MissingGlyph {
	if receiver.dropped { return error('reporting channel is closed') }
	channel := receiver.channel.get()
	mut batch := []MissingGlyph{}
	lock channel.mailbox {
		if channel.mailbox.closed && channel.mailbox.queue.len == 0 {
			return error('reporting channel is closed')
		}
		count := if channel.mailbox.queue.len < max_reported_missing_glyphs {
			channel.mailbox.queue.len
		} else {
			max_reported_missing_glyphs
		}
		for _ in 0 .. count {
			queued := channel.mailbox.queue[0].clone()
			channel.mailbox.queue.delete(0)
			generation := receiver.generation.load()
			if receiver.state.generation != generation {
				receiver.state.reset(generation)
				batch.clear()
			}
			key := queued.glyph.key()
			if queued.generation != generation || key in receiver.state.reported { continue }
			receiver.state.reported[key] = true
			receiver.state.reported_order << key.clone()
			batch << queued.glyph.clone()
			if receiver.state.reported.len > max_reported_missing_glyphs {
				expired := receiver.state.reported_order[0].clone()
				receiver.state.reported_order.delete(0)
				receiver.state.reported.delete(expired)
			}
		}
	}
	return batch
}

pub fn (mut receiver MissingGlyphReceiver) recv() ![]MissingGlyph {
	for {
		batch := receiver.poll_recv()!
		if batch.len > 0 { return batch }
		// A producer can keep refilling the queue with already-reported
		// glyphs. Bound work per poll even when every report is filtered out.
		time.sleep(0)
		if _ := <-receiver.channel.get().wake {
		} else {
			return error('reporting channel is closed')
		}
	}
	return error('reporting channel is closed')
}

@[markused]
pub fn (mut receiver MissingGlyphReceiver) drop() {
	if receiver.dropped { return }
	channel := receiver.channel.get()
	lock channel.mailbox {
		if !channel.mailbox.closed {
			channel.mailbox.closed = true
			channel.mailbox.queue.clear()
			channel.wake.close()
		}
	}
	receiver.dropped = true
	receiver.state = MissingGlyphState{}
	receiver.generation.drop()
	receiver.channel.drop()
}

@[markused]
pub fn (mut glyph MissingGlyph) drop() {
	glyph.text = ''.to_owned()
}

@[markused]
pub fn (mut reporter MissingGlyphReporter) drop() {
	if reporter.dropped { return }
	channel := reporter.channel.get()
	lock channel.mailbox {
		channel.mailbox.senders--
		if channel.mailbox.senders == 0 && !channel.mailbox.closed {
			channel.mailbox.closed = true
			channel.wake.close()
		}
	}
	reporter.dropped = true
	reporter.generation.drop()
	reporter.channel.drop()
}
