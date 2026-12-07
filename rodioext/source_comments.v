module rodioext

// Upstream logic and API comments retained with their original source locations.

// Source line 23
// These all require constant sources (so the span is infinitely long)

// Source line 24
// this is not guaranteed by rodio however we know it to be true in all our

// Source line 25
// applications. Rodio desperately needs a constant source concept.

// Source line 70
/// Maintains a live replay with a history of at least `duration` seconds.

// Source line 71
///

// Source line 72
/// Note:

// Source line 73
/// History can be 100ms longer if the source drops before or while the

// Source line 74
/// replay is being read

// Source line 75
///

// Source line 76
/// # Errors

// Source line 77
/// If duration is smaller than 100ms

// Source line 181
// not supported (not used by us)

// Source line 187
/// constant source, only works on a single span

// Source line 192
/// running mean of second channel 'volume'

// Source line 259
/// constant source, only works on a single span

// Source line 284
// does not support spans

// Source line 304
/// constant source, only works on a single span

// Source line 309
/// The last chunk in the queue may be smaller than

// Source line 310
/// the normal chunk size. This is always equal to the

// Source line 311
/// size of the last element in the queue.

// Source line 312
/// (so normally chunk_size)

// Source line 324
/// Returns the length in samples

// Source line 335
// removes element that was inserted first

// Source line 351
/// constant source, only works on a single span

// Source line 359
/// Buffer used for both input and output.

// Source line 361
/// Next already processed sample is at this index

// Source line 362
/// in buffer.

// Source line 363
///

// Source line 364
/// If this is equal to the length of the buffer we have no more samples and

// Source line 365
/// we must get new ones and process them

// Source line 419
/// constant source, only works on a single span

// Source line 427
/// Stores already emitted samples, once its full we call the callback.

// Source line 429
/// Next free element in buffer. If this is equal to the buffer length

// Source line 430
/// we have no more free elements.

// Source line 484
/// constant source, only works on a single span

// Source line 500
// If the buffer is full send it

// Source line 536
/// constant source, only works on a single span

// Source line 549
// - source could return None and not drop

// Source line 550
// - source could be dropped before returning None

// Source line 554
/// Number of samples in the buffer and can be returned without blocking.

// Source line 578
// The queue does not support blocking on a next item. We want this queue as it

// Source line 579
// is quite fast and provides a fixed size. We know how many samples are in a

// Source line 580
// buffer so if we do not get one now we must be getting one after `sleep_duration`.

// Source line 592
// source is not compatible with spans
