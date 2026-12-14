// Original logic/documentation comments, preserved with Rust source line numbers.
module crashreporting

// Rust source line 30
/// Force a backtrace to be printed on panic.
// Rust source line 36
// prevent the macOS crash dialog from popping up
// Rust source line 43
/// Install crash signal handlers and spawn the crash-handler subprocess.
// Rust source line 44
///
// Rust source line 45
/// All work happens lazily in the returned future, so it runs on whichever
// Rust source line 46
/// executor polls it. The keepalive task is passed to `spawn` so the caller
// Rust source line 47
/// decides which executor to schedule it on.
// Rust source line 63
/// Spawn the crash-handler subprocess, connect the IPC client, and run the
// Rust source line 64
/// keepalive ping loop. This is the future returned by [`init`], so it runs on
// Rust source line 65
/// whichever executor the caller polls it with.
// Rust source line 108
// set when the first minidump request is made to avoid generating duplicate crash reports
// Rust source line 111
// only request a minidump once
// Rust source line 119
// on macos this "ping" is needed to ensure that all our
// Rust source line 120
// `client.send_message` calls have been processed before we trigger the
// Rust source line 121
// minidump request.
// Rust source line 196
/// The diagnostic the C runtime recorded before aborting the process, e.g.
// Rust source line 197
/// glibc's "free(): invalid pointer". Only present when the crash was a
// Rust source line 198
/// runtime-initiated abort rather than a signal like SIGSEGV or a panic.
// Rust source line 203
/// Session state the crashed application attached with [`set_tag`], keyed
// Rust source line 204
/// by Sentry submission field.
// Rust source line 209
/// Where to find the C runtime's abort diagnostic in the crashed process's
// Rust source line 210
/// memory. Sent by the client at startup so that after a crash the server can
// Rust source line 211
/// recover the message with `process_vm_readv`; the crashed process itself
// Rust source line 212
/// can't safely do this work, since its heap may be corrupt and its allocator
// Rust source line 213
/// locks may be held by the crashed thread.
// Rust source line 235
/// The Sentry field identifying the crashing user, which the uploader falls
// Rust source line 236
/// back to filling in itself when a session never reported one.
// Rust source line 276
/// Attaches a value to every crash this session produces from now on, or clears
// Rust source line 277
/// it when `value` is `None`. A later call with the same key replaces the
// Rust source line 278
/// earlier value, so independent callers can each track state that changes
// Rust source line 279
/// during a session without coordinating.
// Rust source line 280
///
// Rust source line 281
/// `key` is the Sentry submission field to upload the value under, such as
// Rust source line 282
/// `sentry[user][username]` or any name under `sentry[tags]`, which is why the
// Rust source line 283
/// value reaches Sentry without the crash handler modelling what it means.
// Rust source line 288
/// Applies several tag updates as one crash-handler message, so a crash cannot
// Rust source line 289
/// observe part of a logical state change.
// Rust source line 305
/// Requests an orderly exit from the crash-handler sidecar.
// Rust source line 320
/// glibc records the diagnostic it prints just before aborting (malloc integrity
// Rust source line 321
/// failures like "free(): invalid pointer", assertion failures, stack-smashing
// Rust source line 322
/// reports) in the private global `__abort_msg`, specifically so it can be
// Rust source line 323
/// recovered post-mortem. Resolve its address here, in a safe context at startup.
// Rust source line 324
/// The symbol is only exported at the GLIBC_PRIVATE version, which plain `dlsym`
// Rust source line 325
/// won't resolve, and it has no stability guarantee, so a null result (e.g. musl,
// Rust source line 326
/// or a future glibc removing it) just disables this diagnostic.
// Rust source line 339
/// Read the crashed process's abort diagnostic. `__abort_msg` points to a
// Rust source line 340
/// `struct abort_msg_s { unsigned int size; char msg[]; }` that glibc allocates
// Rust source line 341
/// with mmap so that it stays intact even when the heap is corrupt. `size` is
// Rust source line 342
/// the total byte size of that mapping (header included, rounded up to whole
// Rust source line 343
/// pages), not the message length; the message itself is NUL-terminated.
// Rust source line 361
/// How many message bytes to read given the `size` field of glibc's
// Rust source line 362
/// `abort_msg_s`. `size` holds the total size of the mmap'd allocation, so a
// Rust source line 363
/// value that isn't a whole number of pages means the layout has changed and
// Rust source line 364
/// we shouldn't trust it. Reading is capped at (one page minus the header),
// Rust source line 365
/// which both bounds the work and ensures the read never extends past the end
// Rust source line 366
/// of the mapping.
// Rust source line 369
// Every Linux page size (4 KiB, 16 KiB, 64 KiB, ...) is a multiple of 4 KiB.
// Rust source line 381
/// The message is NUL-terminated inside a zero-filled mapping, so truncate at
// Rust source line 382
/// the first NUL; `trim` alone would keep the padding, since NUL is not
// Rust source line 383
/// whitespace.
// Rust source line 445
// TODO: clean this up once https://github.com/EmbarkStudios/crash-handling/issues/101 is addressed
// Rust source line 469
// The crashed process is still alive at this point: it stays parked in
// Rust source line 470
// its signal handler until the server acknowledges the dump request,
// Rust source line 471
// which happens after this callback returns.
// Rust source line 546
/// Rust's string-slicing panics embed the user's string content in the message,
// Rust source line 547
/// e.g. "byte index 4 is out of bounds of `a`". Strip that suffix so we
// Rust source line 548
/// don't upload arbitrary user text in crash reports.
// Rust source line 551
// Older rustc (pre-1.95):
// Rust source line 554
// Newer rustc (1.95+):
// Rust source line 555
// https://github.com/rust-lang/rust/pull/145024
// Rust source line 595
// https://learn.microsoft.com/en-us/windows/win32/debug/system-error-codes--0-499-
// Rust source line 596
// (MORE_DATA_AVAILABLE)
// Rust source line 676
// By default, Windows enables a "busy" cursor when a GUI application is launched.
// Rust source line 677
// This cursor is disabled once the application starts processing window messages.
// Rust source line 678
// Since the crash handler process doesn't process messages, this "busy" cursor stays enabled for a long time.
// Rust source line 679
// Disable the cursor feedback to prevent this from happening.
