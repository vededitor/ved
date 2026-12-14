# Editor ownership boundaries

These fixtures check the real `editorui.new_editor` constructor, which consumes
one document and one native window by value. The positive control borrows the
owners before that transfer and reads them through the resulting editor. The
two rejection fixtures then attempt to use an original, moved owner.

Run `bash scripts/test_editor_app_ownership.sh` after updating the managed
compiler with `bash scripts/update_v.sh`. `V_COMPILER` can select the latest
unmodified compiler explicitly.

Every fixture is checked with `-ownership -check`; none is executed. An accepted
rejection fixture fails the gate. A rejection counts only when every compiler
error identifies the exact copied fixture, marked line, and intended
`use of moved value` diagnostic. Dependency errors, parser failures, compiler
crashes, and timeouts cannot satisfy a rejection.

Logs, fixture copies, compiler version/revision, source hashes, and the result
receipt are written under `build/editor-app-ownership/`. Runtime editing and
native resource behavior are covered separately by `test_editor_app.sh` and
`test_editor_platform.sh`.
