(() => {
  'use strict';

  const SVG_NS = 'http://www.w3.org/2000/svg';

  // Unified 1.5px stroke icon library (24x24 viewBox) — zero emojis
  const ICONS = {
    layers: '<path d="M12 3 3 8l9 5 9-5-9-5Z"/><path d="M3 13l9 5 9-5"/><path d="M3 17.5l9 5 9-5"/>',
    split: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M12 4v16"/>',
    doc: '<path d="M6 3h8l4 4v14H6V3Z"/><path d="M14 3v4h4"/><path d="M9 12h6M9 16h4"/>',
    spark: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M5.6 5.6l2.8 2.8M15.6 15.6l2.8 2.8M18.4 5.6l-2.8 2.8M8.4 15.6l-2.8 2.8"/>',
    dropper: '<path d="m14.5 5.5 4 4-9.5 9.5H5v-4l9.5-9.5Z"/><path d="m12.5 7.5 4 4"/>',
    globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
    plus: '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M12 8v8M8 12h8"/>',
    refresh: '<path d="M20 12a8 8 0 1 1-2.3-5.6"/><path d="M20 4v5h-5"/>',
    undo: '<path d="M9 14 4 9l5-5"/><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11"/>',
    link: '<path d="M10 13a5 5 0 0 0 7.1 0l2-2a5 5 0 0 0-7.1-7.1l-1.1 1.1"/><path d="M14 11a5 5 0 0 0-7.1 0l-2 2a5 5 0 0 0 7.1 7.1l1.1-1.1"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4 4"/>',
    image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8.5" cy="9.5" r="1.5"/><path d="m21 15-5-5-8 8"/>',
    archive: '<rect x="3" y="4" width="18" height="5" rx="1"/><path d="M5 9v10a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V9"/><path d="M10 13h4"/>',
    scan: '<path d="M4 8V5a1 1 0 0 1 1-1h3M16 4h3a1 1 0 0 1 1 1v3M20 16v3a1 1 0 0 1-1 1h-3M8 20H5a1 1 0 0 1-1-1v-3"/><path d="M8 12h8"/>',
    scissors: '<circle cx="6" cy="7" r="2.5"/><circle cx="6" cy="17" r="2.5"/><path d="M8.1 8.5 19 17M8.1 15.5 19 7"/>',
    share: '<path d="M12 15V4M8 8l4-4 4 4"/><path d="M4 15v3a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-3"/>',
    code: '<path d="m8 8-4 4 4 4M16 8l4 4-4 4M13.5 5l-3 14"/>',
    sliders: '<path d="M4 7h16M4 17h16"/><circle cx="9" cy="7" r="2" fill="currentColor"/><circle cx="15" cy="17" r="2" fill="currentColor"/>'
  };

  // Interactive wheel preset definitions matching PrismWheelCore
  const WHEEL_PRESETS = {
    global: {
      hubLabel: '全局',
      useAppIcon: true,
      items: [
        {
          title: '设计工作流',
          icon: 'layers',
          feedback: '进入设计工具弧带',
          children: [
            { title: 'Affinity', icon: 'image', feedback: '已唤起 Affinity 设计套件' },
            { title: 'Figma', icon: 'layers', feedback: '已切换至 Figma 画板' },
            { title: 'Eagle', icon: 'search', feedback: '已打开 Eagle 素材库' },
            {
              title: '快捷修图',
              icon: 'sliders',
              feedback: '展开三级修图动作',
              children: [
                { title: '一键抠图', icon: 'scissors', feedback: '已执行本地背景抠除' },
                { title: '配色取色', icon: 'dropper', feedback: '已复制屏幕色值 #1D6BF3', swatch: '#1D6BF3' },
                { title: '导出 2x', icon: 'share', feedback: '已按 2x Retina 导出 PNG' }
              ]
            }
          ]
        },
        { title: '智能分屏', icon: 'split', feedback: '窗口已贴合至左半屏 (50%)' },
        {
          title: '办公学术',
          icon: 'doc',
          feedback: '进入办公效率弧带',
          children: [
            { title: 'Word 排版', icon: 'doc', feedback: 'Word 论文规范格式已一键对齐', swatch: '#0F766E' },
            { title: '导出 PDF', icon: 'share', feedback: '已无损导出 PDF 文档' },
            { title: '批量转图', icon: 'image', feedback: '已将 12 张图片转为 WebP' },
            { title: '离线 OCR', icon: 'scan', feedback: '已识别截图文字并写入剪贴板' }
          ]
        },
        { title: '净复制清洗', icon: 'spark', feedback: '已清理 PDF 多余换行并粘贴' },
        { title: '屏幕取色', icon: 'dropper', feedback: '已复制屏幕色值 #1D6BF3', swatch: '#1D6BF3' },
        {
          title: '灵感网站',
          icon: 'globe',
          feedback: '进入灵感网站弧带',
          children: [
            { title: '小红书', icon: 'globe', feedback: '已在默认浏览器打开小红书' },
            { title: '站酷', icon: 'globe', feedback: '已在默认浏览器打开站酷 ZCOOL' },
            { title: 'Behance', icon: 'globe', feedback: '已在默认浏览器打开 Behance' }
          ]
        }
      ]
    },
    safari: {
      hubLabel: 'Safari',
      useAppIcon: false,
      hubIcon: 'globe',
      items: [
        { title: '新建标签', icon: 'plus', feedback: '已注入 ⌘T · 新建标签页' },
        { title: '刷新页面', icon: 'refresh', feedback: '已注入 ⌘R · 刷新当前页面' },
        { title: '恢复关闭', icon: 'undo', feedback: '已注入 ⇧⌘T · 恢复上次关闭页面' },
        { title: '聚焦地址栏', icon: 'link', feedback: '已注入 ⌘L · 聚焦地址栏' },
        { title: '搜索选中词', icon: 'search', feedback: '已以选中文本直达搜索' },
        { title: '左半屏阅读', icon: 'split', feedback: 'Safari 窗口已吸附左半屏' }
      ]
    },
    designer: {
      hubLabel: '设计盘',
      useAppIcon: false,
      hubIcon: 'layers',
      items: [
        {
          title: '灵感直达',
          icon: 'globe',
          children: [
            { title: '小红书', icon: 'globe', feedback: '已打开小红书灵感页' },
            { title: '站酷', icon: 'globe', feedback: '已打开站酷精选' },
            { title: 'Behance', icon: 'globe', feedback: '已打开 Behance 作品集' },
            { title: 'Dribbble', icon: 'globe', feedback: '已打开 Dribbble UI 灵感' }
          ]
        },
        { title: '屏幕取色', icon: 'dropper', feedback: '已复制色值 #1D6BF3', swatch: '#1D6BF3' },
        { title: '一键抠图', icon: 'scissors', feedback: '已执行主体分离' },
        { title: '批量转图', icon: 'image', feedback: '已批量转换为压缩 PNG' },
        { title: '导出 2x', icon: 'share', feedback: '已导出 2x 切图至桌面' },
        { title: '净复制', icon: 'spark', feedback: '已清除样式并粘贴纯文本' }
      ]
    },
    office: {
      hubLabel: '办公盘',
      useAppIcon: false,
      hubIcon: 'doc',
      items: [
        {
          title: 'Word 排版',
          icon: 'doc',
          children: [
            { title: '本科论文', icon: 'doc', feedback: '已应用 3.7cm 页边距 · 28pt 行距', swatch: '#0F766E' },
            { title: '公文规范', icon: 'doc', feedback: '已应用仿宋三号与标准页眉', swatch: '#0F766E' },
            { title: '去除空行', icon: 'spark', feedback: '已清理文档多余空行与空格' }
          ]
        },
        { title: '导出 PDF', icon: 'share', feedback: '已调用原生引擎导出 PDF' },
        { title: '批量转图', icon: 'image', feedback: '已将选中文件批量转为 JPG' },
        { title: '批量解压', icon: 'archive', feedback: '已按独立子文件夹完成解压' },
        { title: '截图 OCR', icon: 'scan', feedback: '苹果 Vision 离线识字完成' },
        { title: '窗口分屏', icon: 'split', feedback: '左右双栏对照排布完成' }
      ]
    }
  };

  // --- Geometry Helpers (12 o'clock = -90deg, clockwise positive) ---
  function degToRad(deg) {
    return (deg * Math.PI) / 180;
  }

  function normalizeDeg(deg) {
    let d = deg % 360;
    if (d < 0) d += 360;
    return d;
  }

  function sliceCenterDeg(index, count) {
    return -90 + index * (360 / count);
  }

  function annularSectorPath(rIn, rOut, startDeg, endDeg) {
    const a0 = degToRad(startDeg);
    const a1 = degToRad(endDeg);
    const largeArc = endDeg - startDeg > 180 ? 1 : 0;
    const x0 = Math.cos(a0) * rOut;
    const y0 = Math.sin(a0) * rOut;
    const x1 = Math.cos(a1) * rOut;
    const y1 = Math.sin(a1) * rOut;
    const x2 = Math.cos(a1) * rIn;
    const y2 = Math.sin(a1) * rIn;
    const x3 = Math.cos(a0) * rIn;
    const y3 = Math.sin(a0) * rIn;
    return [
      `M ${x0.toFixed(2)} ${y0.toFixed(2)}`,
      `A ${rOut} ${rOut} 0 ${largeArc} 1 ${x1.toFixed(2)} ${y1.toFixed(2)}`,
      `L ${x2.toFixed(2)} ${y2.toFixed(2)}`,
      `A ${rIn} ${rIn} 0 ${largeArc} 0 ${x3.toFixed(2)} ${y3.toFixed(2)}`,
      'Z'
    ].join(' ');
  }

  function svgEl(tag, attrs = {}) {
    const el = document.createElementNS(SVG_NS, tag);
    for (const [k, v] of Object.entries(attrs)) {
      el.setAttribute(k, String(v));
    }
    return el;
  }

  function drawIconGroup(iconKey, x, y, size, color) {
    const g = svgEl('g', {
      transform: `translate(${(x - size / 2).toFixed(2)}, ${(y - size / 2).toFixed(2)}) scale(${(size / 24).toFixed(3)})`,
      fill: 'none',
      stroke: color,
      'stroke-width': '1.7',
      'stroke-linecap': 'round',
      'stroke-linejoin': 'round'
    });
    g.innerHTML = ICONS[iconKey] || ICONS.spark;
    return g;
  }

  // --- Hero Interactive 3-Ring Liquid Glass Wheel Controller ---
  const wheelSvg = document.getElementById('prismWheelSvg');
  const ring1Layer = document.getElementById('ring1Layer');
  const ring2Layer = document.getElementById('ring2Layer');
  const ring3Layer = document.getElementById('ring3Layer');
  const hubLayer = document.getElementById('hubLayer');
  const telemetryReadout = document.getElementById('telemetryReadout');
  const stageHud = document.getElementById('stageHud');
  const stageHudDot = document.getElementById('stageHudDot');
  const stageHudText = document.getElementById('stageHudText');

  const R_HUB = 38;
  const R1_OUT = 122;
  const R2_IN = 130;
  const R2_OUT = 192;
  const R3_IN = 200;
  const R3_OUT = 250;

  let currentPresetKey = 'global';
  let activeR1 = 0; // Start with 12 o'clock selected so the concentric interaction reads immediately
  let activeR2 = null;
  let activeR3 = null;
  let hideWheelText = false;
  let hudTimer = null;
  let demoTimer = null;

  function showHud(text, color = '#1D6BF3') {
    stageHudText.textContent = text;
    stageHudDot.style.backgroundColor = color;
    stageHud.hidden = false;
    clearTimeout(hudTimer);
    hudTimer = setTimeout(() => {
      stageHud.hidden = true;
    }, 2400);
  }

  function getRing2Span(parentIdx, count, childrenCount) {
    const parentMid = sliceCenterDeg(parentIdx, count);
    const totalSpan = Math.min(148, Math.max(96, childrenCount * 36));
    return {
      start: parentMid - totalSpan / 2,
      end: parentMid + totalSpan / 2
    };
  }

  function getRing3Span(r2Start, r2End, r2Idx, r2Count, childrenCount) {
    const r2Step = (r2End - r2Start) / r2Count;
    const parentMid = r2Start + (r2Idx + 0.5) * r2Step;
    const totalSpan = Math.min(108, Math.max(78, childrenCount * 32));
    return {
      start: parentMid - totalSpan / 2,
      end: parentMid + totalSpan / 2
    };
  }

  function renderWheel(pointerDeg = 0) {
    const preset = WHEEL_PRESETS[currentPresetKey];
    const items = preset.items;
    const count = items.length;
    const step = 360 / count;

    ring1Layer.innerHTML = '';
    ring2Layer.innerHTML = '';
    ring3Layer.innerHTML = '';
    hubLayer.innerHTML = '';

    // 1. Ring 1 Base Disc
    ring1Layer.appendChild(svgEl('circle', {
      cx: 0, cy: 0, r: R1_OUT,
      fill: 'url(#glassBaseGrad)',
      stroke: 'rgba(15, 23, 42, 0.13)',
      'stroke-width': '1.2'
    }));

    // Ring 1 Active Highlight Wedge
    if (activeR1 !== null && items[activeR1]) {
      const mid = sliceCenterDeg(activeR1, count);
      ring1Layer.appendChild(svgEl('path', {
        d: annularSectorPath(R_HUB + 2, R1_OUT - 1.5, mid - step / 2, mid + step / 2),
        fill: 'url(#activePrismGrad)'
      }));
    }

    // Ring 1 Hairline Dividers & Sector Content
    for (let i = 0; i < count; i++) {
      const boundary = degToRad(sliceCenterDeg(i, count) - step / 2);
      ring1Layer.appendChild(svgEl('line', {
        x1: (Math.cos(boundary) * (R_HUB + 3)).toFixed(2),
        y1: (Math.sin(boundary) * (R_HUB + 3)).toFixed(2),
        x2: (Math.cos(boundary) * (R1_OUT - 2)).toFixed(2),
        y2: (Math.sin(boundary) * (R1_OUT - 2)).toFixed(2),
        stroke: 'rgba(15, 23, 42, 0.08)',
        'stroke-width': '1'
      }));

      const item = items[i];
      const isSel = activeR1 === i;
      const midRad = degToRad(sliceCenterDeg(i, count));
      const midR = (R_HUB + R1_OUT) * 0.51;
      const cx = Math.cos(midRad) * midR;
      const cy = Math.sin(midRad) * midR;
      const fg = isSel ? '#FFFFFF' : '#0F172A';
      const iconFg = isSel ? '#FFFFFF' : '#334155';

      ring1Layer.appendChild(drawIconGroup(item.icon, cx, hideWheelText ? cy : cy - 8, hideWheelText ? 22 : 17, iconFg));
      if (!hideWheelText) {
        const label = svgEl('text', {
          x: cx.toFixed(2),
          y: (cy + 14).toFixed(2),
          'text-anchor': 'middle',
          fill: fg,
          'font-size': '11',
          'font-weight': isSel ? '600' : '500'
        });
        label.textContent = item.children ? `${item.title} ▸` : item.title;
        ring1Layer.appendChild(label);
      }
    }

    // 2. Ring 2 Concentric Crescent Arc Band
    const parentItem = activeR1 !== null ? items[activeR1] : null;
    if (parentItem && parentItem.children && parentItem.children.length > 0) {
      const r2Items = parentItem.children;
      const span = getRing2Span(activeR1, count, r2Items.length);
      const r2Step = (span.end - span.start) / r2Items.length;

      const g2 = svgEl('g', { filter: 'url(#arcShadow)' });
      g2.appendChild(svgEl('path', {
        d: annularSectorPath(R2_IN, R2_OUT, span.start, span.end),
        fill: 'url(#ring2Grad)',
        stroke: 'rgba(15, 23, 42, 0.13)',
        'stroke-width': '1.1'
      }));

      for (let j = 0; j < r2Items.length; j++) {
        const s0 = span.start + j * r2Step;
        const s1 = s0 + r2Step;
        const midRad = degToRad((s0 + s1) / 2);
        const isSel = activeR2 === j;

        if (isSel) {
          g2.appendChild(svgEl('path', {
            d: annularSectorPath(R2_IN + 1.5, R2_OUT - 1.5, s0 + 0.6, s1 - 0.6),
            fill: 'url(#activePrismGrad)'
          }));
        }
        if (j > 0) {
          const bRad = degToRad(s0);
          g2.appendChild(svgEl('line', {
            x1: (Math.cos(bRad) * (R2_IN + 4)).toFixed(2),
            y1: (Math.sin(bRad) * (R2_IN + 4)).toFixed(2),
            x2: (Math.cos(bRad) * (R2_OUT - 4)).toFixed(2),
            y2: (Math.sin(bRad) * (R2_OUT - 4)).toFixed(2),
            stroke: 'rgba(15, 23, 42, 0.08)',
            'stroke-width': '1'
          }));
        }

        const midR = (R2_IN + R2_OUT) * 0.5;
        const cx = Math.cos(midRad) * midR;
        const cy = Math.sin(midRad) * midR;
        const child = r2Items[j];
        g2.appendChild(drawIconGroup(child.icon, cx, hideWheelText ? cy : cy - 7, hideWheelText ? 20 : 15, isSel ? '#FFFFFF' : '#334155'));

        if (!hideWheelText) {
          const txt = svgEl('text', {
            x: cx.toFixed(2),
            y: (cy + 13).toFixed(2),
            'text-anchor': 'middle',
            fill: isSel ? '#FFFFFF' : '#0F172A',
            'font-size': '10.5',
            'font-weight': isSel ? '600' : '500'
          });
          txt.textContent = child.children ? `${child.title} ▸` : child.title;
          g2.appendChild(txt);
        }
      }
      ring2Layer.appendChild(g2);

      // 3. Ring 3 Outer Concentric Crescent Arc Band
      const r2Selected = activeR2 !== null ? r2Items[activeR2] : null;
      if (r2Selected && r2Selected.children && r2Selected.children.length > 0) {
        const r3Items = r2Selected.children;
        const span3 = getRing3Span(span.start, span.end, activeR2, r2Items.length, r3Items.length);
        const r3Step = (span3.end - span3.start) / r3Items.length;

        const g3 = svgEl('g', { filter: 'url(#arcShadow)' });
        g3.appendChild(svgEl('path', {
          d: annularSectorPath(R3_IN, R3_OUT, span3.start, span3.end),
          fill: 'url(#ring2Grad)',
          stroke: 'rgba(15, 23, 42, 0.13)',
          'stroke-width': '1.1'
        }));

        for (let k = 0; k < r3Items.length; k++) {
          const s0 = span3.start + k * r3Step;
          const s1 = s0 + r3Step;
          const midRad = degToRad((s0 + s1) / 2);
          const isSel = activeR3 === k;

          if (isSel) {
            g3.appendChild(svgEl('path', {
              d: annularSectorPath(R3_IN + 1.5, R3_OUT - 1.5, s0 + 0.6, s1 - 0.6),
              fill: 'url(#activePrismGrad)'
            }));
          }
          if (k > 0) {
            const bRad = degToRad(s0);
            g3.appendChild(svgEl('line', {
              x1: (Math.cos(bRad) * (R3_IN + 4)).toFixed(2),
              y1: (Math.sin(bRad) * (R3_IN + 4)).toFixed(2),
              x2: (Math.cos(bRad) * (R3_OUT - 4)).toFixed(2),
              y2: (Math.sin(bRad) * (R3_OUT - 4)).toFixed(2),
              stroke: 'rgba(15, 23, 42, 0.08)',
              'stroke-width': '1'
            }));
          }

          const midR = (R3_IN + R3_OUT) * 0.5;
          const cx = Math.cos(midRad) * midR;
          const cy = Math.sin(midRad) * midR;
          const leaf = r3Items[k];
          g3.appendChild(drawIconGroup(leaf.icon, cx, hideWheelText ? cy : cy - 6, hideWheelText ? 18 : 14, isSel ? '#FFFFFF' : '#334155'));
          if (!hideWheelText) {
            const txt = svgEl('text', {
              x: cx.toFixed(2),
              y: (cy + 12).toFixed(2),
              'text-anchor': 'middle',
              fill: isSel ? '#FFFFFF' : '#0F172A',
              'font-size': '10',
              'font-weight': isSel ? '600' : '500'
            });
            txt.textContent = leaf.title;
            g3.appendChild(txt);
          }
        }
        ring3Layer.appendChild(g3);
      }
    }

    // 4. Center Optical Glass Hub
    hubLayer.appendChild(svgEl('circle', {
      cx: 0, cy: 0, r: R_HUB,
      fill: '#FFFFFF',
      stroke: activeR1 !== null ? '#1D6BF3' : 'rgba(15, 23, 42, 0.16)',
      'stroke-width': '1.6'
    }));

    if (preset.useAppIcon) {
      hubLayer.appendChild(svgEl('image', {
        href: 'assets/app-icon.png',
        x: -24, y: -24, width: 48, height: 48
      }));
    } else {
      hubLayer.appendChild(drawIconGroup(preset.hubIcon || 'globe', 0, -6, 18, '#1D6BF3'));
      const hubTxt = svgEl('text', {
        x: 0, y: 17,
        'text-anchor': 'middle',
        fill: '#475569',
        'font-size': '10',
        'font-weight': '600'
      });
      hubTxt.textContent = preset.hubLabel;
      hubLayer.appendChild(hubTxt);
    }

    // Update Signature Polar Telemetry Readout
    const clockDeg = Math.round(normalizeDeg(pointerDeg));
    let activeTitle = '中心死区';
    let ringLabel = '中心';
    if (activeR3 !== null && parentItem?.children?.[activeR2]?.children?.[activeR3]) {
      ringLabel = '第 3 环';
      activeTitle = parentItem.children[activeR2].children[activeR3].title;
    } else if (activeR2 !== null && parentItem?.children?.[activeR2]) {
      ringLabel = '第 2 环';
      activeTitle = parentItem.children[activeR2].title;
    } else if (activeR1 !== null && items[activeR1]) {
      ringLabel = '第 1 环';
      activeTitle = items[activeR1].title;
    }
    telemetryReadout.textContent = `${String(clockDeg).padStart(3, '0')}° · ${ringLabel} · ${activeTitle}`;
  }

  function svgPointFromEvent(ev) {
    const rect = wheelSvg.getBoundingClientRect();
    const x = ((ev.clientX - rect.left) / rect.width) * 536 - 268;
    const y = ((ev.clientY - rect.top) / rect.height) * 536 - 282;
    return { x, y };
  }

  function angleInArc(angleDeg, startDeg, endDeg) {
    const span = endDeg - startDeg;
    const delta = normalizeDeg(angleDeg - startDeg);
    return delta <= span ? delta : -1;
  }

  function handlePointerMove(ev) {
    if (demoTimer) {
      clearInterval(demoTimer);
      demoTimer = null;
    }
    const { x, y } = svgPointFromEvent(ev);
    const dist = Math.hypot(x, y);
    const rawDeg = (Math.atan2(y, x) * 180) / Math.PI; // -180..180, -90 is 12 o'clock
    const clockDeg = normalizeDeg(rawDeg + 90); // 0 is 12 o'clock, clockwise

    const preset = WHEEL_PRESETS[currentPresetKey];
    const items = preset.items;
    const count = items.length;
    const step = 360 / count;

    if (dist < R_HUB) {
      activeR1 = null;
      activeR2 = null;
      activeR3 = null;
      renderWheel(clockDeg);
      return;
    }

    // Check Ring 3 first if Ring 2 submenu is open
    const curR1 = activeR1 !== null ? items[activeR1] : null;
    if (dist >= R3_IN - 4 && curR1?.children && activeR2 !== null && curR1.children[activeR2]?.children) {
      const span2 = getRing2Span(activeR1, count, curR1.children.length);
      const r3Items = curR1.children[activeR2].children;
      const span3 = getRing3Span(span2.start, span2.end, activeR2, curR1.children.length, r3Items.length);
      const delta3 = angleInArc(rawDeg, span3.start, span3.end);
      if (delta3 >= 0) {
        activeR3 = Math.min(r3Items.length - 1, Math.floor(delta3 / ((span3.end - span3.start) / r3Items.length)));
        renderWheel(clockDeg);
        return;
      }
    }

    // Check Ring 2 with Safe Steering Corridor protection
    if (dist >= R2_IN - 4 && curR1?.children) {
      const r2Items = curR1.children;
      const span2 = getRing2Span(activeR1, count, r2Items.length);
      const delta2 = angleInArc(rawDeg, span2.start, span2.end);
      if (delta2 >= 0) {
        activeR2 = Math.min(r2Items.length - 1, Math.floor(delta2 / ((span2.end - span2.start) / r2Items.length)));
        if (!r2Items[activeR2].children) activeR3 = null;
        renderWheel(clockDeg);
        return;
      }
    }

    // Ring 1 selection (with outermost infinite wedge for leaf slices)
    const idx1 = Math.floor(normalizeDeg(clockDeg + step / 2) / step) % count;
    if (dist <= R1_OUT + 8 || !curR1?.children) {
      if (activeR1 !== idx1) {
        activeR1 = idx1;
        activeR2 = null;
        activeR3 = null;
      } else if (dist <= R1_OUT + 4) {
        activeR2 = null;
        activeR3 = null;
      }
    }
    renderWheel(clockDeg);
  }

  function handlePointerClick() {
    const preset = WHEEL_PRESETS[currentPresetKey];
    const r1 = activeR1 !== null ? preset.items[activeR1] : null;
    if (!r1) return;
    if (activeR3 !== null && r1.children?.[activeR2]?.children?.[activeR3]) {
      const leaf = r1.children[activeR2].children[activeR3];
      showHud(leaf.feedback || `已执行 ${leaf.title}`, leaf.swatch || '#1D6BF3');
      return;
    }
    if (activeR2 !== null && r1.children?.[activeR2]) {
      const node = r1.children[activeR2];
      if (!node.children) {
        showHud(node.feedback || `已执行 ${node.title}`, node.swatch || '#1D6BF3');
      }
      return;
    }
    if (!r1.children) {
      showHud(r1.feedback || `已执行 ${r1.title}`, r1.swatch || '#1D6BF3');
    } else {
      showHud(`划向外圈弧带即可选择「${r1.title}」子项`, '#1D6BF3');
    }
  }

  wheelSvg.addEventListener('pointermove', handlePointerMove);
  wheelSvg.addEventListener('click', handlePointerClick);

  // Context Preset Tabs inside Hero Stage
  document.querySelectorAll('.stage-tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      document.querySelectorAll('.stage-tab').forEach((t) => {
        t.classList.remove('is-active');
        t.setAttribute('aria-selected', 'false');
      });
      tab.classList.add('is-active');
      tab.setAttribute('aria-selected', 'true');
      currentPresetKey = tab.dataset.preset;
      activeR1 = 0;
      activeR2 = null;
      activeR3 = null;
      renderWheel(0);
    });
  });

  // Guided Auto Demo Sequence button
  document.getElementById('demoCycleBtn').addEventListener('click', () => {
    clearInterval(demoTimer);
    currentPresetKey = 'global';
    document.querySelectorAll('.stage-tab').forEach((t) => {
      const active = t.dataset.preset === 'global';
      t.classList.toggle('is-active', active);
      t.setAttribute('aria-selected', String(active));
    });
    const steps = [
      () => { activeR1 = 0; activeR2 = null; activeR3 = null; renderWheel(0); },
      () => { activeR1 = 0; activeR2 = 0; activeR3 = null; renderWheel(315); },
      () => { activeR1 = 0; activeR2 = 3; activeR3 = null; renderWheel(45); },
      () => { activeR1 = 0; activeR2 = 3; activeR3 = 1; renderWheel(52); showHud('已复制屏幕色值 #1D6BF3', '#1D6BF3'); }
    ];
    let s = 0;
    steps[0]();
    demoTimer = setInterval(() => {
      s += 1;
      if (s >= steps.length) {
        clearInterval(demoTimer);
        demoTimer = null;
        return;
      }
      steps[s]();
    }, 950);
  });

  // Initial Hero Render
  renderWheel(0);

  // --- Section 2: Architecture Ring Highlighting ---
  const archMetrics = {
    1: '死区 26pt · 1 环 108pt · ±4° 角度滞回防抖',
    2: '安全走廊动态锁定 · 跨扇斜滑零误触塌缩',
    3: '外圈 3 环半径 ∞ · 依据菲茨定律盲操必中'
  };
  const archMetricLabel = document.getElementById('archMetricLabel');
  document.querySelectorAll('.arch-item').forEach((item) => {
    item.addEventListener('click', () => {
      document.querySelectorAll('.arch-item').forEach((el) => el.classList.remove('is-active'));
      item.classList.add('is-active');
      const ring = item.dataset.ringFocus;
      archMetricLabel.textContent = archMetrics[ring] || archMetrics[1];
    });
  });

  // --- Section 3: Context-Aware App Preview Gallery ---
  const CONTEXT_DETAILS = {
    office: {
      title: '办公与学术全能盘',
      sub: '无需安装额外插件，内置零依赖 Word 排版、格式转换与离线识字',
      meta: '6 个高频工作流',
      slices: [
        { name: 'Word 一键排版', desc: '3.7cm 页边距 · 28pt 行距' },
        { name: '导出 PDF', desc: 'Pages / LibreOffice 无损导出' },
        { name: '批量转图', desc: 'PNG / JPG / WebP 离线批处理' },
        { name: '批量解压', desc: '自动建同名独立文件夹' },
        { name: '截图 OCR', desc: 'Apple Vision 中英离线识别' },
        { name: '合并压缩 PDF', desc: '原生 PDFKit 秒级合并' }
      ],
      demoType: 'word'
    },
    designer: {
      title: '设计师灵感与 Pro 工作盘',
      sub: '灵感网页一键直达与专业修图工具无缝衔接，不打断创作心流',
      meta: '网页直达 + 取色器',
      slices: [
        { name: '小红书 / 站酷', desc: '一级弧带直达常用灵感库' },
        { name: 'Behance / 花瓣', desc: '一键在浏览器前台唤起' },
        { name: '屏幕取色器', desc: '自动复制 #HEX 并弹色块提示' },
        { name: 'Affinity / Figma', desc: '二级应用组随划随切' },
        { name: '自定义 SVG', desc: '直接粘贴矢量代码作扇区图标' },
        { name: '8,000+ 系统图标', desc: '内置完整 SF Symbols 检索' }
      ],
      demoType: 'swatches'
    },
    ai: {
      title: 'Antigravity 与 ChatGPT 效率盘',
      sub: '把高频提示词与文本清洗收进指尖，选中任意文字直接触发连招',
      meta: '宏指令 + 文本清洗',
      slices: [
        { name: '净复制清洗', desc: '清理 PDF 断行与多余空格' },
        { name: '解释选中代码', desc: '自动复制并发送提示词模板' },
        { name: '润色与翻译', desc: '选中段落即刻改写输出' },
        { name: '剪贴板历史', desc: '动态弧带展开最近 6 条记录' },
        { name: '最近文件组', desc: '实时读取桌面与下载目录' },
        { name: '多步宏连招', desc: '串联快捷键、延迟与文本注入' }
      ],
      demoType: 'macro'
    },
    browser: {
      title: 'Safari 与 Chrome 浏览盘',
      sub: '采用底层会话事件注入与 18ms 键程分离，确保所有浏览器稳定响应',
      meta: 'Safari · Chrome · Arc',
      slices: [
        { name: '新建标签页', desc: '⌘ T · 即刻打开空白标签' },
        { name: '刷新页面', desc: '⌘ R · 强制重载当前网页' },
        { name: '恢复关闭页', desc: '⇧ ⌘ T · 找回误关标签' },
        { name: '聚焦地址栏', desc: '⌘ L · 快速输入网址' },
        { name: '划词搜索', desc: '自动提取选中文本并检索' },
        { name: '分屏对照阅读', desc: '一键贴合屏幕左半侧' }
      ],
      demoType: 'shortcuts'
    }
  };

  const contextPreview = document.getElementById('contextPreview');
  let wordFormatted = true;

  function renderContextPreview(key) {
    const data = CONTEXT_DETAILS[key];
    let demoHtml = '';

    if (data.demoType === 'word') {
      demoHtml = `
        <div class="ctx-demo-box">
          <div class="ctx-demo-bar">
            <span>实机效果预览：Word 学术规范自动排版</span>
            <button class="ctx-toggle-btn" type="button" id="toggleWordDemo">
              ${wordFormatted ? '查看排版前原稿' : '一键应用学校规范排版'}
            </button>
          </div>
          <div class="word-mock ${wordFormatted ? 'is-formatted' : 'is-messy'}">
            <div class="word-h">第一章 面向桌面交互的径向菜单效率研究</div>
            <p class="word-p">在高频多窗口办公环境中，传统顶部菜单层级往往需要长距离指针移动与多次点击确认。</p>
            <p class="word-p">通过将常用命令收纳至指针周围的同心弧带，可显著缩短单次操作的视觉搜寻路径。</p>
          </div>
        </div>
      `;
    } else if (data.demoType === 'swatches') {
      demoHtml = `
        <div class="ctx-demo-box">
          <div class="ctx-demo-bar">
            <span>原生屏幕取色器输出示例（点击可复制色值）</span>
            <span class="mono-meta" id="swatchCopyState">NSColorSampler</span>
          </div>
          <div class="swatch-row">
            <button class="swatch-chip" type="button" data-hex="#1D6BF3"><span class="swatch-dot" style="background:#1D6BF3"></span>#1D6BF3</button>
            <button class="swatch-chip" type="button" data-hex="#0F766E"><span class="swatch-dot" style="background:#0F766E"></span>#0F766E</button>
            <button class="swatch-chip" type="button" data-hex="#6B4CE6"><span class="swatch-dot" style="background:#6B4CE6"></span>#6B4CE6</button>
            <button class="swatch-chip" type="button" data-hex="#E11D48"><span class="swatch-dot" style="background:#E11D48"></span>#E11D48</button>
          </div>
        </div>
      `;
    } else if (data.demoType === 'macro') {
      demoHtml = `
        <div class="ctx-demo-box">
          <div class="ctx-demo-bar">
            <span>单次划动自动串联多步动作</span>
            <span class="mono-meta">Macro Runner</span>
          </div>
          <div class="swatch-row">
            <span class="swatch-chip">1. ⌘C 读取选中内容</span>
            <span class="swatch-chip">2. 清洗 PDF 断行</span>
            <span class="swatch-chip">3. 唤起 Antigravity</span>
            <span class="swatch-chip">4. ⌘V 注入上下文</span>
          </div>
        </div>
      `;
    } else {
      demoHtml = `
        <div class="ctx-demo-box">
          <div class="ctx-demo-bar">
            <span>底层事件通道保障浏览器 100% 响应</span>
            <span class="mono-meta">cgAnnotatedSessionEventTap · 18ms</span>
          </div>
          <div class="swatch-row">
            <span class="swatch-chip"><kbd class="keycap">⌘T</kbd> 新建标签</span>
            <span class="swatch-chip"><kbd class="keycap">⌘R</kbd> 刷新页面</span>
            <span class="swatch-chip"><kbd class="keycap">⇧⌘T</kbd> 恢复误关</span>
          </div>
        </div>
      `;
    }

    contextPreview.innerHTML = `
      <div>
        <div class="ctx-preview-top">
          <div>
            <h3>${data.title}</h3>
            <p>${data.sub}</p>
          </div>
          <span class="mono-meta">${data.meta}</span>
        </div>
        <div class="ctx-slice-grid" style="margin-top:20px">
          ${data.slices.map((s) => `
            <div class="ctx-slice-cell">
              <strong>${s.name}</strong>
              <span>${s.desc}</span>
            </div>
          `).join('')}
        </div>
      </div>
      ${demoHtml}
    `;

    const toggleBtn = document.getElementById('toggleWordDemo');
    if (toggleBtn) {
      toggleBtn.addEventListener('click', () => {
        wordFormatted = !wordFormatted;
        renderContextPreview('office');
      });
    }

    contextPreview.querySelectorAll('[data-hex]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const hex = btn.dataset.hex;
        if (navigator.clipboard) navigator.clipboard.writeText(hex).catch(() => {});
        const st = document.getElementById('swatchCopyState');
        if (st) st.textContent = `已复制 ${hex}`;
      });
    });
  }

  document.querySelectorAll('.context-row').forEach((row) => {
    row.addEventListener('click', () => {
      document.querySelectorAll('.context-row').forEach((r) => {
        r.classList.remove('is-active');
        r.setAttribute('aria-selected', 'false');
      });
      row.classList.add('is-active');
      row.setAttribute('aria-selected', 'true');
      renderContextPreview(row.dataset.ctx);
    });
  });
  renderContextPreview('office');

  // --- Section 4: Interactive Window Tiling Mini-Desktop ---
  const miniWindow = document.getElementById('miniWindow');
  const tileCoordReadout = document.getElementById('tileCoordReadout');
  const tileMeta = {
    left: 'x: 0 · w: 50% · h: 100%',
    right: 'x: 50% · w: 50% · h: 100%',
    center: 'x: 12.5% · w: 75% · h: 80%',
    full: 'x: 0 · w: 100% · h: 100%'
  };

  document.querySelectorAll('.tile-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      const mode = btn.dataset.tile;
      document.querySelectorAll('.tile-btn').forEach((b) => b.classList.remove('is-active'));
      btn.classList.add('is-active');
      miniWindow.className = `mini-window is-${mode}`;
      tileCoordReadout.textContent = tileMeta[mode] || tileMeta.left;
    });
  });

  // --- Section 6: Install Drawer & Video Theater Modal ---
  const installGuideBtn = document.getElementById('installGuideBtn');
  const installDrawer = document.getElementById('installDrawer');
  const copyInstallCmd = document.getElementById('copyInstallCmd');
  const installCode = document.getElementById('installCode');

  installGuideBtn.addEventListener('click', () => {
    installDrawer.hidden = !installDrawer.hidden;
  });

  copyInstallCmd.addEventListener('click', () => {
    const cmd = installCode.textContent;
    if (navigator.clipboard) {
      navigator.clipboard.writeText(cmd).catch(() => {});
    }
    copyInstallCmd.textContent = '已复制';
    setTimeout(() => {
      copyInstallCmd.textContent = '复制命令';
    }, 1800);
  });

  const videoModal = document.getElementById('videoModal');
  const promoVideo = document.getElementById('promoVideo');

  function openVideoModal() {
    videoModal.hidden = false;
    document.body.style.overflow = 'hidden';
    promoVideo.currentTime = 0;
    promoVideo.play().catch(() => {});
  }

  function closeVideoModal() {
    promoVideo.pause();
    videoModal.hidden = true;
    document.body.style.overflow = '';
  }

  document.querySelectorAll('[data-open-video]').forEach((el) => {
    el.addEventListener('click', openVideoModal);
    el.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' || e.key === ' ') {
        e.preventDefault();
        openVideoModal();
      }
    });
  });

  document.querySelectorAll('[data-close-video]').forEach((el) => {
    el.addEventListener('click', closeVideoModal);
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !videoModal.hidden) {
      closeVideoModal();
    }
  });

  // Mobile Menu Drawer
  const mobileMenuBtn = document.getElementById('mobileMenuBtn');
  const mobileNavDrawer = document.getElementById('mobileNavDrawer');
  mobileMenuBtn.addEventListener('click', () => {
    const willOpen = mobileNavDrawer.hidden;
    mobileNavDrawer.hidden = !willOpen;
    mobileMenuBtn.setAttribute('aria-expanded', String(willOpen));
  });
  mobileNavDrawer.querySelectorAll('a, button').forEach((el) => {
    el.addEventListener('click', () => {
      mobileNavDrawer.hidden = true;
      mobileMenuBtn.setAttribute('aria-expanded', 'false');
    });
  });
  // Clean Text-Free Reference Shot Mode (?ref=icon|ring1|ring3|tiling)
  // Generates crisp, single-subject, zero-text 16:9 reference frames directly from the live webpage for HappyWan!
  const refMode = new URLSearchParams(window.location.search).get('ref');
  if (refMode) {
    document.body.classList.add('ref-shot-mode');
    const stage = document.createElement('div');
    stage.className = 'ref-studio-stage';

    if (refMode === 'icon') {
      const img = document.createElement('img');
      img.src = 'assets/app-icon.png';
      img.alt = 'PrismWheel AppIcon';
      img.className = 'ref-studio-icon';
      stage.appendChild(img);
    } else if (refMode === 'ring1' || refMode === 'ring3') {
      hideWheelText = true;
      currentPresetKey = 'global';
      if (refMode === 'ring1') {
        // Pure 6-sector Liquid Glass primary wheel (clean single-ring bloom without Ring 2 clutter)
        WHEEL_PRESETS.global.items[0].children = null;
        activeR1 = 0;
        activeR2 = null;
        activeR3 = null;
        wheelSvg.setAttribute('viewBox', '-175 -175 350 350');
      } else {
        // Full 3-ring concentric Liquid Glass crescent bloom
        activeR1 = 0;
        activeR2 = 3;
        activeR3 = 1;
        wheelSvg.setAttribute('viewBox', '-250 -278 520 500');
      }
      renderWheel(refMode === 'ring1' ? 0 : 52);
      stage.appendChild(wheelSvg);
    } else if (refMode === 'tiling') {
      const desk = document.createElement('div');
      desk.className = 'ref-studio-desktop';
      desk.innerHTML = `
        <div class="mini-menubar">
          <div class="traffic-dots"><span></span><span></span><span></span></div>
          <span></span>
        </div>
        <div class="mini-desktop-canvas">
          <div class="mini-window is-left">
            <div class="mini-window-bar"><span></span><span></span><span></span></div>
            <div class="mini-window-body">
              <div class="skel-line w-48"></div>
              <div class="skel-line w-85"></div>
              <div class="skel-line w-72"></div>
              <div class="skel-line w-85"></div>
              <div class="skel-line w-60"></div>
            </div>
          </div>
          <div class="mini-window is-right" style="opacity:0.42;border-style:dashed;border-color:rgba(29,107,243,0.45);background:rgba(29,107,243,0.04);box-shadow:none;">
          </div>
        </div>
      `;
      stage.appendChild(desk);
    }

    document.body.appendChild(stage);
  }

  // --- Bilingual EN / 中文 Toggle for Global Visitors ---
  const i18nDict = {
    zh: {
      watchFilm: '观看短片',
      freeDownload: '免费下载',
      heroKicker: '长按 0.5 秒唤起 · 支持 macOS 14+ & Windows 10/11 · 简体中文 / English',
      heroTitle: '指尖所向，<br>一划即达',
      heroLead: '专为 macOS 液态玻璃时代与 Windows 桌面打造的原生扇形效率轮盘。无需记忆复杂快捷键，单手划动即可展开三级同心弧带，完成应用切换、窗口分屏与办公批量处理。',
      heroDownload: '下载 macOS / Windows 版',
      heroWatch: '观看 38 秒宣传片',
      dlTitle: '把顺手的工具，放在离指尖最近的地方',
      dlSub: 'MIT 开源免费，原生无订阅、无需登录账号。同时支持 macOS（Swift 6）与 Windows（.NET 8 WPF），内置简体中文 / English 双语切换。',
      dlMac: '下载 macOS Universal (.dmg)',
      dlWin: '下载 Windows x64 绿色版 (.zip)',
      dlGuide: 'macOS 首次放行命令',
      dlDrawerHint: 'macOS 拖入「应用程序」后如提示“无法验证开发者”，在终端执行一行命令即可放行（Windows 解压后直接运行 PrismWheel.exe）',
      copyCmd: '复制命令',
      sysReq: '系统要求：macOS 14.0+ (Apple Silicon & Intel，macOS 26+ 原生液态玻璃) · Windows 10 / 11 (x64 绿色免安装)'
    },
    en: {
      watchFilm: 'Watch Film',
      freeDownload: 'Download Free',
      heroKicker: 'Hold 0.5s to Bloom · macOS 14+ & Windows 10/11 · English / 简体中文',
      heroTitle: 'Point. Flick.<br>Done.',
      heroLead: 'A native Liquid Glass radial marking menu for macOS and Windows. Forget tangled hotkeys — flick across 3 concentric rings to switch apps, snap windows, clean text, and automate workflows.',
      heroDownload: 'Download macOS / Windows',
      heroWatch: 'Watch 38s Launch Film',
      dlTitle: 'Keep every workflow a flick away',
      dlSub: 'Open-source (MIT), zero subscription, 100% offline. Built natively with Swift 6 for macOS and .NET 8 WPF for Windows, with instant English / Chinese switching.',
      dlMac: 'Download macOS Universal (.dmg)',
      dlWin: 'Download Windows x64 Portable (.zip)',
      dlGuide: 'macOS Gatekeeper Fix',
      dlDrawerHint: 'If macOS warns about an unverified developer after dragging to Applications, run this once in Terminal (on Windows, simply unzip and run PrismWheel.exe):',
      copyCmd: 'Copy Command',
      sysReq: 'Requirements: macOS 14.0+ (Apple Silicon & Intel; Liquid Glass on macOS 26+) · Windows 10 / 11 (x64 Portable)'
    }
  };

  let currentWebLang = (navigator.language || '').toLowerCase().startsWith('zh') ? 'zh' : 'en';
  const langToggleBtn = document.getElementById('langToggleBtn');

  function applyWebLang(lang) {
    currentWebLang = lang;
    const dict = i18nDict[lang] || i18nDict.zh;
    document.documentElement.lang = lang === 'en' ? 'en' : 'zh-Hans';
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const key = el.getAttribute('data-i18n');
      if (dict[key]) el.textContent = dict[key];
    });
    document.querySelectorAll('[data-i18n-html]').forEach((el) => {
      const key = el.getAttribute('data-i18n-html');
      if (dict[key]) el.innerHTML = dict[key];
    });
    if (langToggleBtn) {
      langToggleBtn.textContent = lang === 'en' ? '简体中文' : 'English';
    }
  }

  if (langToggleBtn) {
    langToggleBtn.addEventListener('click', () => {
      applyWebLang(currentWebLang === 'en' ? 'zh' : 'en');
    });
    applyWebLang(currentWebLang);
  }
})();
