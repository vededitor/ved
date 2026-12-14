module acppatch

// Original production comment inventory.
// File operations, including binary and rename-only changes, come from ACP's
// structured changes. They do not need to be inferred from Git's preamble.
// diffy understands escaped quotes, backslashes and whitespace, but not Git's
// octal byte escapes or \a, \b, \f and \v. Normalize only filename headers.
// diffy adds usize coordinates while checking hunk ordering. Bound them before
// parsing so an untrusted header cannot overflow there, even in a debug build.
