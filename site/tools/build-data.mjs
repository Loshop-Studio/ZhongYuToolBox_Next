// 从 GitHub 的发布信息生成站点数据：
//   site/release.json  —— 下载区用（最新版本、各安装包大小与 SHA-256）
//   site/CHANGELOG.md  —— 更新日志用（app.js 里的 parseChangelog 读取）
//
// 用法：node site/tools/build-data.mjs
// 需要能访问 github.com；不需要 token，走 releases.atom 与 expanded_assets 两个公开页面。
import { writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const REPO = 'Loshop-Studio/ZhongYuToolBox_Next';
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const UA = { 'User-Agent': 'zytb-site-data' };

// 与我们 release workflow 产出的文件名一致。
const KEEP = [
  /^zhongyu-toolbox-windows-v[\d.]+-setup\.exe$/,
  /^zhongyu-toolbox-windows-v[\d.]+\.zip$/,
  /^zhongyu-toolbox-android-v[\d.]+\.apk$/,
  /^zhongyu-toolbox-ios-v[\d.]+-unsigned\.ipa$/,
  /^zhongyu-toolbox-macos-v[\d.]+\.zip$/,
];

const FEAT = /^(增加|新增|加入|添加|支持|引入|上线|提供)/;
const FIX = /^(修复|修正|解决|修好)/;
const PERF = /^(优化|提速|性能)/;

const decode = (text) =>
  text
    .replace(/&#39;/g, "'")
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&');

const stripTags = (html) =>
  decode(html.replace(/<br\s*\/?>/gi, '\n').replace(/<\/p>/gi, '\n').replace(/<[^>]+>/g, ''));

// 发布说明里中英文是挨着写的，站点排版需要空格；顺手把两个常见的写法统一一下。
const tidy = (line) =>
  line
    .replace(/IOS/g, 'iOS')
    .replace(/flutter/g, 'Flutter')
    .replace(/([\u4e00-\u9fff])([A-Za-z0-9])/g, '$1 $2')
    .replace(/([A-Za-z0-9])([\u4e00-\u9fff])/g, '$1 $2');

function toChanges(html) {
  const groups = { feat: [], fix: [], perf: [], other: [] };
  for (const raw of stripTags(html).split('\n')) {
    const line = tidy(raw.trim().replace(/^[-*]\s+/, ''));
    if (!line) continue;
    // “1.3.1更新内容：”这类小标题只用来分节，本身不进列表。
    if (/^[^，。；]{0,30}[：:]$/.test(line)) continue;
    if (FIX.test(line)) groups.fix.push(line);
    else if (PERF.test(line)) groups.perf.push(line);
    else if (FEAT.test(line)) groups.feat.push(line);
    else groups.other.push(line);
  }
  return groups;
}

function parseSize(text) {
  const match = text.match(/([\d.]+)\s*(KB|MB|GB)/i);
  if (!match) return null;
  const scale = { KB: 1024, MB: 1048576, GB: 1073741824 }[match[2].toUpperCase()];
  return Math.round(Number(match[1]) * scale);
}

async function get(url) {
  const response = await fetch(url, { headers: UA });
  if (!response.ok) throw new Error(`${response.status} ${url}`);
  return response.text();
}

async function entryAssets(tag) {
  const html = await get(`https://github.com/${REPO}/releases/expanded_assets/${tag}`);
  const assets = [];
  for (const block of html.matchAll(/<li[^>]*Box-row[^>]*>([\s\S]*?)<\/li>/g)) {
    const body = block[1];
    const name = body.match(/<span class="text-bold">([^<]+)<\/span>/)?.[1];
    if (!name || !KEEP.some((pattern) => pattern.test(name))) continue;
    const size = parseSize(body.match(/([\d.]+ (?:KB|MB|GB))/)?.[1] ?? '');
    const digest = body.match(/sha256:([0-9a-f]{64})/)?.[1];
    assets.push({ name, size, digest: digest ? `sha256:${digest}` : null });
  }
  return assets;
}

async function main() {
  const feed = await get(`https://github.com/${REPO}/releases.atom`);
  const entries = [...feed.matchAll(/<entry>([\s\S]*?)<\/entry>/g)].map((match) => match[1]);
  if (!entries.length) throw new Error('releases.atom 里没有版本');

  const releases = [];
  for (const entry of entries) {
    const tag = entry.match(/<title>([^<]+)<\/title>/)?.[1]?.trim();
    const updated = entry.match(/<updated>([^<]+)<\/updated>/)?.[1] ?? '';
    const html = decode(entry.match(/<content type="html">([\s\S]*?)<\/content>/)?.[1] ?? '');
    if (!tag) continue;
    releases.push({
      tag,
      version: tag.replace(/^v/, ''),
      date: updated.slice(0, 10),
      changes: toChanges(html),
    });
  }

  const latest = releases[0];
  const assets = await entryAssets(latest.tag);

  const release = {
    tag: latest.tag,
    publishedAt: `${latest.date}T00:00:00Z`,
    assets,
  };
  await writeFile(path.join(ROOT, 'release.json'), `${JSON.stringify(release, null, 2)}\n`);

  const blocks = releases.map((item) => {
    const lines = [`## ${item.tag}${item.date ? ` (${item.date})` : ''}`, ''];
    const sections = [
      ['新功能', item.changes.feat],
      ['问题修复', item.changes.fix],
      ['性能', item.changes.perf],
      ['其它', item.changes.other],
    ];
    const filled = sections.filter(([, entries]) => entries.length);
    for (const [title, entries] of filled) {
      lines.push(`**${title}**`, '');
      for (const entry of entries) lines.push(`- ${entry}`);
      lines.push('');
    }
    if (!filled.length) lines.push('仅内部改进。', '');
    return lines.join('\n');
  });
  await writeFile(path.join(ROOT, 'CHANGELOG.md'), `# 更新日志\n\n${blocks.join('\n')}`);

  console.log(`latest ${latest.tag} · ${releases.length} 个版本 · ${assets.length} 个安装包`);
  for (const asset of assets) console.log(`  ${asset.name} · ${asset.size} · ${asset.digest ? 'sha256 ok' : 'no digest'}`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
