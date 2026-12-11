## Install

Pick the asset for your platform. `SHA256SUMS.txt` lists every download's checksum.

### macOS

| Asset | Machine |
| --- | --- |
| `zed-v_<version>_macos_arm64.dmg` | Apple Silicon |
| `zed-v_<version>_macos_x86_64.dmg` | Intel |

Open the DMG and drag **Zed V** into Applications. The DMG is not notarized until
Apple Developer signing secrets are configured, so the first launch needs
right-click -> Open, or:

```sh
xattr -dr com.apple.quarantine "/Applications/Zed V.app"
```

A `.zip` of the same app is attached if you prefer it.

### Linux

The editor needs X11 or XWayland, OpenGL/EGL, Cairo, Pango and fonts. The deb
and rpm packages declare those dependencies; the AppImage and tarball use the
libraries already installed on the system.

| Format | Install |
| --- | --- |
| Debian/Ubuntu `.deb` | `sudo apt install ./zed-v_<version>_linux_amd64.deb` |
| Fedora/RHEL `.rpm` | `sudo dnf install ./zed-v-<version>.rpm` |
| Any distro `.AppImage` | `chmod +x zed-v_<version>_linux_amd64.AppImage && ./zed-v_<version>_linux_amd64.AppImage` |
| Portable `.tar.gz` | `mkdir -p ~/.local && tar -xzf zed-v_<version>_linux_amd64.tar.gz -C ~/.local` |

Use the `arm64` assets on 64-bit ARM machines. The tarball installs
`~/.local/usr/bin/zed-editor`.

### Windows

| Asset | Install |
| --- | --- |
| `zed-v_<version>_windows_amd64.zip` | Extract anywhere and run `zed-editor.exe` |
| `zed-v_<version>_windows_amd64.msi` | Double-click, or `msiexec /i zed-v_<version>_windows_amd64.msi` |

The MSI installs into `Program Files\Zed V` and adds a Start menu shortcut.
Windows 10 or later, x64.

### Verify a download

```sh
sha256sum -c SHA256SUMS.txt   # or: shasum -a 256 -c SHA256SUMS.txt
```

Start the editor with `zed-editor`, or from the application menu.
