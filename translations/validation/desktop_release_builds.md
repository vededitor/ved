# Desktop release build validation

The editor builds used unmodified V 0.5.3 at
`7b95fa1953f4fb9b75aab4d63ae6f4bc8825e024` with the managed compiler's
`-prod -d ownership -prealloc -parallel-cc` configuration. All editor targets
used `-ownership` and V UI `924c23da38834a944132fadf5ccad148161fa190`.
The test version `v1.2.3` was supplied through `ZED_EDITOR_VERSION` locally.

| Target | Checks completed |
| --- | --- |
| macOS ARM64 | Built with Clang, checked version, rendered a PNG from the staged executable, and inspected the tarball. A mismatched version failed packaging. |
| Linux ARM64 | Generated the Linux C project with V, compiled it with Clang in a Linux VM, checked version, rendered a PNG and created the tarball. The GitHub job targets x86-64. |
| Windows x86-64 | Cross-compiled and linked the GUI executable with MinGW. Native bootstrap, DLL packaging and runtime checks require a Windows runner. |

Actionlint and ShellCheck passed. A local test used a stand-in for the GitHub
CLI to check the release arguments and SHA-256 manifest. Omitting an archive
stopped the script before publication. No tag or release was created.
