// Baut assets/fonts/MintaIcons.otf und lib/theme/minta_icons.dart aus Linien-Symbolen.
//
// Aufruf (nur nötig, wenn Symbole dazukommen):
//   npm i --prefix /tmp/icons canvaskit-wasm opentype.js lucide-static
//   NODE_PATH=/tmp/icons/node_modules node tool/icons/build.js
//
// Quellen: eigene Pfade aus dem Prototyp („own“), sonst Lucide (ISC-Lizenz).
const fs = require('fs');
const path = require('path');
const opentype = require('opentype.js');
const CanvasKitInit = require('canvaskit-wasm');

const STROKE = 1.9;
const EM = 960; // 40 Einheiten je Pixel im 24er-Raster
const root = path.resolve(__dirname, '../..');
const lucide = path.join(path.dirname(require.resolve('lucide-static/package.json')), 'icons');

const own = {
  key: 'M4 15a4 4 0 108 0 4 4 0 10-8 0M11 12l9-9M17 6l2 2M15 8l2 2',
  note: 'M6 3h9l4 4v14H6zM15 3v4h4M9 12h7M9 16h5',
  card: 'M5 5h14a2 2 0 012 2v10a2 2 0 01-2 2H5a2 2 0 01-2-2V7a2 2 0 012-2zM3 10h18M7 15h3',
  document: 'M14 3H7a2 2 0 00-2 2v14a2 2 0 002 2h10a2 2 0 002-2V8l-5-5zM14 3v5h5M9 13h6M9 17h4',
  folder: 'M3 7a2 2 0 012-2h4l2 2h8a2 2 0 012 2v8a2 2 0 01-2 2H5a2 2 0 01-2-2z',
  photo: 'M5 4h14a2 2 0 012 2v12a2 2 0 01-2 2H5a2 2 0 01-2-2V6a2 2 0 012-2zM3 16l5-5 4 4 3-3 6 6M15 9h.01',
  otp: 'M3 12a9 9 0 1018 0 9 9 0 10-18 0M12 7v5l3 2',
  vault: 'M5 4h14a2 2 0 012 2v12a2 2 0 01-2 2H5a2 2 0 01-2-2V6a2 2 0 012-2zM8.5 12a3.5 3.5 0 107 0 3.5 3.5 0 10-7 0M12 4v4.5',
  search: 'M4 11a7 7 0 1014 0 7 7 0 10-14 0M20 20l-3.5-3.5',
  shield: 'M12 3l7 3v5c0 4.5-3 8.3-7 10-4-1.7-7-5.5-7-10V6l7-3z',
  scan: 'M4 8V5a1 1 0 011-1h3M16 4h3a1 1 0 011 1v3M20 16v3a1 1 0 01-1 1h-3M8 20H5a1 1 0 01-1-1v-3M4 12h16',
  capture: 'M4 8V5a1 1 0 011-1h3M16 4h3a1 1 0 011 1v3M20 16v3a1 1 0 01-1 1h-3M8 20H5a1 1 0 01-1-1v-3M8.8 12a3.2 3.2 0 106.4 0 3.2 3.2 0 10-6.4 0',
  stick: 'M7 7h10v10a2 2 0 01-2 2H9a2 2 0 01-2-2V7zM9 3h6v4H9z',
  stickCheck: 'M7 7h10v10a2 2 0 01-2 2H9a2 2 0 01-2-2V7zM9 3h6v4H9zM10 13l1.5 1.5L14.5 11',
  back: 'M15 5l-7 7 7 7',
  lock: 'M7 11h10a2 2 0 012 2v6a2 2 0 01-2 2H7a2 2 0 01-2-2v-6a2 2 0 012-2zM8 11V7a4 4 0 018 0v4',
  unlock: 'M7 11h10a2 2 0 012 2v6a2 2 0 01-2 2H7a2 2 0 01-2-2v-6a2 2 0 012-2zM8 11V7a4 4 0 017.5-2',
  plus: 'M12 5v14M5 12h14',
  close: 'M6 6l12 12M18 6L6 18',
  copy: 'M11 9h7a2 2 0 012 2v7a2 2 0 01-2 2h-7a2 2 0 01-2-2v-7a2 2 0 012-2zM5 15V5a1 1 0 011-1h10',
  eye: 'M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12zM9 12a3 3 0 106 0 3 3 0 10-6 0',
  check: 'M5 12.5l4.5 4.5L19 7.5',
  warning: 'M12 9v4M12 17h.01M10.3 3.9L2 18a2 2 0 001.7 3h16.6a2 2 0 001.7-3L13.7 3.9a2 2 0 00-3.4 0z',
  refresh: 'M20 11a8 8 0 00-14.9-4M4 4v4h4M4 13a8 8 0 0014.9 4M20 20v-4h-4',
};
const fromLucide = {
  eyeOff: 'eye-off', person: 'user', shieldCheck: 'shield-check', password: 'rectangle-ellipsis',
  title: 'type', searchEmpty: 'search-x', storage: 'hard-drive', chevronRight: 'chevron-right',
  checkCircle: 'circle-check', imageOff: 'image-off', idCard: 'id-card', offline: 'wifi-off',
  video: 'file-play', toggle: 'toggle-right', text: 'text-align-start', gauge: 'gauge',
  download: 'download', rotate: 'rotate-cw', remove: 'circle-minus', qr: 'scan-qr-code',
  play: 'play', number: 'hash', cameraOff: 'camera-off', import: 'inbox', chip: 'cpu',
  link: 'link', unlink: 'unlink', share: 'share', file: 'file', info: 'info',
  hourglass: 'hourglass', help: 'circle-question-mark', health: 'heart-pulse',
  maximize: 'maximize', folderOpen: 'folder-open', torch: 'flashlight', torchOff: 'flashlight-off',
  checklist: 'list-checks', expired: 'calendar-x', error: 'circle-x', alert: 'circle-alert',
  eject: 'log-out', edit: 'pencil', trash: 'trash-2', swap: 'arrow-left-right',
  clean: 'brush-cleaning', circle: 'circle', bug: 'bug', sparkles: 'sparkles',
  audio: 'file-music', attach: 'paperclip', authority: 'landmark',
};

const attr = (tag, n) => (tag.match(new RegExp(`\\s${n}="([^"]*)"`)) || [])[1];
const num = (tag, n, d = 0) => (attr(tag, n) === undefined ? d : parseFloat(attr(tag, n)));
const ell = (x, y, a, b) => `M${x - a} ${y}a${a} ${b} 0 1 0 ${2 * a} 0a${a} ${b} 0 1 0 ${-2 * a} 0z`;

function lucidePath(name) {
  const svg = fs.readFileSync(path.join(lucide, `${name}.svg`), 'utf8');
  return [...svg.matchAll(/<(path|circle|ellipse|rect|line|polyline|polygon)\s[^>]*>/g)].map(([t, k]) => {
    switch (k) {
      case 'path': return attr(t, 'd');
      case 'circle': return ell(num(t, 'cx'), num(t, 'cy'), num(t, 'r'), num(t, 'r'));
      case 'ellipse': return ell(num(t, 'cx'), num(t, 'cy'), num(t, 'rx'), num(t, 'ry'));
      case 'line': return `M${num(t, 'x1')} ${num(t, 'y1')}L${num(t, 'x2')} ${num(t, 'y2')}`;
      case 'rect': {
        const [x, y, w, h] = ['x', 'y', 'width', 'height'].map((n) => num(t, n));
        const r = num(t, 'rx', num(t, 'ry'));
        return `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a${r} ${r} 0 0 1 ${-r} ${-r}v${-(h - 2 * r)}a${r} ${r} 0 0 1 ${r} ${-r}z`;
      }
      default: return `M${attr(t, 'points')}${k === 'polygon' ? 'z' : ''}`;
    }
  });
}

CanvasKitInit().then((CK) => {
  const glyphs = [new opentype.Glyph({ name: '.notdef', advanceWidth: EM, path: new opentype.Path() })];
  const dart = [];
  let code = 0xe000;
  const all = [
    ...Object.entries(own).map(([n, d]) => [n, [d]]),
    ...Object.entries(fromLucide).map(([n, l]) => [n, lucidePath(l)]),
  ];
  for (const [name, parts] of all) {
    const out = new opentype.Path();
    for (const d of parts) {
      const src = CK.Path.MakeFromSVGString(d);
      if (!src) throw new Error(`Pfad ungültig: ${name}`);
      const opts = { width: STROKE, cap: CK.StrokeCap.Round, join: CK.StrokeJoin.Round, precision: 40 };
      const st = src.makeStroked ? src.makeStroked(opts) : src.stroke(opts);
      const s = st.toSVGString();
      const p = (x, y) => [Math.round(x * 40), Math.round((24 - y) * 40)];
      for (const [, c, args] of s.matchAll(/([MLHVQCZ])([^MLHVQCZ]*)/gi)) {
        const n = (args.match(/-?[\d.]+(?:e-?\d+)?/g) || []).map(Number);
        if (c === 'M') out.moveTo(...p(n[0], n[1]));
        else if (c === 'L') out.lineTo(...p(n[0], n[1]));
        else if (c === 'Q') out.quadraticCurveTo(...p(n[0], n[1]), ...p(n[2], n[3]));
        else if (c === 'C') out.curveTo(...p(n[0], n[1]), ...p(n[2], n[3]), ...p(n[4], n[5]));
        else if (c === 'Z') out.close();
        else throw new Error(`Unerwartet: ${c} in ${name}`);
      }
    }
    glyphs.push(new opentype.Glyph({ name, unicode: code, advanceWidth: EM, path: out }));
    const dartName = name === 'import' ? 'import_' : name;
    dart.push(`  static const ${dartName} = IconData(0x${code.toString(16)}, fontFamily: _family);`);
    code++;
  }
  const font = new opentype.Font({
    familyName: 'MintaIcons', styleName: 'Regular', unitsPerEm: EM, ascender: EM, descender: 0, glyphs,
  });
  fs.writeFileSync(path.join(root, 'assets/fonts/MintaIcons.otf'), Buffer.from(font.toArrayBuffer()));
  fs.writeFileSync(path.join(root, 'lib/theme/minta_icons.dart'), `import 'package:flutter/widgets.dart';

/// Linien-Symbole aus dem Prototyp (Strich ${STROKE}, runde Enden).
///
/// Erzeugt von \`tool/icons/build.js\` – nicht von Hand ändern.
abstract final class MintaIcons {
  static const _family = 'MintaIcons';

${dart.join('\n')}
}
`);
  console.log(`${glyphs.length - 1} Symbole`);
});
