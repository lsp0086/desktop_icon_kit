# desktop_icon_kit

Launcher icons for **Flutter desktop apps** (macOS / Windows / Linux) from a
single SVG — **zero Dart dependencies**.

A drop-in replacement for the stale `flutter_launcher_icons` for desktop
targets, with two things the old library never did right:

- **Windows**: a real multi-size `.ico` (16/24/32/48/64/128/256, PNG entries,
  natively supported since Windows Vista) instead of a single-size 256 icon;
- **Linux**: automatic embedding of the icon into the executable as a C array
  plus idempotent wiring of `gtk_window_set_icon` — the step
  `flutter_launcher_icons` never supported at all.

Small icons are rendered **directly from the SVG at each target size**
(vector-sharp), not downscaled from one big bitmap.

## Install

```bash
dart pub global activate desktop_icon_kit
```

Prerequisite for the SVG render step only: `python3` with
[`cairosvg`](https://pypi.org/project/cairosvg/) (`pip install cairosvg`; the
`cairo` library itself is required — on macOS `brew install cairo`, on
Debian/Ubuntu `apt install libcairo2`). No python? Skip rendering entirely
with `--src`, see below.

## Usage

Design one icon as a square SVG, then:

```bash
# 1. Design the icon once: assets/icon/app_icon.svg (square viewBox)

# 2. macOS + Windows (appiconset, multi-size .ico, 1024 master PNG)
gen_icons --svg assets/icon/app_icon.svg

# 3. Linux (embed + wire, idempotent — safe to re-run after any icon change)
embed_linux_icon
```

Both commands must run from your Flutter project root (or pass `--root <dir>`).
That's the whole pipeline: `Xcode` compiles the app icon set into `AppIcon.icns`
at build time, Windows picks the exact `.ico` size it needs, and Linux gets the
icon baked into the binary (no runtime path guessing, no GResource toolchain,
~+100KB executable).

### Options

| Command           | Flag           | Meaning                                                                 |
| ----------------- | -------------- | ----------------------------------------------------------------------- |
| `gen_icons`       | `--svg <path>` | Render 9 sizes (16→1024) from the SVG with python cairosvg, then assemble. |
| `gen_icons`       | `--src <dir>`  | Skip rendering: read `app_icon_<size>.png` files (16/24/32/48/64/128/256/512/1024) from an existing directory. |
| `gen_icons`       | `--root <dir>` | Target project root (default: current directory).                       |
| `embed_linux_icon`| `--root <dir>` | Target project root (default: current directory).                       |
| `embed_linux_icon`| `--icon <path>`| Master PNG to embed (default: `assets/icon/app_icon.png`).              |

### Outputs

| File                                                        | Written by       |
| ----------------------------------------------------------- | ---------------- |
| `macos/Runner/Assets.xcassets/AppIcon.appiconset/*`          | `gen_icons`      |
| `windows/runner/resources/app_icon.ico` (7 sizes, PNG entries) | `gen_icons`    |
| `assets/icon/app_icon.png` (1024 master)                     | `gen_icons`      |
| `linux/runner/resources/app_icon.h` (C array)                | `embed_linux_icon` |
| `linux/runner/my_application.cc` (idempotent `[app-icon:*]` block) | `embed_linux_icon` |

## No python? Use `--src`

Render the sizes any way you like (Figma, Illustrator, ImageMagick, …), name
them `app_icon_16.png` … `app_icon_1024.png`, and run:

```bash
gen_icons --src path/to/rendered_sizes
```

The remaining pipeline is 100% pure Dart.

## Copy into a project instead

The two `bin/*.dart` scripts are self-contained and can also be copied into any
project's `tool/` directory and run with `dart run tool/gen_icons.dart …` —
no pub dependency required. Both resolve the target project from the current
working directory (`--root` overrides).

## 中文速览

1. `dart pub global activate desktop_icon_kit`
2. 画一张方形 SVG 放到项目 `assets/icon/app_icon.svg`;
3. 项目根目录执行 `gen_icons --svg assets/icon/app_icon.svg`(需要
   `python3` + `pip install cairosvg`;没有 python 就自己导出 9 个尺寸的
   `app_icon_<size>.png`,用 `--src <目录>` 代替);
4. 再执行 `embed_linux_icon` 完成 Linux 内嵌接线(幂等,可重复跑)。

- 产物:macOS `AppIcon.appiconset`(Xcode 构建时编译 `.icns`)、Windows
  多尺寸 `.ico`(16–256,Vista+ 原生支持)、Linux C 数组内嵌(免运行时路径、
  免 glib 工具链,可执行文件约 +100KB)。
- 整条流水线零 Dart 第三方依赖;两个脚本也可以直接复制到新项目的 `tool/`
  里离线使用。

## License

MIT
