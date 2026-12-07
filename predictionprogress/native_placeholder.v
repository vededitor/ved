module predictionprogress

// Explicit missing-service implementation for a host that has not connected
// terminal I/O, native timing/thread scheduling, or the process logger yet.
pub struct UnavailableRuntime {}
pub fn (_ UnavailableRuntime) now_ns() u64 { panic('progress native clock is not connected') }
pub fn (_ UnavailableRuntime) environment_present(_ &string) bool { panic('progress environment adapter is not connected') }
pub fn (_ UnavailableRuntime) stderr_is_terminal() bool { panic('progress terminal adapter is not connected') }
pub fn (_ UnavailableRuntime) terminal_size() TerminalSize { panic('progress terminal-size adapter is not connected') }
pub fn (_ UnavailableRuntime) write(_ &string) { panic('progress stderr adapter is not connected') }
pub fn (_ UnavailableRuntime) flush() { panic('progress stderr adapter is not connected') }
pub fn (_ UnavailableRuntime) install_logger() { panic('progress logger adapter is not connected') }
pub fn (_ UnavailableRuntime) set_info_log_level() { panic('progress logger adapter is not connected') }
pub fn (_ UnavailableRuntime) spawn_ticker(_ Ticker, _ u64) u64 { panic('progress ticker scheduler is not connected') }
pub fn (_ UnavailableRuntime) join_ticker(_ u64) { panic('progress ticker scheduler is not connected') }
pub fn (_ UnavailableRuntime) detach_ticker(_ u64) { panic('progress ticker scheduler is not connected') }
pub fn (_ UnavailableRuntime) run_directory() string { panic('progress RUN_DIR adapter is not connected') }
