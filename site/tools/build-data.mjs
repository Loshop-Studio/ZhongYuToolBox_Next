// 从 GitHub Releases 生成站点数据：
//   site/release.json  —— 下载区用（最新版本、各安装包大小与 SHA-256）
//   site/CHANGELOG.md  —— 更新日志用（app.js 里的 parseChangelog 读取）
//
// 用法：node site/tools/build-data.mjs
// 走 /repos/{owner}/{repo}/releases 一个接口就拿到版本、说明与附件；
// 有 GITHUB_TOKEN 时自动带上（CI 里用，避开未登录的 60 次/小时限流）。
import { writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const REPO = 'Loshop-Studio/ZhongYuToolBox_Next';
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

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

async function get(url) {
  const headers = {
    'User-Agent': 'zytb-site-data',
    Accept: 'application/vnd.github+json',
  };
  if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
  const response = await fetch(url, { headers });
  if (!response.ok) throw new Error(`${response.status} ${url}`);
  return response.json();
}

async function main() {
  const list = await get(`https://api.github.com/repos/${REPO}/releases?per_page=20`);
  const releases = list
    .filter((item) => item.tag_name && !item.draft)
    .map((item) => ({
      tag: item.tag_name,
      version: item.tag_name.replace(/^v/, ''),
      date: (item.published_at || '').slice(0, 10),
      changes: toChanges(item.body || ''),
      assets: (item.assets || [])
        .filter((asset) => KEEP.some((pattern) => pattern.test(asset.name)))
        .map((asset) => ({ name: asset.name, size: asset.size, digest: asset.digest || null })),
    }));
  if (!releases.length) throw new Error('没有可用的 Release');

  const latest = releases[0];
  await writeFile(
    path.join(ROOT, 'release.json'),
    `${JSON.stringify({ tag: latest.tag, publishedAt: `${latest.date}T00:00:00Z`, assets: latest.assets }, null, 2)}\n`,
  );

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

  console.log(`latest ${latest.tag} · ${releases.length} 个版本 · ${latest.assets.length} 个安装包`);
  for (const asset of latest.assets) {
    console.log(`  ${asset.name} · ${asset.size} · ${asset.digest ? 'sha256 ok' : 'no digest'}`);
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
