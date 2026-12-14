module activetoolchain

// Original source comments preserved for audit; inline implementation comments
// explain the equivalent ownership and UI2 contracts.
// Since we don't have a selected toolchain, pick one for user here.
// Ignore global toolchains when making a default choice. They're unlikely to be the right choice.
// The toolchain selector only appears when the active buffer has a
// language with toolchain support.
