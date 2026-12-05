// 用中育账号把安装包传到中育 OSS，输出「文件名 → 公网 URL」映射，供 tbtapi 下发应用内更新。
//
// 用法：
//   ZY_USER=xxx ZY_PASS=xxx ZY_SCHOOL=sxz node tool/upload_oss.mjs \
//     --dir dist [--fc manage_v2] [--out oss-urls.json]
//
// 流程（与 App 里 lib/data/api/oss_api.dart 一致）：
//   discover → /api/TokenAuth/Login 取 accessToken
//            → /api/services/app/User/GetInfoAsync 取 userId
//            → 每个文件：GenerateTokenV2Async 取 STS 临时凭证 → PUT 到 OSS → 拼公网 URL
//
// 环境变量：
//   ZY_USER / ZY_PASS   必填，中育账号
//   ZY_SCHOOL           学校代码，默认 sxz
//   ZY_SERVER           可选，直接指定学校 API 地址（跳过 discover）
//   ZY_API_PROXY        可选，走反代时用，例如 https://hagateway.loshop.com.cn

import { createHash, createHmac, randomUUID } from 'node:crypto';
import { readFileSync, statSync, writeFileSync, readdirSync } from 'node:fs';
import path from 'node:path';

const FC_MAP = {
  note_v2: 1, eval_v2: 2, quora_v2: 3, mistake_v2: 4, study_v2: 5,
  column_v2: 6, paper_v2: 7, revise_v2: 8, selection_v2: 9, manage_v2: 19,
};

function arg(name, def = '') {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 && i + 1 < process.argv.length ? process.argv[i + 1] : def;
}

const dir = arg('dir', 'dist');
const fcName = arg('fc', 'manage_v2');
const outFile = arg('out', 'oss-urls.json');
const fcNum = FC_MAP[fcName] ?? 19;
const school = process.env.ZY_SCHOOL || 'sxz';
const user = process.env.ZY_USER || '';
const pass = process.env.ZY_PASS || '';
const proxy = (process.env.ZY_API_PROXY || '').replace(/\/$/, '');

if (!user || !pass) throw new Error('缺少 ZY_USER / ZY_PASS');

const md5Upper = (s) => createHash('md5').update(s).digest('hex').toUpperCase();
const dateFolder = () => {
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}`;
};

// 把上游 URL 改成「反代形式」：https://proxy/{scheme}/{host}/{path}
function viaProxy(raw) {
  if (!proxy) return raw;
  const u = new URL(raw);
  return `${proxy}/${u.protocol.replace(':', '')}/${u.host}${u.pathname}${u.search}`;
}

async function jfetch(url, options = {}) {
  const res = await fetch(url, options);
  const text = await res.text();
  let json;
  try { json = JSON.parse(text); } catch { json = { raw: text }; }
  return { status: res.status, json };
}

// 学校 API 直连失败时（部分机房/地区访问不到 zykj 域名）自动改用反代形式重试
function candidateBases(server) {
  const bases = [server];
  if (proxy) {
    const u = new URL(server);
    bases.push(`${proxy}/${u.protocol.replace(':', '')}/${u.host}`);
  }
  return bases;
}

async function callApi(server, apiPath, options) {
  let lastError = null;
  for (const base of candidateBases(server)) {
    try {
      const { status, json } = await jfetch(`${base}${apiPath}`, options);
      if (status >= 200 && status < 300) return json;
      // 4xx 说明请求本身有问题（密码错、令牌失效），换地址也没用
      if (status >= 400 && status < 500) return json;
      lastError = new Error(`${apiPath} 返回 ${status}`);
    } catch (error) {
      lastError = error;
      console.warn(`  ${base}${apiPath} 失败：${error.message}`);
    }
  }
  throw lastError ?? new Error(`${apiPath} 请求失败`);
}

async function discover() {
  if (process.env.ZY_SERVER) return process.env.ZY_SERVER.replace(/\/$/, '');
  const direct = `https://hagateway.zykj.org/api/discovery/${school}`;
  for (const url of [direct, viaProxy(direct)]) {
    try {
      const { status, json } = await jfetch(url, { signal: AbortSignal.timeout(15000) });
      if (status === 200 && json.server) {
        console.log(`discovery via ${url}`);
        return String(json.server).replace(/\/$/, '');
      }
    } catch (error) {
      console.warn(`discovery 失败 ${url}: ${error.message}`);
    }
  }
  throw new Error('学校 discover 失败');
}

async function login(server) {
  const json = await callApi(server, '/api/TokenAuth/Login', {
    method: 'POST',
    headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
    body: JSON.stringify({ userName: user, password: pass, clientType: 1 }),
  });
  const result = json?.result;
  if (!result?.accessToken) {
    throw new Error(`登录失败：${json?.error?.message ?? '返回里没有 accessToken'}`);
  }
  return result.accessToken;
}

async function fetchUserId(server, token) {
  const json = await callApi(server, '/api/services/app/User/GetInfoAsync', {
    headers: { Accept: 'application/json', Authorization: `Bearer ${token}` },
  });
  const result = json?.result ?? {};
  const id = String(result.userId ?? result.id ?? '');
  if (!id) throw new Error('取 userId 失败：返回里没有 userId');
  return id;
}

async function stsToken(server, token, userId, nonce) {
  const ts = Date.now();
  // 注意：签名里用的是 fc 的「字符串名」（manage_v2），body 里才是数字（19）。
  // 对齐 App 的 oss_api.dart：sign = MD5(userId+fc名+res+2++0+nonce+ts)
  const sign = md5Upper(`${userId}+${fcName}+res+2++0+${nonce}+${ts}`);
  const json = await callApi(server, '/api/services/app/ObjectStorage/GenerateTokenV2Async', {
    method: 'POST',
    headers: {
      Accept: 'application/json',
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ fc: fcNum, fr: 1, ft: 2, fe: '', fo: '0', nonce, ts, sign }),
  });
  const result = json?.result;
  if (!result) {
    throw new Error(`获取 STS 凭证失败：${JSON.stringify(json).slice(0, 400)}`);
  }
  // 字段名按 App 的 StsCredential 来，同时兼容首字母大写的写法
  const pick = (...names) => {
    for (const name of names) {
      if (result[name] !== undefined && result[name] !== null && result[name] !== '') {
        return result[name];
      }
    }
    return undefined;
  };
  const cred = {
    accessKeyId: pick('accessKeyId', 'AccessKeyId', 'accessKeyID'),
    accessKeySecret: pick('accessKeySecret', 'AccessKeySecret'),
    securityToken: pick('securityToken', 'SecurityToken'),
    bucket: pick('bucket', 'Bucket', 'bucketName') || '',
    endpoint: pick('endpoint', 'Endpoint') || '',
    region: pick('region', 'Region') || 'oss-cn-hangzhou',
  };
  if (!cred.accessKeyId || !cred.accessKeySecret) {
    throw new Error(`获取 STS 凭证失败：${JSON.stringify(json).slice(0, 400)}`);
  }
  return cred;
}

function bucketOf(cred) {
  if (cred.bucket) return cred.bucket;
  if (cred.endpoint?.includes('//')) return cred.endpoint.split('//').pop().split('.')[0];
  return 'ezy-sxz';
}

function endpointOf(cred, bucket) {
  if (cred.endpoint) return cred.endpoint.replace(/\/+$/, '');
  return `https://${bucket}.${cred.region || 'oss-cn-hangzhou'}.aliyuncs.com`;
}

async function uploadOne(file, userId, server, token) {
  const name = path.basename(file);
  const buf = readFileSync(file);
  const nonce = randomUUID();
  const cred = await stsToken(server, token, userId, nonce);
  const bucket = bucketOf(cred);
  const endpoint = endpointOf(cred, bucket);
  const remote = `${fcName}/res/${userId}/${dateFolder()}/${nonce}/${name}`;
  const url = `${endpoint}/${remote}`;
  const mime = 'application/octet-stream';
  const date = new Date().toUTCString();
  const canonical = [
    'PUT', '', mime, date,
    `x-oss-security-token:${cred.securityToken}`,
    `/${bucket}/${remote}`,
  ].join('\n');
  const signature = createHmac('sha1', cred.accessKeySecret).update(canonical).digest('base64');

  const started = Date.now();
  const res = await fetch(url, {
    method: 'PUT',
    headers: {
      Date: date,
      'Content-Type': mime,
      'Content-Length': String(buf.length),
      'x-oss-security-token': cred.securityToken,
      Authorization: `OSS ${cred.accessKeyId}:${signature}`,
    },
    body: buf,
  });
  if (!res.ok) {
    throw new Error(`OSS 上传 ${name} 失败(${res.status})：${(await res.text()).slice(0, 200)}`);
  }
  console.log(`  oss   ${name} (${(buf.length / 1024 / 1024).toFixed(1)} MB, ${Date.now() - started}ms)`);
  return url;
}

const server = await discover();
console.log(`school server: ${server}`);
const token = await login(server);
const userId = await fetchUserId(server, token);
console.log(`login ok, userId=${userId}, fc=${fcName}(${fcNum})`);

const files = readdirSync(dir)
  .filter((n) => /\.(zip|apk|ipa|exe)$/i.test(n))
  .map((n) => path.join(dir, n))
  .sort((a, b) => statSync(a).size - statSync(b).size);

if (files.length === 0) throw new Error(`${dir} 里没有安装包`);

const urls = {};
for (const file of files) {
  urls[path.basename(file)] = await uploadOne(file, userId, server, token);
}

writeFileSync(outFile, JSON.stringify(urls, null, 2));
console.log(`写入 ${outFile}，共 ${Object.keys(urls).length} 个文件`);
