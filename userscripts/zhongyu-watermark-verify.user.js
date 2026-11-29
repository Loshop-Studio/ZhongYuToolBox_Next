// ==UserScript==
// @name         中育图片水印校验
// @namespace    https://github.com/Loshop-Studio
// @version      1.0.0
// @description  静默扫描页面图片，提取 112 位隐藏水印（学校 / 用户 ID / 导出时间）并标注 tb 图标
// @author       Loshop Wu
// @match        *://*/*
// @grant        GM_xmlhttpRequest
// @connect      *
// @run-at       document-idle
// ==/UserScript==

(function () {
  'use strict';

  // ======================= 协议常量（与 Dart 端保持一致） =======================
  const MIN_SIDE = 128;
  const MAX_PIXELS = 40e6;

  // 旧版 TB 上传的图：只在这些站点上按 URL 判断。
  const LEGACY_DOMAINS = ['.zykj.org', '.zyai.cc'];

  // App 图标（48x48，量化压缩后内联，避免额外请求）。
  const TB_LOGO_DATA_URI = 'data:image/png;base64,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';

  // 索引 = AppConfig.schoolPresets 的下标，只能追加不能插队。
  const SCHOOLS = [
    ['sxz', '省锡中'],
    ['sxzbh', '省锡中滨湖分校'],
    ['bjbsz', '北京80中学'],
    ['sxzxx', '江苏省锡山高级中学锡西分校'],
    ['sxzsyxx', '匡园双语学校'],
    ['nswgy', '深圳市南山外国语学校'],
    ['szgy', '苏州国裕外语学校'],
  ];

  function schoolName(index) {
    if (index >= 0 && index < SCHOOLS.length) return SCHOOLS[index][1];
    if (index === UNKNOWN_SCHOOL) return '未知学校';
    return '预留索引(' + index + ')';
  }

  function schoolCode(index) {
    if (index >= 0 && index < SCHOOLS.length) return SCHOOLS[index][0];
    return '';
  }

  // ======================= 解码核心 =======================
  // ==ZYW-CORE-START==
  const ZYWM = (function () {
    const PROTOCOL_VERSION = 2;
    const TOTAL_BITS = 112;
    const BIT_ROWS = 8;
    const BIT_COLS = 16;
    const TILE_ROWS = 16;
    const TILE_COLS = 16;
    const UNKNOWN_SCHOOL = 15;
    const DCT = new Float64Array(64);
    for (let u = 0; u < 8; u++) {
      for (let r = 0; r < 8; r++) {
        DCT[u * 8 + r] =
          u === 0
            ? Math.sqrt(1 / 8)
            : Math.sqrt(2 / 8) * Math.cos(((2 * r + 1) * u * Math.PI) / 16);
      }
    }

    // ±1 扩频码，必须与 Dart 的 WatermarkCodec._chip 完全一致。
    function chip(bit, sample) {
      let h = (Math.imul(bit, 2654435761) + Math.imul(sample, 40503) + (20261128 * 97 | 0)) >>> 0;
      h = (h ^ (h >>> 13)) >>> 0;
      h = Math.imul(h, 1274126177) >>> 0;
      h = (h ^ (h >>> 16)) >>> 0;
      return (h & 1) === 1 ? 1 : -1;
    }

    const CHIP = new Float64Array(TOTAL_BITS * 2);
    for (let b = 0; b < TOTAL_BITS; b++) {
      for (let s = 0; s < 2; s++) CHIP[b * 2 + s] = chip(b, s);
    }

    function crc32(bytes, length) {
      let crc = 0xffffffff;
      for (let i = 0; i < length; i++) {
        crc ^= bytes[i];
        for (let k = 0; k < 8; k++) {
          crc = crc & 1 ? (crc >>> 1) ^ 0xedb88320 : crc >>> 1;
        }
      }
      return (crc ^ 0xffffffff) >>> 0;
    }

    function take(bits, offset, width) {
      let value = 0;
      for (let i = 0; i < width; i++) value = value * 2 + (bits[offset + i] & 1);
      return value;
    }

    function parsePayload(bits) {
      if (take(bits, 0, 4) !== PROTOCOL_VERSION) return null;
      const body = new Uint8Array(10);
      for (let i = 0; i < 80; i++) {
        if (bits[i]) body[i >> 3] |= 0x80 >> (i & 7);
      }
      if (crc32(body, 10) !== take(bits, 80, 32)) return null;
      return {
        version: PROTOCOL_VERSION,
        schoolIndex: take(bits, 4, 4),
        uid: take(bits, 8, 24),
        timestampSeconds: take(bits, 32, 32),
        seq: take(bits, 64, 8),
        tableVersion: take(bits, 72, 4),
      };
    }

    // 每个 8x8 块的 (C[2][1] + C[1][2]) / 2，只算这两个系数。
    function blockValues(rgba, width, rx, ry, w8, h8) {
      const values = new Float64Array(w8 * h8);
      for (let by = 0; by < h8; by++) {
        const y0 = ry + by * 8;
        for (let bx = 0; bx < w8; bx++) {
          const x0 = rx + bx * 8;
          let s1 = 0;
          let s2 = 0;
          for (let r = 0; r < 8; r++) {
            const rowOffset = ((y0 + r) * width + x0) * 4;
            let h1 = 0;
            let h2 = 0;
            for (let c = 0; c < 8; c++) {
              const i = rowOffset + c * 4;
              const luma =
                0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
              h1 += luma * DCT[1 * 8 + c];
              h2 += luma * DCT[2 * 8 + c];
            }
            s1 += h1 * DCT[2 * 8 + r];
            s2 += h2 * DCT[1 * 8 + r];
          }
          values[by * w8 + bx] = 0.5 * (s1 + s2);
        }
      }
      return values;
    }

    function searchPhase(values, w8, h8) {
      // 每行按列下标 %16 分桶，相位 b 只是这 16 个桶的循环移位。
      const hist = new Float64Array(h8 * 16);
      const colCount = new Int32Array(16);
      for (let bx = 0; bx < w8; bx++) colCount[bx & 15]++;
      for (let by = 0; by < h8; by++) {
        const base = by * 16;
        const row = by * w8;
        for (let bx = 0; bx < w8; bx++) hist[base + (bx & 15)] += values[row + bx];
      }

      const scores = new Float64Array(TOTAL_BITS);
      const counts = new Int32Array(TOTAL_BITS);
      let best = null;

      for (let a = 0; a < TILE_ROWS; a++) {
        for (let b = 0; b < TILE_COLS; b++) {
          scores.fill(0);
          counts.fill(0);
          for (let by = 0; by < h8; by++) {
            const bitBase = ((by + a) % BIT_ROWS) * BIT_COLS;
            const sample = ((by + a) % TILE_ROWS) >> 3;
            const base = by * 16;
            for (let cb = 0; cb < 16; cb++) {
              const v = hist[base + cb];
              if (v === 0) continue;
              const bit = (bitBase + ((cb + b) & 15)) % TOTAL_BITS;
              scores[bit] += v * CHIP[bit * 2 + sample];
              counts[bit] += colCount[cb];
            }
          }
          let margin = Infinity;
          for (let i = 0; i < TOTAL_BITS; i++) {
            if (counts[i] === 0) {
              margin = 0;
              break;
            }
            const normalized = Math.abs(scores[i] / counts[i]);
            if (normalized < margin) margin = normalized;
          }
          if (!(margin > 0)) continue;
          const bits = new Uint8Array(TOTAL_BITS);
          for (let i = 0; i < TOTAL_BITS; i++) bits[i] = scores[i] > 0 ? 1 : 0;
          const payload = parsePayload(bits);
          if (!payload) continue;
          if (!best || margin > best.margin) {
            best = { payload: payload, margin: margin, phaseRow: a, phaseCol: b };
          }
        }
      }
      return best;
    }

    /**
     * rgba: Uint8ClampedArray/Uint8Array（RGBA，逐行）
     * 返回 { payload, margin, phaseRow, phaseCol, residualX, residualY } 或 null
     */
    function decode(rgba, width, height, options) {
      const deep = !!(options && options.deep);
      const residues = deep ? 8 : 1;
      let best = null;
      for (let ry = 0; ry < residues; ry++) {
        for (let rx = 0; rx < residues; rx++) {
          const w8 = Math.floor((width - rx) / 8);
          const h8 = Math.floor((height - ry) / 8);
          if (w8 <= 0 || h8 <= 0 || w8 * h8 < TOTAL_BITS) continue;
          const values = blockValues(rgba, width, rx, ry, w8, h8);
          const found = searchPhase(values, w8, h8);
          if (found) {
            found.residualX = rx;
            found.residualY = ry;
            found.blocks = w8 * h8;
            if (!deep) return found;
            if (!best || found.margin > best.margin) best = found;
          }
        }
      }
      return best;
    }

    /// 图片 URL 最后一段去掉后缀名后若是 UUID，返回它（带连字符或不带都算）。
    function legacyUuidFromUrl(rawUrl) {
      if (!rawUrl) return null;
      let url;
      try {
        const base = typeof location !== 'undefined' ? location.href : undefined;
        url = new URL(rawUrl, base);
      } catch (e) {
        return null;
      }
      if (url.protocol !== 'http:' && url.protocol !== 'https:') return null;
      const segments = url.pathname.split('/').filter(Boolean);
      if (!segments.length) return null;
      let last = segments[segments.length - 1];
      try {
        last = decodeURIComponent(last);
      } catch (e) {
        /* 保留原样 */
      }
      const stem = last.replace(/\.[^.]+$/, '');
      // 只认标准 UUID（8-4-4-4-12）。32 位十六进制多半是 MD5/内容哈希，
      // 不能当 UUID 用，否则会把按哈希命名的图全误标成旧版。
      const dashed =
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
      if (dashed.test(stem)) return stem.toLowerCase();
      return null;
    }

    /// 去掉 OSS 图片处理参数，拿回原图；没有该参数返回 null。
    function originalUrlOf(rawUrl) {
      if (!rawUrl) return null;
      let parsed;
      try {
        const base = typeof location !== 'undefined' ? location.href : undefined;
        parsed = new URL(rawUrl, base);
      } catch (e) {
        return null;
      }
      if (!parsed.searchParams.has('x-oss-process')) return null;
      const before = parsed.toString();
      parsed.searchParams.delete('x-oss-process');
      const after = parsed.toString();
      return after === before ? null : after;
    }

    return {
      decode: decode,
      parsePayload: parsePayload,
      crc32: crc32,
      legacyUuidFromUrl: legacyUuidFromUrl,
      originalUrlOf: originalUrlOf,
      PROTOCOL_VERSION: PROTOCOL_VERSION,
      TOTAL_BITS: TOTAL_BITS,
      UNKNOWN_SCHOOL: UNKNOWN_SCHOOL,
    };
  })();
  // ==ZYW-CORE-END==

  const UNKNOWN_SCHOOL = ZYWM.UNKNOWN_SCHOOL;

  // ======================= 像素获取 =======================
  function gmFetch(url) {    return new Promise((resolve) => {
      try {
        GM_xmlhttpRequest({
          method: 'GET',
          url: url,
          responseType: 'arraybuffer',
          timeout: 20000,
          onload: (res) =>
            resolve(res.status >= 200 && res.status < 300 ? res.response : null),
          onerror: () => resolve(null),
          ontimeout: () => resolve(null),
        });
      } catch (e) {
        resolve(null);
      }
    });
  }

  async function pixelsFromImageElement(img) {
    const width = img.naturalWidth || img.width;
    const height = img.naturalHeight || img.height;
    if (!width || !height) return null;

    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    if (!ctx) return null;
    try {
      ctx.drawImage(img, 0, 0);
      return { data: ctx.getImageData(0, 0, width, height).data, width, height };
    } catch (e) {
      // 跨域图片会污染画布，退回到 GM 请求原始字节。
      const url = img.currentSrc || img.src;
      if (!url) return null;
      const buffer = await gmFetch(url);
      if (!buffer) return null;
      try {
        const blob = new Blob([buffer]);
        const bitmap = await createImageBitmap(blob);
        canvas.width = bitmap.width;
        canvas.height = bitmap.height;
        const ctx2 = canvas.getContext('2d', { willReadFrequently: true });
        ctx2.drawImage(bitmap, 0, 0);
        const data = ctx2.getImageData(0, 0, bitmap.width, bitmap.height).data;
        bitmap.close && bitmap.close();
        return { data: data, width: canvas.width, height: canvas.height };
      } catch (e2) {
        return null;
      }
    }
  }

  /// 去掉 OSS 处理参数，拿回原图。
  ///
  /// 页面上的图常见 `?x-oss-process=image/resize,w_600,h_372` 这类缩放参数，
  /// 缩放后的像素网格和嵌入时的 8x8 块对不上，只有原图能解。
  const originalUrlOf = ZYWM.originalUrlOf;

  async function pixelsFromUrl(url) {
    const buffer = await gmFetch(url);
    if (!buffer) return null;
    try {
      const bitmap = await createImageBitmap(new Blob([buffer]));
      if (bitmap.width * bitmap.height > MAX_PIXELS) {
        if (bitmap.close) bitmap.close();
        return null;
      }
      const canvas = document.createElement('canvas');
      canvas.width = bitmap.width;
      canvas.height = bitmap.height;
      const context = canvas.getContext('2d', { willReadFrequently: true });
      context.drawImage(bitmap, 0, 0);
      const data = context.getImageData(0, 0, bitmap.width, bitmap.height).data;
      if (bitmap.close) bitmap.close();
      return { data: data, width: canvas.width, height: canvas.height };
    } catch (e) {
      return null;
    }
  }

  // ======================= 界面（只有角标和悬停详情，没有面板） =======================
  const host = document.createElement('div');
  host.id = 'zyw-watermark-host';
  host.style.cssText =
    'all:initial;position:fixed;inset:0;pointer-events:none;z-index:2147483647;';
  const shadow = host.attachShadow({ mode: 'open' });
  host.style.setProperty('--tb-logo', 'url("' + TB_LOGO_DATA_URI + '")');

  const style = document.createElement('style');
  style.textContent = `
    .brand{position:fixed;width:22px;height:22px;border-radius:6px;
      background-image:var(--tb-logo);background-size:100% 100%;background-repeat:no-repeat;
      box-shadow:0 2px 6px rgba(0,0,0,.28);pointer-events:auto;cursor:help;display:none}
    .brand.legacy{filter:grayscale(1);opacity:.78}
    .detail{position:fixed;display:none;min-width:220px;max-width:320px;
      background:rgba(20,22,26,.97);color:#e7e8ea;border:1px solid #2a2d33;border-radius:8px;
      padding:8px 10px;font:12px/1.7 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
      box-shadow:0 8px 24px rgba(0,0,0,.45);pointer-events:none;z-index:1}
    .detail .drow{display:flex;justify-content:space-between;gap:18px;white-space:nowrap}
    .detail .drow span{color:#9aa0a8}
    .detail .drow b{font-weight:600;color:#fff;max-width:210px;overflow:hidden;text-overflow:ellipsis}
    .detail .drow.wrap{display:block;white-space:normal}
    .detail .drow.wrap b{display:block;max-width:none;word-break:break-all;font-weight:500;color:#c9cdd4}
  `;
  shadow.appendChild(style);

  const overlay = document.createElement('div');
  overlay.style.cssText = 'position:fixed;inset:0;pointer-events:none;';
  shadow.appendChild(overlay);

  /** 只保存「命中」的图片；没命中的图不留任何元素。 */
  const records = new Map();

  function ensureRecord(img) {
    let record = records.get(img);
    if (!record) {
      const brand = document.createElement('div');
      brand.className = 'brand';
      brand.setAttribute('aria-label', '由中育 Toolbox 上传，悬停查看详情');
      overlay.appendChild(brand);
      const detail = document.createElement('div');
      detail.className = 'detail';
      overlay.appendChild(detail);
      record = { brand: brand, detail: detail, result: null, status: '' };
      records.set(img, record);
      brand.addEventListener('mouseenter', () => scheduleShow(record, img, 0));
      brand.addEventListener('mouseleave', () => scheduleHide(record, img));
    }
    return record;
  }

  function forget(img) {
    const record = records.get(img);
    if (!record) return;
    record.brand.remove();
    record.detail.remove();
    records.delete(img);
  }

  /// 判断某个屏幕坐标最上层是不是这张图（或被自家角标占用 → null）。
  function pointShowsImage(img, x, y) {
    let el = null;
    try {
      el = document.elementFromPoint(x, y);
    } catch (e) {
      return true;
    }
    if (!el) return false;
    if (el === img) return true;
    // 命中自家角标，说明这个点被判据自身占了，换个点再看。
    if (el === host) return null;
    if (el.contains && el.contains(img)) return true;
    return false;
  }

  /// 图片是否真的露在最上层：被 modal / 遮罩 / 悬浮层盖住时返回 false。
  function isImageOnTop(img, rect) {
    // 只在图片「当前可见的那一块」里取点，避免半张滚出屏幕时点到页头。
    const left = Math.max(rect.left, 0);
    const top = Math.max(rect.top, 0);
    const right = Math.min(rect.right, window.innerWidth);
    const bottom = Math.min(rect.bottom, window.innerHeight);
    if (right - left < 8 || bottom - top < 8) return false;
    const cx = left + (right - left) / 2;
    const cy = top + (bottom - top) / 2;
    const center = pointShowsImage(img, cx, cy);
    if (center !== null) return center;
    return pointShowsImage(img, right - 5, bottom - 5) === true;
  }

  function placeBadges() {
    records.forEach((record, img) => {
      const rect = img.getBoundingClientRect();
      const inViewport =
        rect.width > 40 &&
        rect.height > 24 &&
        rect.bottom > 0 &&
        rect.top < window.innerHeight &&
        rect.right > 0 &&
        rect.left < window.innerWidth;
      // 弹窗、遮罩、抽屉盖上来的时候，角标跟着一起消失，不会浮在弹窗上面。
      const visible = inViewport && isImageOnTop(img, rect);
      record.brand.style.display = visible ? 'block' : 'none';
      if (!visible) {
        record.detail.style.display = 'none';
        return;
      }
      record.brand.style.left = Math.max(2, rect.left + 4) + 'px';
      record.brand.style.top = Math.max(2, rect.top + 4) + 'px';
      if (record.detail.style.display === 'block') {
        positionDetail(record, rect);
      }
    });
  }

  function positionDetail(record, rect) {
    record.detail.style.left = Math.max(4, rect.left) + 'px';
    const height = record.detail.offsetHeight || 160;
    const below = rect.top + 30;
    record.detail.style.top =
      (below + height > window.innerHeight - 8
        ? Math.max(4, rect.top - height - 8)
        : below) + 'px';
  }

  function showDetail(record, img) {
    if (!record) return;
    const rect = img.getBoundingClientRect();
    record.detail.style.display = 'block';
    positionDetail(record, rect);
  }

  function hideDetail(record) {
    if (record) record.detail.style.display = 'none';
  }

  function escapeHtml(text) {
    return String(text).replace(/[&<>"]/g, (ch) => {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch];
    });
  }

  function scheduleShow(record, img, delay) {
    if (!record) return;
    clearTimeout(record.hoverTimer);
    record.hoverTimer = setTimeout(() => showDetail(record, img), delay);
  }

  function scheduleHide(record, img) {
    if (!record) return;
    clearTimeout(record.hoverTimer);
    record.hoverTimer = setTimeout(() => {
      // 指针在图片或图标上时不收起，避免从图标移到图片时闪烁。
      if (img.matches(':hover') || record.brand.matches(':hover')) return;
      hideDetail(record);
    }, 120);
  }

  function bindHover(img) {
    if (img.__zywHover) return;
    img.__zywHover = true;
    img.addEventListener('mouseenter', () =>
      scheduleShow(records.get(img), img, 140)
    );
    img.addEventListener('mouseleave', () => scheduleHide(records.get(img), img));
  }

  let rafPending = false;
  function schedulePlace() {
    if (rafPending) return;
    rafPending = true;
    requestAnimationFrame(() => {
      rafPending = false;
      placeBadges();
    });
  }

  window.addEventListener('scroll', schedulePlace, { passive: true });
  window.addEventListener('resize', schedulePlace);
  // 容器内部滚动也要跟着走，捕获阶段能收到。
  document.addEventListener('scroll', schedulePlace, true);

  function fmtTime(seconds) {
    const date = new Date(seconds * 1000);
    const pad = (v) => String(v).padStart(2, '0');
    return (
      date.getFullYear() +
      '-' +
      pad(date.getMonth() + 1) +
      '-' +
      pad(date.getDate()) +
      ' ' +
      pad(date.getHours()) +
      ':' +
      pad(date.getMinutes()) +
      ':' +
      pad(date.getSeconds())
    );
  }

  /// 旧版 TB 的站点：只有这些域名下才按 URL 判断老图。
  function isLegacySite() {
    const hostname = location.hostname;
    return LEGACY_DOMAINS.some((suffix) => hostname.endsWith(suffix));
  }

  const legacyUuidFromUrl = ZYWM.legacyUuidFromUrl;

  function detailHtml(payload, found, img) {
    const rows = [
      [
        '学校',
        schoolName(payload.schoolIndex) +
          (schoolCode(payload.schoolIndex)
            ? '（' + schoolCode(payload.schoolIndex) + '）'
            : ''),
      ],
      ['用户 ID', payload.uid],
      ['导出时间', fmtTime(payload.timestampSeconds)],
      ['序号', payload.seq],
      ['对照表', 'v' + payload.tableVersion],
      ['置信度', found.margin.toFixed(2)],
      [
        '尺寸',
        (img.naturalWidth || img.width) + ' × ' + (img.naturalHeight || img.height),
      ],
    ];
    return rows
      .map(
        (row) =>
          '<div class="drow"><span>' +
          row[0] +
          '</span><b>' +
          escapeHtml(row[1]) +
          '</b></div>'
      )
      .join('');
  }

  function legacyDetailHtml(info, img) {
    const rows = [
      ['来源', '由旧版 TB 上传'],
      ['标识', info.uuid],
      [
        '尺寸',
        (img.naturalWidth || img.width) + ' × ' + (img.naturalHeight || img.height),
      ],
    ]
      .map(
        (row) =>
          '<div class="drow"><span>' +
          row[0] +
          '</span><b>' +
          escapeHtml(row[1]) +
          '</b></div>'
      )
      .join('');
    return (
      rows +
      '<div class="drow wrap"><span>地址</span><b>' +
      escapeHtml(info.url) +
      '</b></div>'
    );
  }

  /// 命中才落角标；没命中的图不留任何痕迹。
  function markDetected(img, status, result) {
    const record = ensureRecord(img);
    record.status = status;
    record.result = result;
    record.brand.className = status === 'legacy' ? 'brand legacy' : 'brand';
    record.detail.innerHTML =
      status === 'legacy'
        ? legacyDetailHtml(result, img)
        : detailHtml(result.payload, result, img);
    bindHover(img);
    schedulePlace();
  }

  const queue = [];
  let running = 0;
  const CONCURRENCY = 2;

  async function pump() {
    while (running < CONCURRENCY && queue.length) {
      const task = queue.shift();
      running++;
      task()
        .catch(() => {})
        .finally(() => {
          running--;
          pump();
        });
    }
  }

  /// 等图片真正加载完：懒加载 / 刚插入的图 naturalWidth 还是 0。
  function waitForImage(img) {
    if (img.complete && img.naturalWidth) return Promise.resolve();
    return new Promise((resolve) => {
      const done = () => {
        img.removeEventListener('load', done);
        img.removeEventListener('error', done);
        resolve();
      };
      img.addEventListener('load', done);
      img.addEventListener('error', done);
      setTimeout(done, 8000);
    });
  }

  // 原图回退：同一张图只取一次，整页最多取 40 次，避免拖流量。
  const originalCache = new Map();
  let originalBudget = 40;

  async function decodeOriginal(url) {
    if (originalBudget <= 0) return null;
    const cached = originalCache.get(url);
    if (cached) return await cached;
    originalBudget--;
    const task = (async () => {
      const pixels = await pixelsFromUrl(url);
      if (!pixels) return null;
      return ZYWM.decode(pixels.data, pixels.width, pixels.height);
    })().catch(() => null);
    originalCache.set(url, task);
    return await task;
  }

  /// 每张图的状态：null = 未处理，'pending' = 排队/处理中，'done' = 已出结果。
  /// 只把「进入视口附近」的图挂到 IntersectionObserver 上，保持懒解码。
  function armImage(img) {
    if (img.__zywState) return;
    if (!img.src && !img.currentSrc) return;
    if (img.__zywObserved) return;
    img.__zywObserved = true;
    visibility.observe(img);
  }

  function enqueue(img) {
    if (img.__zywState) return;
    if (!img.src && !img.currentSrc) return;
    img.__zywState = 'pending';
    img.__zywTries = (img.__zywTries || 0) + 1;
    const tries = img.__zywTries;

    queue.push(async () => {
      try {
        if (!img.isConnected) {
          img.__zywState = null;
          return;
        }
        await waitForImage(img);
        if (!img.isConnected) {
          img.__zywState = null;
          return;
        }

        const url = img.currentSrc || img.src;
        const legacy = isLegacySite() ? legacyUuidFromUrl(url) : null;
        const legacyResult = legacy ? { uuid: legacy, url: url } : null;

        const width = img.naturalWidth || img.width;
        const height = img.naturalHeight || img.height;
        if (!width || !height) {
          // 还没真正加载出来：允许重试（最多 3 次），别卡死在 pending。
          img.__zywState = tries >= 3 ? 'done' : null;
          return;
        }
        if (width < MIN_SIDE || height < MIN_SIDE || width * height > MAX_PIXELS) {
          // 尺寸不够解码，但 URL 能证明来源，仍然标灰标。
          if (legacyResult) markDetected(img, 'legacy', legacyResult);
          img.__zywState = 'done';
          return;
        }

        // 带 x-oss-process 的图先读原图：缩放会把 8x8 块网格打散。
        const originalUrl = originalUrlOf(url);
        let found = originalUrl ? await decodeOriginal(originalUrl) : null;
        if (!found) {
          const pixels = await pixelsFromImageElement(img);
          if (!pixels) {
            if (legacyResult) markDetected(img, 'legacy', legacyResult);
            img.__zywState = 'done';
            return;
          }
          found = ZYWM.decode(pixels.data, pixels.width, pixels.height);
        }
        if (found) markDetected(img, 'ok', found);
        else if (legacyResult) markDetected(img, 'legacy', legacyResult);
        img.__zywState = 'done';
      } catch (e) {
        img.__zywState = tries >= 3 ? 'done' : null;
      }
    });
    pump();
  }

  // 只在图片进入视口附近时才解码，页面再长也不会一次性算完。
  const visibility = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        visibility.unobserve(entry.target);
        entry.target.__zywObserved = false;
        enqueue(entry.target);
      }
    },
    { rootMargin: '300px 0px' }
  );

  function rescan() {
    originalBudget = 40;
    originalCache.clear();
    records.forEach((record) => {
      record.brand.remove();
      record.detail.remove();
    });
    records.clear();
    document.querySelectorAll('img').forEach((img) => {
      img.__zywObserved = false;
      img.__zywState = null;
      img.__zywTries = 0;
      armImage(img);
    });
  }

  // 单页应用会随时插入图片、换 src、或者把图片从 display:none 里放出来，
  // 这几种情况分别由「DOM 变更」「load 事件」「定时兜底扫描」兜住。
  const domObserver = new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      if (mutation.type === 'childList') {
        mutation.addedNodes.forEach((node) => {
          if (!node || node.nodeType !== 1) return;
          if (node.tagName === 'IMG') armImage(node);
          if (node.querySelectorAll) {
            node.querySelectorAll('img').forEach(armImage);
          }
        });
      } else if (mutation.type === 'attributes' && mutation.target.tagName === 'IMG') {
        const img = mutation.target;
        visibility.unobserve(img);
        img.__zywObserved = false;
        img.__zywState = null;
        img.__zywTries = 0;
        forget(img);
        armImage(img);
      }
    }
  });

  // 图片加载完成的瞬间是最可靠的触发点，懒加载、换源、延迟渲染都能覆盖。
  document.addEventListener(
    'load',
    (event) => {
      const target = event.target;
      if (!target || target.tagName !== 'IMG') return;
      visibility.unobserve(target);
      target.__zywObserved = false;
      if (!target.__zywState) armImage(target);
    },
    true
  );

  // 兜底：每 2.5 秒把「还没处理」的图重新挂回观察队列。
  // 上一轮因为尺寸未知而放弃的图会在这里重试。
  setInterval(() => {
    document.querySelectorAll('img').forEach(armImage);
  }, 2500);

  // 图片被移除后清掉残留角标。
  setInterval(() => {
    records.forEach((record, img) => {
      if (!img.isConnected) forget(img);
    });
  }, 3000);

  // 弹窗可能随时打开/关闭，定时复核一次遮挡关系（只处理已命中的图）。
  setInterval(() => {
    if (records.size) schedulePlace();
  }, 300);

  // 弹窗抢焦点时立刻复核，比等定时器快。
  document.addEventListener('focusin', schedulePlace, true);

  /// 控制台排查用：看每张图当前处于什么状态。
  function debug() {
    return Array.from(document.querySelectorAll('img')).map((img) => ({
      src: (img.currentSrc || img.src || '').slice(0, 140),
      state: img.__zywState || (img.__zywObserved ? 'armed' : 'idle'),
      tries: img.__zywTries || 0,
      size: (img.naturalWidth || 0) + 'x' + (img.naturalHeight || 0),
      connected: img.isConnected,
    }));
  }

  function boot() {
    document.documentElement.appendChild(host);
    document.querySelectorAll('img').forEach(armImage);
    domObserver.observe(document.documentElement, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['src', 'srcset', 'data-src'],
    });
  }

  boot();

  // 便于在控制台里调试：__zywWatermark.decode 可直接解一张图，rescan 重扫当前页。
  window.__zywWatermark = { decode: ZYWM.decode, rescan: rescan, debug: debug };
})();
