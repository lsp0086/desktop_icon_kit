// desktop_icon_kit / gen_icons — launcher icons for Flutter desktop apps,
// pure Dart with zero dependencies.
//
// Reads 9 square PNG sizes (app_icon_16 … app_icon_1024) either rendered on
// the fly from an SVG via python cairosvg (--svg) or supplied pre-rendered
// (--src), then assembles:
//   1. macOS  AppIcon.appiconset (7 PNGs + Contents.json; Xcode compiles
//      .icns at build time);
//   2. Windows multi-size .ico (16/24/32/48/64/128/256, all PNG entries,
//      natively supported since Windows Vista);
//   3. master PNG written back to assets/icon/app_icon.png (1024) — the
//      input for the Linux embed step (embed_linux_icon).
//
// Usage (from the Flutter project root):
//   gen_icons --svg assets/icon/app_icon.svg
//   gen_icons --src path/to/pre_rendered_sizes [--root /path/to/project]
//
// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The 7 pixel sizes of the macOS app icon set (Xcode maps them via
/// Contents.json).
const _macSet = <int>[16, 32, 64, 128, 256, 512, 1024];

/// Sizes embedded into the Windows .ico, ascending (256 is encoded as 0 in
/// the directory entry).
const _icoSizes = <int>[16, 24, 32, 48, 64, 128, 256];

/// All required input sizes (mac ∪ ico).
const _allSizes = <int>[16, 24, 32, 48, 64, 128, 256, 512, 1024];

/// Contents.json rows as (logical size, scale, pixel file), in the same
/// order and field layout as the historical flutter_launcher_icons output.
const _macImages = <(int, String, int)>[
  (16, '1x', 16),
  (16, '2x', 32),
  (32, '1x', 32),
  (32, '2x', 64),
  (128, '1x', 128),
  (128, '2x', 256),
  (256, '1x', 256),
  (256, '2x', 512),
  (512, '1x', 512),
  (512, '2x', 1024),
];

Never _fail(String msg) {
  stderr.writeln('✗ $msg');
  exit(1);
}

/// Validates the PNG signature and the IHDR width/height, so a mislabeled or
/// wrongly-sized render can never slip into the icon sets.
void _validatePng(List<int> b, int size, String path) {
  const sig = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (b.length < 24) _fail('$path is not a valid PNG (too short)');
  for (var i = 0; i < 8; i++) {
    if (b[i] != sig[i]) _fail('$path is not a valid PNG (bad signature)');
  }
  final w = (b[16] << 24) | (b[17] << 16) | (b[18] << 8) | b[19];
  final h = (b[20] << 24) | (b[21] << 16) | (b[22] << 8) | b[23];
  if (w != size || h != size) {
    _fail('$path is ${w}x$h, expected ${size}x$size (wrong render size)');
  }
}

/// Contents.json with the same indentation and field order as the historical
/// artifacts (Xcode does not care about formatting, stable diffs do).
String _contentsJson() {
  final images = <Map<String, String>>[
    for (final (logical, scale, px) in _macImages)
      {
        'size': '${logical}x$logical',
        'idiom': 'mac',
        'filename': 'app_icon_$px.png',
        'scale': scale,
      },
  ];
  return const JsonEncoder.withIndent('    ').convert({
    'info': {'version': 1, 'author': 'xcode'},
    'images': images,
  });
}

/// Assembles the ICO: ICONDIR + ICONDIRENTRY×N (little endian) + the PNG
/// blobs embedded verbatim.
List<int> _buildIco(Map<int, List<int>> blobs) {
  final sizes = blobs.keys.toList()..sort();
  final out = BytesBuilder();

  void u16(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(int v) => out.add([
        v & 0xFF,
        (v >> 8) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 24) & 0xFF,
      ]);

  // ICONDIR: reserved 0, type 1 (icon), entry count.
  u16(0);
  u16(1);
  u16(sizes.length);
  var offset = 6 + 16 * sizes.length;
  for (final s in sizes) {
    // 256 is encoded as 0 in ICONDIRENTRY; palette count 0, reserved 0.
    final side = s >= 256 ? 0 : s;
    out.add([side, side, 0, 0]);
    u16(1); // planes
    u16(32); // bitCount
    u32(blobs[s]!.length);
    u32(offset);
    offset += blobs[s]!.length;
  }
  for (final s in sizes) {
    out.add(blobs[s]!);
  }
  return out.takeBytes();
}

/// Renders all 9 sizes from [svgPath] into a fresh temp directory via python
/// cairosvg. Tries `python3`, then `python3.10`. Returns the directory path.
Future<String> _renderSvgSizes(String svgPath) async {
  final tmp = Directory.systemTemp.createTempSync('desktop_icon_kit_');
  const script = 'import sys, cairosvg\n'
      'svg, outdir = sys.argv[1], sys.argv[2]\n'
      'for s in (16, 24, 32, 48, 64, 128, 256, 512, 1024):\n'
      '    cairosvg.svg2png(url=svg, write_to=f"{outdir}/app_icon_{s}.png",'
      ' output_width=s, output_height=s)\n';
  String? stderrTail;
  for (final py in const ['python3', 'python3.10']) {
    final res = await Process.run(py, ['-c', script, svgPath, tmp.path]);
    if (res.exitCode == 0) return tmp.path;
    final err = res.stderr.toString().trim();
    if (err.isNotEmpty) stderrTail = err.split('\n').last;
  }
  stderr.writeln('✗ SVG rendering failed (last error: $stderrTail)');
  stderr.writeln(
      '  Prerequisite: python3 + `pip install cairosvg` (needs the cairo library).');
  stderr.writeln(
      '  Alternative: render the 9 sizes yourself (16/24/32/48/64/128/256/512/1024,');
  stderr.writeln(
      '  files named app_icon_<size>.png) and pass --src <dir> to skip rendering.');
  exit(1);
}

String _rel(String path, String root) =>
    path.startsWith('$root/') ? path.substring(root.length + 1) : path;

Future<void> main(List<String> args) async {
  var root = Directory.current.path;
  String? svg;
  String? src;
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--root' && i + 1 < args.length) {
      root = args[++i];
    } else if (a == '--svg' && i + 1 < args.length) {
      svg = args[++i];
    } else if (a == '--src' && i + 1 < args.length) {
      src = args[++i];
    }
  }
  root = Directory(root).absolute.path;
  if (svg != null && src != null) {
    _fail('Use either --svg or --src, not both.');
  }
  String srcDir;
  var renderedHere = false;
  if (svg != null) {
    if (!File(svg).existsSync()) _fail('SVG not found: $svg');
    srcDir = await _renderSvgSizes(svg);
    renderedHere = true;
    print('✓ Rendered ${_allSizes.length} sizes with cairosvg -> $srcDir');
  } else if (src != null) {
    srcDir = src;
  } else {
    _fail('Nothing to assemble: pass --svg <file> (render with cairosvg) '
        'or --src <dir> (pre-rendered app_icon_<size>.png files).');
  }

  // Load and validate every required size.
  final pngs = <int, List<int>>{};
  for (final s in _allSizes) {
    final f = File('$srcDir/app_icon_$s.png');
    if (!f.existsSync()) {
      _fail('Missing ${f.path} — sizes required: ${_allSizes.join('/')}');
    }
    final b = f.readAsBytesSync();
    _validatePng(b, s, f.path);
    pngs[s] = b;
  }
  if (renderedHere) {
    Directory(srcDir).deleteSync(recursive: true);
  }

  // 1) macOS app icon set: 7 PNGs + Contents.json.
  final macDir = '$root/macos/Runner/Assets.xcassets/AppIcon.appiconset';
  Directory(macDir).createSync(recursive: true);
  for (final s in _macSet) {
    File('$macDir/app_icon_$s.png').writeAsBytesSync(pngs[s]!);
  }
  final contentsPath = '$macDir/Contents.json';
  File(contentsPath).writeAsStringSync(_contentsJson());

  // 2) Windows multi-size ICO (all PNG entries, Vista+). Only the ICO target
  //    sizes: 512/1024 are macOS-only and would just bloat the file.
  final icoBlobs = <int, List<int>>{
    for (final s in _icoSizes) s: pngs[s]!,
  };
  final icoPath = '$root/windows/runner/resources/app_icon.ico';
  File(icoPath)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(_buildIco(icoBlobs));

  // 3) Master PNG write-back (1024) — the Linux embed step reads it.
  final masterPath = '$root/assets/icon/app_icon.png';
  File(masterPath)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(pngs[1024]!);

  final icoBytes = File(icoPath).lengthSync();
  print('✓ macOS   ${_rel(macDir, root)} (7 PNGs + Contents.json)');
  print('✓ Windows ${_rel(icoPath, root)} '
      '(${_icoSizes.join('/')} sizes, $icoBytes bytes)');
  print('✓ Master  ${_rel(masterPath, root)} written back (1024)');
}
