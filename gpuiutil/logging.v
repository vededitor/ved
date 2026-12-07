module gpuiutil

pub enum Level { error warn info debug trace }
pub struct Location implements Owned {
pub:
 file string
 line u32
 windows bool
}
pub struct Diagnostic implements Owned {
pub:
 display string
 debug string
}
pub struct LogRecord implements Owned {
pub:
 target string
 module_path ?string
 message string
 file string
 line u32
 level Level
}
pub interface Logger {
mut:
 log(record LogRecord)
 capture_backtrace() string
}
pub struct ResultValue[T] implements Owned {
 value ?T
 diagnostic ?Diagnostic
}
pub fn success[T](value T) ResultValue[T] { return ResultValue[T]{value:value} }
pub fn failure[T](diagnostic Diagnostic) ResultValue[T] { return ResultValue[T]{diagnostic:diagnostic} }
pub fn (result &ResultValue[T]) is_ok() bool { return result.diagnostic == none }
pub fn log_with_level[T](result ResultValue[T], level Level, caller Location, mut logger Logger) ?T {
 if diagnostic := result.diagnostic {
  log_error_with_caller(caller,&diagnostic.display,level,mut logger)
  return none
 }
 return result.value
}
pub fn result_log_err[T](result ResultValue[T], caller Location, mut logger Logger) ?T {
 return log_with_level(result,Level.error,caller,mut logger)
}
pub fn warn_on_err[T](result ResultValue[T], caller Location, mut logger Logger) ?T {
 return log_with_level(result,Level.warn,caller,mut logger)
}
pub fn log_err_with_backtrace[T](result ResultValue[T], caller Location, mut logger Logger) ?T {
 if diagnostic := result.diagnostic {
  debug := debug_as_display(&diagnostic)
  log_error_with_caller(caller,&debug,Level.error,mut logger)
  return none
 }
 return result.value
}
pub fn debug_assert_ok[T](result ResultValue[T], reason &string, debug_assertions bool, caller Location, mut logger Logger) ResultValue[T] {
 if diagnostic := result.diagnostic {
  message := '${*reason} - ${diagnostic.display}'
  debug_panic(&message,debug_assertions,caller,mut logger)
 }
 return result
}
pub fn anyhow[T](result ResultValue[T]) !T {
 if diagnostic := result.diagnostic { return error(diagnostic.display.clone()) }
 return result.value or { panic('invalid ResultValue') }
}
pub fn debug_as_display(error_value &Diagnostic) string { return error_value.debug.clone() }
pub fn log_err(error_value &Diagnostic, caller Location, mut logger Logger) {
 log_error_with_caller(caller,&error_value.display,Level.error,mut logger)
}
pub fn debug_panic(message &string, debug_assertions bool, caller Location, mut logger Logger) {
 if debug_assertions { panic(*message) }
 trace := logger.capture_backtrace()
 full := '${*message}\n${trace}'
 log_error_with_caller(caller,&full,Level.error,mut logger)
}
pub fn log_error_with_caller(caller Location, message &string, level Level, mut logger Logger) {
 file := if caller.windows { caller.file.replace('\\','/') } else { caller.file.clone() }
 mut target := ''
 mut module_path := ?string(none)
 if marker := file.index('crates/') {
  relative := file[marker+7..]
  module_path = 'crates/${relative}'
  if division := relative.index('/src/') {
   krate := relative[..division]
   module_name := relative[division+5..]
   mut end := module_name.len
   for end >= 3 && module_name[..end].ends_with('.rs') { end -= 3 }
   tail := module_name[..end].replace('/','::')
   target = if module_name.starts_with(krate) { tail.clone() } else { '${krate}::${tail}' }
  }
 }
 logger.log(LogRecord{target:target,module_path:module_path,message:message.clone(),file:caller.file.clone(),line:caller.line,level:level})
}

pub struct PollContext { pub: wake_token u64 }
pub struct PollResult[T] implements Owned {
pub:
 ready bool
 result ResultValue[T]
}
pub struct PollOption[T] implements Owned {
pub:
 ready bool
 value ?T
}
pub struct LogErrorFuture[F,T] implements Owned, Drop {
 level Level
 backtrace bool
mut:
 inner []F
 caller Location
 released bool
}
pub fn future_log_err[T,F](future F, caller Location) LogErrorFuture[F,T] {
 return LogErrorFuture[F,T]{inner:[future],caller:caller,level:.error}
}
pub fn log_tracked_err[T,F](future F, caller Location) LogErrorFuture[F,T] {
 return future_log_err[T,F](future,caller)
}
pub fn future_warn_on_err[T,F](future F, caller Location) LogErrorFuture[F,T] {
 return LogErrorFuture[F,T]{inner:[future],caller:caller,level:.warn}
}
pub fn (mut future LogErrorFuture[F,T]) drop() {
 if future.released { return }
 future.released=true
 for future.inner.len > 0 { drop_owned(future.inner.pop()) }
 unsafe { future.inner.free(); future.caller.file.free() }
}
pub fn (mut future LogErrorFuture[F,T]) poll(mut cx PollContext, mut logger Logger) PollOption[T] {
 output := future.inner[0].poll(mut cx)
 if !output.ready { return PollOption[T]{} }
 location := Location{file:future.caller.file.clone(),line:future.caller.line,windows:future.caller.windows}
 value := if future.backtrace { log_err_with_backtrace(output.result,location,mut logger) } else { log_with_level(output.result,future.level,location,mut logger) }
 return PollOption[T]{ready:true,value:value}
}
pub struct LogErrorWithBacktraceFuture[F,T] implements Owned, Drop {
mut:
 inner LogErrorFuture[F,T]
}
pub fn future_log_err_with_backtrace[T,F](future F, caller Location) LogErrorWithBacktraceFuture[F,T] {
 return LogErrorWithBacktraceFuture[F,T]{inner:LogErrorFuture[F,T]{inner:[future],caller:caller,level:.error,backtrace:true}}
}
pub fn log_tracked_err_with_backtrace[T,F](future F, caller Location) LogErrorWithBacktraceFuture[F,T] {
 return future_log_err_with_backtrace[T,F](future,caller)
}
pub fn (mut future LogErrorWithBacktraceFuture[F,T]) drop() { future.inner.drop() }
pub fn (mut future LogErrorWithBacktraceFuture[F,T]) poll(mut cx PollContext, mut logger Logger) PollOption[T] { return future.inner.poll(mut cx,mut logger) }
pub struct UnwrapFuture[F,T] implements Owned, Drop {
mut:
 inner []F
 released bool
}
pub fn unwrap[T,F](future F) UnwrapFuture[F,T] { return UnwrapFuture[F,T]{inner:[future]} }
pub fn (mut future UnwrapFuture[F,T]) drop() {
 if future.released { return }
 future.released=true
 for future.inner.len > 0 { drop_owned(future.inner.pop()) }
 unsafe { future.inner.free() }
}
pub fn (mut future UnwrapFuture[F,T]) poll(mut cx PollContext) PollOption[T] {
 output := future.inner[0].poll(mut cx)
 if !output.ready { return PollOption[T]{} }
 if diagnostic := output.result.diagnostic { panic('called Result::unwrap() on an Err value: ${diagnostic.debug}') }
 return PollOption[T]{ready:true,value:output.result.value}
}
