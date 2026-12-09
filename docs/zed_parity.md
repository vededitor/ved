# Pixel parity with Zed

The desktop editor aims to draw the same pixels as the latest stable Zed
(1.31.0) with default settings, the One Light theme, and the same project and
window size.

## Capturing both editors

```sh
bash scripts/capture_zed_parity.sh build/macos-reference/Zed.app build/zed-editor
```

The script opens `build/macos-reference/fixture` in both editors at 1000×700
points and writes `build/zed-parity/zed.png` and `zed-v.png` at the display's
backing scale. Each process loads [`metalgrab.m`](../scripts/parity/metalgrab.m)
with `DYLD_INSERT_LIBRARIES` and copies its own Metal drawable, so no
screen-recording permission is needed. The official app is copied and signed ad
hoc without the hardened runtime, which otherwise rejects the injected library.

Zed runs with a separate user data directory. Its settings are the defaults,
except for disabled updates and telemetry, a steady cursor, trusted worktrees,
and no automatic HTML extension. The fixture is copied outside any Git
repository, so Zed's title bar shows no branch.

zed.v's captured drawable matches `zed-editor --render out.png --render-scale 2`
exactly, apart from the caret's blink phase. The comparison therefore measures
layout and drawing, not presentation.

## Measured differences

These measurements in points come from the first capture with Zed 1.31.0:

| Area | Zed 1.31.0 | zed.v |
| --- | --- | --- |
| Title bar | Drawn by Zed: 0–34, `#dcdcdd`, 1pt border, project name, Sign In | Native macOS title bar |
| Tab bar | 35–66, `#ebebec`, navigation buttons, close button on hover | 0–37, close buttons on every tab |
| Toolbar | 67–111 with breadcrumbs and editor buttons | None |
| First buffer line | 112, 24pt rows | 48 |
| Gutter | Line numbers end near 58, text at 91 | Line numbers end near 47, text at 64 |
| Status bar | 669 border, 670–700, icon buttons, `1:1`, language | 673 border, 674–700, encoding, `Ln 1, Col 1`, line ending |
| Project panel | From 35, root folder row, 26pt rows, indent guides | Header row, 24pt rows |
| Opening a folder and a file | One tab | An extra Untitled tab |
| Markdown | Highlighted | Plain |
