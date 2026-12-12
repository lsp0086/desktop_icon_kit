# Changelog

## 1.0.0 (2026-12-12)

- Initial release.
- `gen_icons`: renders 9 sizes from a single SVG via python `cairosvg`
  (`--svg`), or accepts pre-rendered PNGs (`--src`); assembles the macOS
  `AppIcon.appiconset` (7 PNGs + `Contents.json`) and a multi-size Windows
  `.ico` (16-256, PNG entries, Vista+), and writes back the 1024 master PNG.
- `embed_linux_icon`: embeds the master PNG into the Linux executable as a C
  array and idempotently wires `gtk_window_set_icon` into
  `linux/runner/my_application.cc`.
- Zero Dart dependencies (the SVG render step uses python + cairosvg; you can
  skip it entirely with `--src`).
