// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

// A one-shot lazy task owns its captures until completion or cancellation.
// Native async bindings implement FutureBody to drive their underlying future
// to completion. The standalone wait entry point is blocking; background work
// is dispatched to a V worker, while the application may schedule local waits
// through its native event-loop integration.
pub interface FutureBody[T] {
mut:
	run(mut cx AsyncApp) !T
}

pub struct Future[T] implements Owned, Drop {
mut:
	jobs []FutureBody[T]
}

pub fn future[J, T](job J) Future[T] { return Future[T]{ jobs: [FutureBody[T](job)] } }

pub fn (value Future[T]) wait(mut cx AsyncApp) !T {
	mut task := value
	defer { task.drop() }
	if task.jobs.len != 1 { return error('future already completed or cancelled') }
	result := task.jobs[0].run(mut cx)!
	mut completed := [result]
	output := completed.pop()
	completed = []T{}
	return output
}

@[markused]
pub fn (mut value Future[T]) drop() { value.jobs = []FutureBody[T]{} }

struct ReadyFuture[T] implements Owned {
mut:
	values []T
}

fn (mut task ReadyFuture[T]) run(mut _ AsyncApp) !T {
	if task.values.len == 0 { return error('ready future already completed') }
	return task.values.pop()
}

pub fn ready_future[T](value T) Future[T] {
	return future[ReadyFuture[T], T](ReadyFuture[T]{ values: [value] })
}

struct FailedFuture[T] implements Owned {
mut:
	errors []IError
}

fn (mut task FailedFuture[T]) run(mut _ AsyncApp) !T {
	if task.errors.len == 0 { return error('failed future already completed') }
	return task.errors.pop()
}

pub fn failed_future[T](err IError) Future[T] {
	return future[FailedFuture[T], T](FailedFuture[T]{ errors: [err] })
}

fn background_wait[T](value Future[T], context AsyncApp) !T {
	mut cx := context
	defer { cx.drop() }
	return value.wait(mut cx)
}

fn await_background[T](value Future[T], cx &AsyncApp) !T {
	worker := spawn background_wait[T](value, cx.clone())
	return worker.wait()
}

pub struct App implements Owned {
pub mut:
	native NativeResource
}

pub struct AppContext implements Owned {
pub:
	native NativeResource
}

pub struct AsyncApp implements Owned, IClone, Drop {
	owner Shared[AppContext]
}

pub fn async_app(native NativeResource) AsyncApp {
	return AsyncApp{ owner: shared(AppContext{ native: native }) }
}

pub fn (cx &AsyncApp) clone() AsyncApp { return AsyncApp{ owner: cx.owner.clone() } }

@[markused]
pub fn (mut cx AsyncApp) drop() { cx.owner.drop() }

pub fn (cx &'a AsyncApp) context['a]() &'a AppContext { return cx.owner.get() }

pub struct Unit implements Copy {}

pub struct HttpClient implements Owned {
pub:
	native NativeResource
}

pub struct BackgroundExecutor implements Owned, Drop {
pub mut:
	native NativeResource
}

@[markused]
pub fn (mut executor BackgroundExecutor) drop() { executor.native.drop() }

pub struct Toolchain implements Owned, IClone {
pub:
	name    string
	path    string
	payload string
}

pub struct InstalledPackage implements Owned, IClone {
pub:
	path    string
	version string
}

pub struct ServerVersion implements Owned, Drop {
pub mut:
	native  NativeResource
	payload string
}

@[markused]
pub fn (mut version ServerVersion) drop() {
	version.native.drop()
	version.payload = ''
}

pub struct LanguageServerBinary implements Owned, IClone {
pub:
	path      string
	arguments []string
	env       OptionalValue[map[string]string]
}

pub struct LanguageServerBinaryOptions implements Copy {
pub:
	allow_path_lookup     bool
	allow_binary_download bool
	pre_release           bool
}

pub struct CachedBinary implements Owned, IClone {
pub:
	pre_release bool
	binary      LanguageServerBinary
}

pub struct BinaryCache implements Owned {
pub:
	value OptionalValue[CachedBinary]
}

pub enum BinaryStatusKind {
	checking_for_update
	downloading
	none
	failed
}

pub struct BinaryStatus implements Owned, IClone {
pub:
	kind          BinaryStatusKind
	error_message string
}

pub struct BinaryResult implements Owned, Drop {
mut:
	values []LanguageServerBinary
	errors []IError
}

pub fn binary_success(value LanguageServerBinary) BinaryResult {
	return BinaryResult{ values: [value] }
}

pub fn binary_failure(err IError) BinaryResult { return BinaryResult{ errors: [err] } }

pub fn (value &BinaryResult) is_ok() bool { return value.values.len == 1 }

pub fn (value &'a BinaryResult) get['a]() ?&'a LanguageServerBinary {
	if value.values.len == 0 { return none }
	return &value.values[0]
}

pub fn (value &'a BinaryResult) error_message['a]() ?string {
	if value.errors.len == 0 { return none }
	return value.errors[0].msg().clone()
}

pub fn (value BinaryResult) take() !LanguageServerBinary {
	mut result := value
	defer { result.drop() }
	if result.errors.len > 0 { return result.errors.pop() }
	if result.values.len == 0 { return error('binary result already consumed') }
	return result.values.pop()
}

@[markused]
pub fn (mut value BinaryResult) drop() {
	value.values = []LanguageServerBinary{}
	value.errors = []IError{}
}

pub struct LanguageServerBinaryLocations implements Owned, Drop {
pub mut:
	binary   BinaryResult
	download OptionalValue[Future[LanguageServerBinary]]
}

@[markused]
pub fn (mut value LanguageServerBinaryLocations) drop() {
	value.binary.drop()
	value.download.drop()
}

// JSON is an owned serialized serde_json::Value contract. Native adapters
// provide parsing/schema integration; the source default object is exactly {}.
pub struct JsonValue implements Owned, IClone {
pub:
	json string
}

pub struct Diagnostic implements Owned, IClone {
pub:
	message string
	payload string
}

pub struct PublishDiagnosticsParams implements Owned, IClone {
pub mut:
	diagnostics []Diagnostic
	payload     string
}

pub struct InitializeParams implements Owned, IClone {
pub:
	payload string
}

pub struct MessageActionItem implements Owned, IClone {
pub:
	title string
}

pub struct PromptResponseContext implements Owned, IClone {
pub:
	message         string
	selected_action MessageActionItem
}

pub struct TaskTemplate implements Owned, IClone {
pub:
	payload string
}

pub struct ShowLocations implements Copy {}

pub struct ScheduleTask implements Owned, IClone {
pub:
	task TaskTemplate
}

pub type ClientCommand = ShowLocations | ScheduleTask

pub enum PathStyle {
	posix
	windows
}

pub struct BufferHandle implements Owned {
pub:
	native NativeResource
}

pub struct Anchor implements Copy {
pub:
	value u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct Location implements Owned, IClone {
pub:
	buffer Shared[BufferHandle]
	range  AnchorRange
}
