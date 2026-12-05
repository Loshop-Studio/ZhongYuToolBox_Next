// 把 dev 安装包分片上传到 TBT API（/v2/Internal/DevUpload/*）
//
// 用法：
//   TB_ACTION_SECRET=xxx node tool/push_dev.mjs \
//     --platform win --version 26.12.05.20.30 --file Toolbox-Dev-win.zip \
//     [--changelog "…"] [--base https://tbapi.loshop.com.cn]
//
// 契约见 docs/v2-refactor-plan.md §2.1（签名）与 §3.6（分片上传）。

import { createHash, createHmac, randomBytes } from 'node:crypto';
import { readFileSync, statSync } from 'node:fs';
import path from 'node:path';

const CHUNK = 32 * 1024 * 1024;

function arg(name, def = '') {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 && i + 1 < process.argv.length ? process.argv[i + 1] : def;
}

const base = (arg('base', process.env.TB_API || 'https://tbapi.loshop.com.cn')).replace(/\/$/, '');
const secret = process.env.TB_ACTION_SECRET || '';
const platform = arg('platform');
const version = arg('version');
const file = arg('file');
const changelog = arg('changelog');

if (!secret) throw new Error('缺少环境变量 TB_ACTION_SECRET');
if (!platform || !version || !file) throw new Error('缺少 --platform / --version / --file');

const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');

// canonical = METHOD\nPATH\ncanonicalQuery\nts\nnonce\nsha256hex(body)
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
    sha256(bodyBuf ?? Buffer.alloc(0)),
  ].join('\n');
  const sig = createHmac('sha256', secret).update(canonical).digest('hex');
  const qs = canonicalQuery ? `${canonicalQuery}&ts=${ts}&nonce=${nonce}&sign=${sig}` : `ts=${ts}&nonce=${nonce}&sign=${sig}`;
  return `${base}${pathname}?${qs}`;
}

async function call(method, pathname, params, bodyObj) {
  const bodyBuf = bodyObj === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(bodyObj));
  const url = sign(method, pathname, params, bodyBuf);
  const res = await fetch(url, {
    method,
    headers: bodyObj === undefined ? {} : { 'Content-Type': 'application/json' },
    body: bodyObj === undefined ? undefined : bodyBuf,
  });
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = { raw: text };
  }
  if (!res.ok || json.ok === false) {
    throw new Error(`${method} ${pathname} 失败: ${res.status} ${text}`);
  }
  return json.data;
}

const buf = readFileSync(file);
const digest = sha256(buf);
console.log(`upload ${path.basename(file)} (${(buf.length / 1024 / 1024).toFixed(1)} MB) sha256=${digest}`);

const init = await call('POST', '/v2/Internal/DevUpload/Init', {}, {
  platform,
  version,
  filename: path.basename(file),
  size: statSync(file).size,
  sha256: digest,
  changelog,
});
console.log(`uploadId=${init.uploadId}`);

const chunks = Math.max(1, Math.ceil(buf.length / CHUNK));
for (let i = 0; i < chunks; i++) {
  const slice = buf.subarray(i * CHUNK, Math.min((i + 1) * CHUNK, buf.length));
  const url = sign('PUT', '/v2/Internal/DevUpload/Chunk', { index: String(i), uploadId: init.uploadId }, slice);
  const res = await fetch(url, {
    method: 'PUT',
    headers: { 'Content-Type': 'application/octet-stream' },
    body: slice,
  });
  if (!res.ok) throw new Error(`分片 ${i} 上传失败: ${res.status} ${await res.text()}`);
  console.log(`  chunk ${i + 1}/${chunks} ok`);
}

const done = await call('POST', '/v2/Internal/DevUpload/Complete', {}, { uploadId: init.uploadId });
console.log(`done: ${done.platform} ${done.version} -> ${done.path}`);
