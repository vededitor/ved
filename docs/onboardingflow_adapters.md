# onboardingflow integration and ownership

This port preserves initialization actions, workspace reuse and welcome replacement, first-open recording, featured-agent telemetry, font/settings observer requests, focus and rendering, sign-in error notification, import confirmation and results, global import state, and persistence query/migration text. It imports the translated `onboardingbasics` render model.

`AppBackend`, `ImportBackend` and `Database` are typed placeholders for missing application, native prompt/authentication/filesystem, and database services. The host schedules the original asynchronous tasks around these calls. The settings-import implementation retains weak workspace ownership while loading, confirming and importing; it upgrades only when delivering results, so a closed workspace cannot receive a toast or success-state mutation. `OpenedOnboarding` transfers ownership of the new workspace and page to its caller. Splits clone shared user-store and weak workspace handles while creating their own focus and subscription.

Both original strict SQL migrations and exact bound query parameter order are preserved. Host persistence executes migrations with its existing workspace database and supports cascade deletion. Render descriptions keep the header and body on the same 780px content column and expose native focus/scroll bindings.
