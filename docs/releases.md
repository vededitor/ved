# Release packages

`.github/workflows/release.yml` builds installable Zed V packages and publishes
them on the GitHub Releases page.

## Supported targets

| Platform | Runners | Assets |
| --- | --- | --- |
| Linux amd64 | `ubuntu-24.04` | `.deb`, `.rpm`, `.AppImage`, `.tar.gz` |
| Linux arm64 | `ubuntu-24.04-arm` | `.deb`, `.rpm`, `.AppImage`, `.tar.gz` |
| macOS arm64 | `macos-15` | `.dmg`, `.zip` |
| macOS x86_64 | `macos-15-intel` | `.dmg`, `.zip` |
| Windows amd64 | `windows-latest` | `.zip`, `.msi` |

Every package installs the same `zed-editor` binary. The Linux packages also
install a desktop entry and icon; the macOS package is a `Zed V.app` bundle;
the MSI installs to `Program Files\Zed V` with a Start menu shortcut.

## Cutting a release

1. Make sure `v.mod` carries the version you are about to ship.
2. Push a tag:

   ```sh
   git tag v0.119.0
   git push origin v0.119.0
   ```

3. The workflow builds all four targets, attaches the packages and
   `SHA256SUMS.txt` to a new GitHub Release, and appends
   `packaging/INSTALL.md` to the generated release notes.

The version is taken from the tag (`v` prefix stripped). Pushing an existing tag
again rebuilds and uploads with `--clobber`.

## Dry runs

Run the workflow manually (`workflow_dispatch`) to build the packages without
publishing a release. Pass a `version` input to override the one in `v.mod`.
The packages stay available as workflow artifacts. Pull requests that touch the
packaging files also build every target, without publishing anything.

## Signing (optional)

The macOS DMG is unsigned by default. Configure these repository secrets to
sign with a Developer ID certificate and notarize the DMG:

| Secret | Meaning |
| --- | --- |
| `MACOS_CERTIFICATE` | base64-encoded Developer ID `.p12` |
| `MACOS_CERTIFICATE_PASSWORD` | password of the `.p12` |
| `MACOS_KEYCHAIN_PASSWORD` | temporary keychain password |
| `MACOS_SIGNING_IDENTITY` | e.g. `Developer ID Application: Name (TEAMID)` |
| `APPLE_ID` | Apple ID used for notarization |
| `APPLE_TEAM_ID` | Apple Developer team ID |
| `APPLE_APP_PASSWORD` | app-specific password for notarization |

Without them the DMG is still built and the release notes explain the
right-click -> Open workaround. The zip is signed when signing is enabled, but
only the DMG is notarized.

## Notes

- Builds are not bit-for-bit reproducible: `scripts/update_v.sh` and
  `scripts/install_ui.sh` follow the upstream V and V UI default branches at
  build time. The build logs record both revisions.
- `scripts/package_linux.sh` and `scripts/package_macos.sh` can be run locally
  after `make`.
