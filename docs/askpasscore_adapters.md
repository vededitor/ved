# Askpass core (#543)

The V translation owns prompt senders, cancellation signals, response values,
session state, proxy tasks and socket/tempdir leases. Shared flags and encrypted
credential handles use `sync.arc`. Dropping a password request notifies the UI;
dropping an unanswered sender resolves the request as cancelled. The session
run future is a pollable state machine: opening a prompt wins a simultaneous
timeout and disables subsequent timeout checks. The one-run restriction remains.

Unix askpass and GPG wrapper generation is implemented. The signing wrapper
retains all three signing attempts, buffered input/output, cleanup traps and
passphrase fd 3. Windows uses the executable directly, stores the last encrypted
credential and communicates the socket separately. ProgramConfig is the
host-owned singleton replacing Rust's static OnceLock; the host must reuse it.

`PasswordUi`, `PromptScheduler`, `ProxyHost`, `ClientIo`, and the typed socket,
temporary-directory/task interfaces are explicit missing sibling integrations.
They must provide foreground scheduling, nonblocking I/O readiness, and a
cancel-and-join task lease. `ProxyWorker.poll` implements the source's serial
accept/read/prompt/write state machine. A cancelled prompt retains its stream
until task destruction. These interfaces do not claim a connected GPUI UI or
socket service. Native I/O errors propagate to the host entry point, which must
print the context and exit 1 as the Rust CLI does.

`Credential` is the missing encrypted_password implementation. It must decrypt
only through its explicit method. The port never substitutes plaintext storage;
the temporary decrypted byte owner zeroes its buffer on destruction.

`new_delegate` uses the same cancellation-capable UI boundary as
`new_with_cancellation`; legacy hosts may ignore the cancellation argument.
All source production functions and exact comments are inventoried in the
adjacent translation manifest, with adapted comments beside the V operations.

PasswordReply represents Option<EncryptedPassword> as a status and an owned
one-element slot. Consumers pop the slot to transfer the password. This avoids
an observed current-V double cleanup when moving an owned aggregate out of an
optional field; the sanitizer suite reproduces the corresponding positive path.
The Windows get_password accessor uses the same representation.
