// 把一次 stable 发版的产物上报给 TBT API（/v2/Internal/AddStableVersion）
//
// 由 publish-release.yml 在 Gitea 上传完成后调用：
//   TB_ACTION_SECRET=xxx TAG=v1.3.4 PREV_VERSION=1.3.3 \
//   GITEA_BASE=https://git.loshop.com.cn/LoshopStudio/ToolboxRelease \
//   node tool/report_stable.mjs [--dist dist]
//
// 文件名 → 平台/类型 的映射与 publish-release.yml 的产物命名保持一致。

import { createHash, createHmac, randomBytes } from 'node:crypto';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import path from 'node:path';

const argv = process.argv.slice(2);
function arg(name, def = '') {
  const i = argv.indexOf(`--${name}`);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : def;
}

const dist = arg('dist', 'dist');
const tag = process.env.TAG || '';
const prevVersion = process.env.PREV_VERSION || '';
const giteaBase = (process.env.GITEA_BASE || '').replace(/\/$/, '');
const secret = process.env.TB_ACTION_SECRET || '';
const base = (process.env.TB_API || 'https://tbapi.loshop.com.cn').replace(/\/$/, '');
const version = tag.replace(/^v/, '');

// 中育 OSS 的「文件名 → URL」映射（由 tool/upload_oss.mjs 产出）。
// 有就优先用 OSS 的地址（应用内更新直连 OSS），没有就退回 Gitea。
let ossUrls = {};
const ossRaw = process.env.OSS_URLS || '';
if (ossRaw) {
  try {
    ossUrls = JSON.parse(ossRaw);
  } catch {
    console.warn('OSS_URLS 不是合法 JSON，忽略');
  }
}

if (!tag || !giteaBase) throw new Error('缺少 TAG / GITEA_BASE');
if (!secret) throw new Error('缺少 TB_ACTION_SECRET');

// 读取更新日志
let changelog = '';
try {
  const json = JSON.parse(readFileSync('assets/changelog.json', 'utf8'));
  const entry = (json.changelog || []).find((x) => x.version === version);
  if (entry) changelog = entry.text;
} catch {
  /* 没有也能发，只是管理端不显示更新日志 */
}

function classify(name) {
  if (/windows-v[\d.]+-setup\.exe$/.test(name)) return { platform: 'win', kind: 'installer' };
  // 增量安装包（Inno）：客户端静默跑它，替代旧的 zip + PowerShell 解压
  if (/windows-v[\d.]+-update\.exe$/.test(name)) return { platform: 'win', kind: 'update_exe' };
  if (/windows-v[\d.]+-update\.zip$/.test(name)) return { platform: 'win', kind: 'update' };
  if (/windows-v[\d.]+\.zip$/.test(name)) return { platform: 'win', kind: 'portable' };
  if (/android-v[\d.]+\.apk$/.test(name)) return { platform: 'android', kind: 'apk' };
  if (/ios-v[\d.]+-unsigned\.ipa$/.test(name)) return { platform: 'ios', kind: 'ipa' };
  if (/macos-v[\d.]+\.zip$/.test(name)) return { platform: 'macos', kind: 'zip' };
  return null;
}

const assets = [];
for (const name of readdirSync(dist)) {
  const meta = classify(name);
  if (!meta) {
    console.log(`skip    ${name}`);
    continue;
  }
  const file = path.join(dist, name);
  const buf = readFileSync(file);
  const asset = {
    platform: meta.platform,
    kind: meta.kind,
    url: ossUrls[name] || `${giteaBase}/releases/download/${tag}/${name}`,
    size: statSync(file).size,
    sha256: createHash('sha256').update(buf).digest('hex'),
  };
  const via = ossUrls[name] ? 'oss' : 'gitea';
  if ((meta.kind === 'update' || meta.kind === 'update_exe') && prevVersion) {
    asset.fromVersion = prevVersion;
    asset.removed = process.env.UPDATE_REMOVED || '[]';
  }
  assets.push(asset);
  console.log(
    `asset   ${meta.platform}/${meta.kind} ${name} ` +
      `(${(asset.size / 1024 / 1024).toFixed(1)} MB, via ${via})`
  );
}

if (assets.length === 0) throw new Error(`dist 里没有可上报的安装包（${dist}）`);

const build = Number(
  (readFileSync('pubspec.yaml', 'utf8').match(/^version:\s*[\d.]+\+(\d+)\s*$/m) || [])[1] || 0
);
if (!build) throw new Error('无法从 pubspec.yaml 读取 build 号');

const payload = { version, build, changelog, assets };

function sign(method, pathname, params, bodyBuf) {
  const ts = String(Math.floor(Date.now() / 1000));
  const nonce = randomBytes(16).toString('hex');
  const canonicalQuery = Object.keys(params)
    .sort()
    .map((k) => `${encodeURIComponent(k)}=${encodeURIComponent(params[k])}`)
    .join('&');
  const canonical = [
    method.toUpperCase(),
    pathname,
    canonicalQuery,
    ts,
    nonce,
    createHash('sha256').update(bodyBuf).digest('hex'),
  ].join('\n');
  const sig = createHmac('sha256', secret).update(canonical).digest('hex');
  const qs = canonicalQuery
    ? `${canonicalQuery}&ts=${ts}&nonce=${nonce}&sign=${sig}`
    : `ts=${ts}&nonce=${nonce}&sign=${sig}`;
  return `${base}${pathname}?${qs}`;
}

const bodyBuf = Buffer.from(JSON.stringify(payload));

// GitHub runner 到 tbapi 的连通性偶尔会抖（ConnectTimeoutError）。
// 每次重试都重新签名（ts/nonce 会过期），最多 5 次、间隔递增。
let reported = false;
let lastErr = null;
for (let attempt = 1; attempt <= 5; attempt++) {
  try {
    const url = sign('POST', '/v2/Internal/AddStableVersion', {}, bodyBuf);
    const res = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: bodyBuf,
      signal: AbortSignal.timeout(60000),
    });
    const text = await res.text();
    if (!res.ok) throw new Error(`上报失败: ${res.status} ${text}`);
    console.log(`reported ${version}+${build}: ${text}`);
    reported = true;
    break;
  } catch (e) {
    lastErr = e;
    console.warn(`第 ${attempt} 次上报失败：${e?.message || e}`);
    if (attempt < 5) await new Promise((r) => setTimeout(r, attempt * 5000));
  }
}
if (!reported) throw lastErr;
