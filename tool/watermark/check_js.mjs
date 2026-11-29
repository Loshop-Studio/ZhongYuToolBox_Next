// 跨实现校验：用油猴脚本里的解码核心去读 Dart 生成的样本。
//
//   dart run tool/watermark/wm_cli.dart fixture build/watermark
//   node tool/watermark/check_js.mjs
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const root = process.cwd();
const scriptPath = join(root, 'userscripts', 'zhongyu-watermark-verify.user.js');
const fixtureDir = join(root, 'build', 'watermark');

const script = readFileSync(scriptPath, 'utf8');
const start = script.indexOf('// ==ZYW-CORE-START==');
const end = script.indexOf('// ==ZYW-CORE-END==');
if (start < 0 || end < 0) {
  console.error('未找到核心标记，脚本结构被改坏了');
  process.exit(1);
}
const core = script.slice(start, end);
const ZYWM = new Function(core + '\nreturn ZYWM;')();

const meta = JSON.parse(readFileSync(join(fixtureDir, 'fixture.json'), 'utf8'));
const rgba = new Uint8Array(readFileSync(join(fixtureDir, meta.rgba)));

if (rgba.length !== meta.width * meta.height * 4) {
  console.error(`RGBA 长度不符：${rgba.length} != ${meta.width * meta.height * 4}`);
  process.exit(1);
}

const t0 = Date.now();
const found = ZYWM.decode(rgba, meta.width, meta.height);
const elapsed = Date.now() - t0;

if (!found) {
  console.error('JS 解码失败：样本里有水印但没读出来');
  process.exit(1);
}

const expected = meta.expected;
const actual = found.payload;
const mismatches = [];
for (const key of ['version', 'schoolIndex', 'uid', 'timestampSeconds', 'seq', 'tableVersion']) {
  if (actual[key] !== expected[key]) {
    mismatches.push(`${key}: 期望 ${expected[key]}，实际 ${actual[key]}`);
  }
}

if (mismatches.length) {
  console.error('字段不一致：\n' + mismatches.join('\n'));
  process.exit(1);
}

// 裁剪后仍要能解：块对齐裁剪 → 走同步相位搜索。
function cropRgba(source, width, x0, y0, w, h) {
  const out = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const from = ((y0 + y) * width + x0) * 4;
    out.set(source.subarray(from, from + w * 4), y * w * 4);
  }
  return out;
}

const cropW = Math.floor((meta.width * 0.6) / 8) * 8;
const cropH = Math.floor((meta.height * 0.6) / 8) * 8;
const cropped = cropRgba(rgba, meta.width, 64, 56, cropW, cropH);
const croppedFound = ZYWM.decode(cropped, cropW, cropH);
if (!croppedFound || croppedFound.payload.uid !== expected.uid) {
  console.error('裁剪 60% 后 JS 解码失败');
  process.exit(1);
}

// 负样本：随机噪声不应该解出任何东西。
const noise = new Uint8Array(512 * 384 * 4);
for (let i = 0; i < noise.length; i++) noise[i] = (i * 2654435761) >>> 24;
if (ZYWM.decode(noise, 512, 384) !== null) {
  console.error('负样本误报：噪声图被解出了水印');
  process.exit(1);
}

// 旧版 TB 的 URL 规则：最后一段去掉后缀名是标准 UUID（8-4-4-4-12）。
const legacyCases = [
  ['https://a.b.zykj.org/quora/2024/550e8400-e29b-41d4-a716-446655440000.png', '550e8400-e29b-41d4-a716-446655440000'],
  ['https://x.zyai.cc/img/550E8400-E29B-41D4-A716-446655440000', '550e8400-e29b-41d4-a716-446655440000'],
  ['https://x.zykj.org/a/550e8400-e29b-41d4-a716-446655440000.jpg?x-oss-process=image/resize', '550e8400-e29b-41d4-a716-446655440000'],
  // 32 位十六进制不是 UUID（多半是 MD5），必须拒掉
  ['http://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/imagestore_v2/res/29000/20261129/b9fd5487dd744ef5be97f2b6aeb43c22.jpg?x-oss-process=image/resize,w_600', null],
  ['https://x.zykj.org/a/not-a-uuid.png', null],
  ['https://x.zykj.org/a/abc.png', null],
  ['https://x.zykj.org/a/550e8400-e29b-41d4-a716-44665544000.png', null],
  ['data:image/png;base64,AAAA', null],
];
const legacyFailures = legacyCases.filter(
  ([url, expected]) => ZYWM.legacyUuidFromUrl(url) !== expected
);
if (legacyFailures.length) {
  console.error(
    '旧版 URL 判定不符：\n' +
      legacyFailures
        .map(([url, expected]) => `${url} → 期望 ${expected}，实际 ${ZYWM.legacyUuidFromUrl(url)}`)
        .join('\n')
  );
  process.exit(1);
}

// OSS 缩放参数剥离：页面加载的是缩略图时，要回退去读原图。
const ossCases = [
  [
    'https://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/note_v2/res/1/20261129/u/b3f697fa.png?x-oss-process=image/resize,w_600,h_372,limit_0/auto-orient,1/quality,q_90',
    'https://ezy-sxz.oss-cn-hangzhou.aliyuncs.com/note_v2/res/1/20261129/u/b3f697fa.png',
  ],
  [
    'https://x.zykj.org/a.png?v=2&x-oss-process=image/resize,w_600',
    'https://x.zykj.org/a.png?v=2',
  ],
  ['https://x.zykj.org/a.png', null],
  ['https://x.zykj.org/a.png?v=2', null],
];
const ossFailures = ossCases.filter(
  ([url, expected]) => ZYWM.originalUrlOf(url) !== expected
);
if (ossFailures.length) {
  console.error(
    'OSS 参数剥离不符：\n' +
      ossFailures
        .map(([url, expected]) => `${url} → 期望 ${expected}，实际 ${ZYWM.originalUrlOf(url)}`)
        .join('\n')
  );
  process.exit(1);
}

console.log(
  JSON.stringify(
    {
      ok: true,
      jsDecodeMs: elapsed,
      margin: Number(found.margin.toFixed(2)),
      blocks: found.blocks,
      phase: [found.phaseRow, found.phaseCol],
      payload: actual,
      cropped: {
        size: [cropW, cropH],
        margin: Number(croppedFound.margin.toFixed(2)),
        phase: [croppedFound.phaseRow, croppedFound.phaseCol],
      },
      negativeSampleRejected: true,
    },
    null,
    2
  )
);
