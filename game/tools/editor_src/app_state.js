  const CELL = EditorCore.CELL;
  const doc = new EditorCore.MapDoc(60, 40);
  const KIND_LABEL = EDITOR_ASSETS.kind_labels || {};
  const TABS = EDITOR_ASSETS.tabs;
  const lookup = new Map();
  for (const tab of TABS) for (const item of tab.items) lookup.set(item.id, item);
  let activeTab = TABS[0] ? TABS[0].id : '';
  const itemsOf = (tabId) => (TABS.find((t) => t.id === tabId) || TABS[0] || { items: [] }).items;

  const canvas = document.getElementById('canvas');
  const ctx = canvas.getContext('2d');
  const wrap = document.getElementById('canvasWrap');
  const listEl = document.getElementById('list');
  const errEl = document.getElementById('err');

  let zoom = 1;
  let camX = 0, camY = 0;
  let dragging = null;      // 从左侧拖出的家具
  let moving = null;        // 正在搬动的已放置家具 {prop, offX, offY}
  let selected = null;
  let mouseCell = { x: 0, y: 0 };
  let ghostCell = null;
  let ghostRotation = 0;      // R 键旋转（0/90/180/270）
  let ghostFlipX = false;     // T 键左右镜像
  let ghostFlipY = false;     // Shift+T 上下镜像
  let ghostTint = null;       // 幽灵染色（粘贴带过来的颜色；null = 不染）
  let ghostTintOverride = false; // true = 使用 ghostTint（哪怕是 null），false = 跟随当前染色设置
  let selectedEntryIndex = -1;   // 选中格子里当前轮换到的素材
  let selectedEntryExplicit = false; // 用户点过「选中」面板的某一行（true 时 Ctrl+C 复制该行）
  let clipboardAsset = null;     // Ctrl+C 复制的素材：{item, layer, tint, rotation, flipX, flipY}
  let panning = null;

  // ---------------- 区域画笔 / 湖 / 生成 ----------------
  let tool = 'prop';                 // prop | paint | region | lake | erase
  let activeItem = null;             // 「画笔」工具要画的素材
  const HAND_LAYERS = ['filth', 'grass', 'debris', 'walls', 'trees'];
  const hand = {};
  for (const layer of HAND_LAYERS) hand[layer] = new Map();
  // 染色：墙/门按格存颜色；家具存在 prop.tint 上
  const handTint = { walls: new Map(), terrain: new Map() };
  // 门只有横/竖两种形态；0=横向，1=纵向。墙保持 0。
  const handDoorRotation = new Map();
  let doorRotationLocked = false;
  let tintEnabled = false;
  let tintColor = '#ff6600';
  let biome = 'grassland';
  let brush = 1;   // 1 = 单格；大于 1 是 N×N 笔刷
  let wallAuto = true;             // 同材质墙按四邻自动选变体
  let paint = new Int32Array(doc.width * doc.height).fill(-1);
  let lakeCells = new Set();
  let generated = null;
  let painting = false;
  let selectedCell = null;     // 「选中」工具当前查看的格子
  let paintDrag = null;        // 画笔拖拽：{anchor, axis, cells}
  let selectAnchor = null;     // 区域选择起点
  let selectRect = null;       // {x0,y0,x1,y1} 区域选择（含端点）
  const expandedWallSeries = new Set();  // 左侧墙系列展开状态（默认收起）
  let cellObjects = [];        // 当前格子可删除对象（地基 / 家具 / 植被层）
  let activeRosterGroup = 'ally_npc';  // 右侧单位页签
  let spawnConfig = '';        // 当前要放的单位
  let spawnFaction = 'ally';   // 放置阵营：ally / enemy / neutral / hostile
  let currentWave = 0;         // 出生格放入哪一波（0 = 开局）
  let onlyCurrentWave = false; // 画布上是否只显示当前波的出生格
  const FACTION_LABELS = { ally: '盟友', enemy: '敌人', neutral: '第三方中立', hostile: '第三方敌对' };
  const FACTION_COLORS = { ally: 'rgba(80,160,255,0.9)', enemy: 'rgba(235,80,80,0.9)', neutral: 'rgba(160,170,180,0.9)', hostile: 'rgba(200,90,220,0.9)' };
  // 名册：默认用构建时烘进来的快照；能 fetch 到 data/mapgen/unit_roster.json 时自动换成实时版本
  let UNIT_ROSTER = (typeof UNIT_ROSTER_BAKED !== 'undefined' ? UNIT_ROSTER_BAKED : { units: [] });
  let rosterSource = 'baked';
  const UNIT_ROSTER_BACKUP = () => UNIT_ROSTER.units;
  const genCanvas = document.createElement('canvas');
  const BIOME_LABELS = {
    snow: '雪原', desert: '沙漠', grassland: '草原', jungle: '丛林',
    forest: '森林', city: '城市', indoor: '室内', water: '水域', ruins: '废墟',
  };
  const BIOME_COLORS = {
    snow: '#dfe9f2', desert: '#d8b878', grassland: '#8fbf6a', jungle: '#5f8f52',
    forest: '#3f6b3a', city: '#9aa3ad', indoor: '#c9c3b5', water: '#3d7ea6', ruins: '#8a7a63',
  };
  const BIOME_IDS = Object.keys(BIOME_LABELS);

  const IMG = new Map();
  // 视觉尺寸：树这种「逻辑 1 格、视觉 2×2」的素材按格心对齐、画满 2×2
  // 每个 piece 是「一格」的贴图（32×32），按自身像素尺寸换算成格子数再画；
  // 多格家具绝不能把每一片都拉伸到整件家具的 visual 尺寸（2×1 的床会被画成两块重叠的大白条）。
  function itemPieceRects(item, cellX, cellY, size) {
    return EditorRender.pieceRects(
      item, cellX, cellY, size, CELL,
      (file) => {
        const img = imageOf(file);
        return { w: img.naturalWidth, h: img.naturalHeight };
      },
      cellToScreen
    );
  }

  // 门在画布/预览里应该用的贴图：原始素材 + 记录下来的朝向（0 = 横，1 = 竖）
  function doorDrawItemFor(item, index) {
    if (!isDoorItem(item)) return item;
    const rotation = handDoorRotation.get(index) || 0;
    if (!rotation) return item;
    return EditorCore.rotateItem(item, rotation);
  }

  // 镜像：把整件物件的包围盒中心当轴翻转（贴图与分片位置一起翻，2×1 家具才不会错位）
  function withMirror(targetCtx, rects, flipX, flipY, drawBody) {
    if (!flipX && !flipY) { drawBody(); return; }
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for (const rect of rects) {
      minX = Math.min(minX, rect.sx);
      minY = Math.min(minY, rect.sy);
      maxX = Math.max(maxX, rect.sx + rect.w);
      maxY = Math.max(maxY, rect.sy + rect.h);
    }
    const cx = (minX + maxX) / 2;
    const cy = (minY + maxY) / 2;
    targetCtx.save();
    targetCtx.translate(cx, cy);
    targetCtx.scale(flipX ? -1 : 1, flipY ? -1 : 1);
    targetCtx.translate(-cx, -cy);
    drawBody();
    targetCtx.restore();
  }

  function drawItemVisual(targetCtx, item, cellX, cellY, size, flipX, flipY) {
    const rects = itemPieceRects(item, cellX, cellY, size);
    withMirror(targetCtx, rects, !!flipX, !!flipY, () => {
      for (const rect of rects) {
        const img = imageOf(rect.file);
        if (!img.complete || img.naturalWidth === 0) continue;
        if (rect.angle) {
          targetCtx.save();
          targetCtx.translate(rect.sx + rect.w / 2, rect.sy + rect.h / 2);
          targetCtx.rotate(rect.angle * Math.PI / 180);
          targetCtx.drawImage(img, -rect.w / 2, -rect.h / 2, rect.w, rect.h);
          targetCtx.restore();
        } else {
          targetCtx.drawImage(img, rect.sx, rect.sy, rect.w, rect.h);
        }
      }
    });
  }

  // 染色贴图：source-atop 只给素材不透明像素上色（墙/家具/地面通用）
  const TINT_CACHE = new Map();
  function tintedImage(file, color) {
    const rawFile = String(file).replace(/^res:\/\//, '');
    const key = rawFile + '|' + color;
    if (TINT_CACHE.has(key)) return TINT_CACHE.get(key);
    const img = imageOf(rawFile);
    if (!img.complete || img.naturalWidth === 0) return null;
    const surface = document.createElement('canvas');
    surface.width = img.naturalWidth;
    surface.height = img.naturalHeight;
    const g = surface.getContext('2d');
    g.drawImage(img, 0, 0);
    g.globalCompositeOperation = 'source-atop';
    g.fillStyle = color;
    g.fillRect(0, 0, surface.width, surface.height);
    TINT_CACHE.set(key, surface);
    return surface;
  }

  // 半透明染色层：按分片矩形铺色，不改变原贴图
  function drawTintOverlay(targetCtx, color, item, cellX, cellY, size, flipX, flipY) {
    if (!color) return;
    const rects = itemPieceRects(item, cellX, cellY, size);
    withMirror(targetCtx, rects, !!flipX, !!flipY, () => {
      for (const rect of rects) {
        const tinted = tintedImage(rect.file, color);
        if (!tinted) continue;
        targetCtx.save();
        targetCtx.globalAlpha = 0.55;
        if (rect.angle) {
          targetCtx.translate(rect.sx + rect.w / 2, rect.sy + rect.h / 2);
          targetCtx.rotate(rect.angle * Math.PI / 180);
          targetCtx.drawImage(tinted, -rect.w / 2, -rect.h / 2, rect.w, rect.h);
        } else {
          targetCtx.drawImage(tinted, rect.sx, rect.sy, rect.w, rect.h);
        }
        targetCtx.restore();
      }
    });
  }

  function drawTerrainTint(targetCtx, color, x, y, size) {
    const name = generated && generated.terrainNames ? generated.terrainNames[y * doc.width + x] : null;
    if (!name || !color) return;
    const tinted = tintedImage('assets/tiles/' + name + '.png', color);
    if (!tinted) return;
    const [sx, sy] = cellToScreen(x, y);
    targetCtx.save();
    targetCtx.globalAlpha = 0.55;
    targetCtx.drawImage(tinted, sx, sy, size, size);
    targetCtx.restore();
  }

  function imageOf(file) {
    if (IMG.has(file)) return IMG.get(file);
    const img = new Image();
    img.src = '../' + file;
    IMG.set(file, img);
    return img;
  }
  for (const tab of TABS) for (const item of tab.items) for (const piece of item.pieces) imageOf(piece.file);

  function say(message) {
    errEl.textContent = message || '';
  }

  // ---------------------------------------------------------------- 渲染
  function resizeCanvas() {
    const rect = wrap.getBoundingClientRect();
    canvas.width = Math.max(1, Math.floor(rect.width));
    canvas.height = Math.max(1, Math.floor(rect.height));
  }

  function cellToScreen(x, y) {
    return [Math.round((x * CELL - camX) * zoom), Math.round((y * CELL - camY) * zoom)];
  }
  function screenToCell(px, py) {
    return {
      x: Math.floor((px / zoom + camX) / CELL),
      y: Math.floor((py / zoom + camY) / CELL),
    };
  }

  function draw() {
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.fillStyle = '#0d1015';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    const size = CELL * zoom;
    const startX = Math.floor(camX / CELL);
    const startY = Math.floor(camY / CELL);
    const endX = Math.ceil((camX + canvas.width / zoom) / CELL);
    const endY = Math.ceil((camY + canvas.height / zoom) / CELL);

    // 地图范围底色
    const [ox, oy] = cellToScreen(0, 0);
    ctx.fillStyle = '#171c24';
    ctx.fillRect(ox, oy, doc.width * size, doc.height * size);

    // 网格
    ctx.strokeStyle = 'rgba(255,255,255,0.055)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (let x = Math.max(0, startX); x <= Math.min(doc.width, endX); x++) {
      const [sx] = cellToScreen(x, 0);
      ctx.moveTo(sx + .5, oy);
      ctx.lineTo(sx + .5, oy + doc.height * size);
    }
    for (let y = Math.max(0, startY); y <= Math.min(doc.height, endY); y++) {
      const [, sy] = cellToScreen(0, y);
      ctx.moveTo(ox, sy + .5);
      ctx.lineTo(ox + doc.width * size, sy + .5);
    }
    ctx.stroke();

    // 生成出来的地图：**按屏幕尺度直接画可见区域**（真实贴图，不做小图放大）
    if (generated) {
      ctx.imageSmoothingEnabled = false;
      const x0 = Math.max(0, startX), x1 = Math.min(doc.width, endX);
      const y0 = Math.max(0, startY), y1 = Math.min(doc.height, endY);
      const showOverlay = document.getElementById('showOverlay').checked;
      // 分层绘制：先铺满所有地形，再画草/碎石，最后画树。
      // 单格循环里画树会被相邻格的后续地形覆盖（2×2 的树就被地板切掉一个角）。
      for (let y = y0; y < y1; y++) {
        for (let x = x0; x < x1; x++) {
          const i = y * doc.width + x;
          const name = generated.terrainNames[i];
          const [sx, sy] = cellToScreen(x, y);
          if (name) {
            const img = tileImage('assets/tiles/' + name + '.png');
            if (img.complete && img.naturalWidth > 0) ctx.drawImage(img, sx, sy, size, size);
            if (handTint.terrain.has(i)) drawTerrainTint(ctx, handTint.terrain.get(i), x, y, size);
          } else {
            ctx.fillStyle = '#0d1015';
            ctx.fillRect(sx, sy, size, size);
          }
        }
      }
      if (showOverlay) {
        const gimg = tileImage('assets/ui/plant/grass/grassa.png');
        for (let y = y0; y < y1; y++) {
          for (let x = x0; x < x1; x++) {
            if (!generated.grass.cells.has(y * doc.width + x)) continue;
            const [sx, sy] = cellToScreen(x, y);
            if (gimg.complete) ctx.drawImage(gimg, sx, sy, size, size);
          }
        }
        const dimg = tileImage('assets/ui/debris/debrisstone_a.png');
        for (let y = y0; y < y1; y++) {
          for (let x = x0; x < x1; x++) {
            if (!generated.debris.cells.has(y * doc.width + x)) continue;
            const [sx, sy] = cellToScreen(x, y);
            if (dimg.complete) ctx.drawImage(dimg, sx, sy, size, size);
          }
        }
        // 树最后画，并裁在地图矩形内（64×64 会溢出一格）
        const timg = tileImage('assets/ui/plant/treeoak/treeoaka.png');
        const [mapX, mapY] = cellToScreen(0, 0);
        ctx.save();
        ctx.beginPath();
        ctx.rect(mapX, mapY, doc.width * size, doc.height * size);
        ctx.clip();
        if (timg.complete) {
          for (let y = y0; y < y1; y++) {
            for (let x = x0; x < x1; x++) {
              if (!generated.trees.cells.has(y * doc.width + x)) continue;
              const [sx, sy] = cellToScreen(x, y);
              ctx.drawImage(timg, sx - size / 2, sy - size * 1.5, size * 2, size * 2);
            }
          }
        }
        ctx.restore();
      }
    }

    // 地图范围裁剪：树的 64×64 会溢出格心，不裁的话最底一排会画到地图外
    const [mx, my] = cellToScreen(0, 0);
    ctx.save();
    ctx.beginPath();
    ctx.rect(mx, my, doc.width * size, doc.height * size);
    ctx.clip();

    // 手画的区域（半透明色块）与湖
    if (tool === 'region' || tool === 'lake' || tool === 'erase' || painting) {
      for (let i = 0; i < paint.length; i++) {
        if (paint[i] < 0) continue;
        const x = i % doc.width, y = Math.floor(i / doc.width);
        const [sx, sy] = cellToScreen(x, y);
        ctx.fillStyle = (BIOME_COLORS[BIOME_IDS[paint[i]]] || '#888') + '55';
        ctx.fillRect(sx, sy, Math.ceil(size), Math.ceil(size));
      }
      ctx.fillStyle = 'rgba(61,126,166,0.45)';
      for (const i of lakeCells) {
        const x = i % doc.width, y = Math.floor(i / doc.width);
        const [sx, sy] = cellToScreen(x, y);
        ctx.fillRect(sx, sy, Math.ceil(size), Math.ceil(size));
      }
    }

    // 手绘层（污渍 → 草 → 碎石 → 墙 → 树）
    for (const layer of HAND_LAYERS) {
      for (const [index, item] of hand[layer]) {
        const x = index % doc.width, y = Math.floor(index / doc.width);
        // 门的朝向唯一来源是 handDoorRotation（贴图存的是原始素材，这里按朝向旋转后再画）
        const drawItem = layer === 'walls' ? doorDrawItemFor(item, index) : item;
        drawItemVisual(ctx, drawItem, x, y, size, drawItem.flipX, drawItem.flipY);
        if (layer === 'walls' && handTint.walls.has(index)) {
          drawTintOverlay(ctx, handTint.walls.get(index), drawItem, x, y, size, drawItem.flipX, drawItem.flipY);
        }
      }
    }

    // 已放置家具
    for (const prop of doc.props) {
      drawItemVisual(ctx, prop.item, prop.x, prop.y, size, prop.flipX, prop.flipY);
      if (prop.tint) drawTintOverlay(ctx, prop.tint, prop.item, prop.x, prop.y, size, prop.flipX, prop.flipY);
      if (prop === selected) {
        const [sx, sy] = cellToScreen(prop.x, prop.y);
        ctx.strokeStyle = '#4aa3ff';
        ctx.lineWidth = 2;
        ctx.strokeRect(sx + 1, sy + 1, prop.item.w * size - 2, prop.item.h * size - 2);
      }
    }

    // 选中格 / 选中区域高亮
    if (selectRect) {
      const x0 = Math.min(selectRect.x0, selectRect.x1), x1 = Math.max(selectRect.x0, selectRect.x1);
      const y0 = Math.min(selectRect.y0, selectRect.y1), y1 = Math.max(selectRect.y0, selectRect.y1);
      const [rx, ry] = cellToScreen(x0, y0);
      ctx.fillStyle = 'rgba(255,212,121,0.12)';
      ctx.fillRect(rx, ry, (x1 - x0 + 1) * size, (y1 - y0 + 1) * size);
      ctx.strokeStyle = '#ffd479';
      ctx.lineWidth = 2;
      ctx.strokeRect(rx + 1, ry + 1, (x1 - x0 + 1) * size - 2, (y1 - y0 + 1) * size - 2);
    } else if (selectedCell) {
      const [sx, sy] = cellToScreen(selectedCell.x, selectedCell.y);
      ctx.strokeStyle = '#ffd479';
      ctx.lineWidth = 2;
      ctx.strokeRect(sx + 1, sy + 1, size - 2, size - 2);
    }

    // 画笔幽灵：选中墙/门/涂刷素材时，先在鼠标格显示半透明预览
    if (tool === 'paint' && activeItem && !dragging && !moving && !paintDrag) {
      const previewItem = isDoorItem(activeItem)
        ? ghostDoorItemAt(mouseCell.x, mouseCell.y, null)
        : (activeItem.layer === 'walls'
          ? ghostWallItemAt(mouseCell.x, mouseCell.y, activeItem.dir, null)
          : activeItem);
      const [px, py] = cellToScreen(mouseCell.x, mouseCell.y);
      ctx.globalAlpha = 0.5;
      drawItemVisual(ctx, previewItem, mouseCell.x, mouseCell.y, size);
      ctx.globalAlpha = 1;
      const paintTint = ghostTintOverride ? ghostTint : (tintEnabled ? tintColor : null);
      if (paintTint) drawTintOverlay(ctx, paintTint, previewItem, mouseCell.x, mouseCell.y, size);
      ctx.strokeStyle = 'rgba(255,212,121,0.8)';
      ctx.lineWidth = 1;
      ctx.strokeRect(px + 0.5, py + 0.5, size - 1, size - 1);
    }

    // 拖拽幽灵
    const ghost = dragging ? furnitureForRotation(dragging.item, ghostRotation) : (moving ? moving.prop.item : null);
    const gx = dragging && ghostCell ? ghostCell.x : (moving ? moving.prop.x : null);
    const gy = dragging && ghostCell ? ghostCell.y : (moving ? moving.prop.y : null);
    if (ghost && gx !== null) {
      const ghostFlip = moving
        ? { x: moving.prop.flipX, y: moving.prop.flipY }
        : { x: ghostFlipX, y: ghostFlipY };
      ctx.globalAlpha = 0.65;
      drawItemVisual(ctx, ghost, gx, gy, size, ghostFlip.x, ghostFlip.y);
      const ghostTintColor = ghostTintOverride ? ghostTint : (tintEnabled ? tintColor : null);
      if (ghostTintColor) drawTintOverlay(ctx, ghostTintColor, ghost, gx, gy, size, ghostFlip.x, ghostFlip.y);
      // 贴图没加载/被浏览器拦掉时也要让用户看到幽灵：画半透明占位块 + 名字
      const ghostImage = ghost.pieces && ghost.pieces[0] ? imageOf(ghost.pieces[0].file) : null;
      if (!ghostImage || !ghostImage.complete || ghostImage.naturalWidth === 0) {
        const [bx, by] = cellToScreen(gx, gy);
        ctx.fillStyle = 'rgba(74,163,255,0.35)';
        ctx.fillRect(bx + 1, by + 1, ghost.w * size - 2, ghost.h * size - 2);
        ctx.fillStyle = '#eaf2ff';
        ctx.font = Math.max(10, Math.round(size * 0.28)) + 'px sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText((ghost.label || ghost.id || '').slice(0, 8), bx + ghost.w * size / 2, by + ghost.h * size / 2);
      }
      ctx.globalAlpha = 1;
      const verdict = doc.canPlace(ghost, gx, gy, moving ? moving.prop.id : -1);
      const [sx, sy] = cellToScreen(gx, gy);
      ctx.strokeStyle = verdict.ok ? '#4ad67f' : '#ff6b6b';
      ctx.lineWidth = 2;
      ctx.strokeRect(sx + 1, sy + 1, ghost.w * size - 2, ghost.h * size - 2);
    }

    // 出生格标记（蓝=我方、红=敌方）；当前波画白环，非当前波可按开关变暗
    for (const spawn of doc.spawns) {
      const spawnWave = spawn.wave || 0;
      const isCurrentWave = spawnWave === currentWave;
      ctx.globalAlpha = onlyCurrentWave && !isCurrentWave ? 0.18 : 1;
      const [sx, sy] = cellToScreen(spawn.x, spawn.y);
      const radius = Math.max(6, size * 0.3);
      ctx.beginPath();
      ctx.arc(sx + size / 2, sy + size / 2, radius, 0, Math.PI * 2);
      ctx.fillStyle = FACTION_COLORS[spawn.faction || 'ally'] || FACTION_COLORS.ally;
      ctx.fill();
      ctx.fillStyle = '#fff';
      ctx.font = Math.max(9, Math.round(size * 0.3)) + 'px sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(spawn.config.slice(0, 2), sx + size / 2, sy + size / 2);
      if ((spawn.wave || 0) > 0) {
        ctx.fillStyle = '#ffd479';
        ctx.font = Math.max(8, Math.round(size * 0.24)) + 'px sans-serif';
        ctx.fillText('W' + spawn.wave, sx + size / 2, sy + size * 0.16);
      }
      // 中文名：球下方深色小胶囊，低缩放下也能读
      const unitName = unitNameOf(spawn.config);
      ctx.font = Math.max(10, Math.round(size * 0.26)) + 'px sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'top';
      const nameWidth = ctx.measureText(unitName).width;
      const nameX = sx + size / 2 - nameWidth / 2 - 3;
      const nameY = sy + size * 0.6;
      const nameH = Math.max(12, Math.round(size * 0.34));
      ctx.fillStyle = 'rgba(8,12,18,0.78)';
      ctx.beginPath();
      const nameRadius = 3;
      ctx.moveTo(nameX + nameRadius, nameY);
      ctx.lineTo(nameX + nameWidth + 6 - nameRadius, nameY);
      ctx.quadraticCurveTo(nameX + nameWidth + 6, nameY, nameX + nameWidth + 6, nameY + nameRadius);
      ctx.lineTo(nameX + nameWidth + 6, nameY + nameH - nameRadius);
      ctx.quadraticCurveTo(nameX + nameWidth + 6, nameY + nameH, nameX + nameWidth + 6 - nameRadius, nameY + nameH);
      ctx.lineTo(nameX + nameRadius, nameY + nameH);
      ctx.quadraticCurveTo(nameX, nameY + nameH, nameX, nameY + nameH - nameRadius);
      ctx.lineTo(nameX, nameY + nameRadius);
      ctx.quadraticCurveTo(nameX, nameY, nameX + nameRadius, nameY);
      ctx.fill();
      ctx.fillStyle = '#eaf2ff';
      ctx.fillText(unitName, sx + size / 2, nameY + 1);
      // 当前波：白色高亮环（面板/下拉框切换时一眼看出这批属于哪一波）
      if (isCurrentWave) {
        ctx.beginPath();
        ctx.arc(sx + size / 2, sy + size / 2, radius + 3, 0, Math.PI * 2);
        ctx.strokeStyle = '#ffffff';
        ctx.lineWidth = Math.max(1.5, size * 0.06);
        ctx.stroke();
      }
      ctx.globalAlpha = 1;
    }

    ctx.restore();

    // 画笔拖拽预览：整排/整列 + 蓝色格数箭头
    if (paintDrag && paintDrag.cells && paintDrag.cells.length > 0) {
      const dragGhostCells = wallGhostCellsForDrag();
      const dragTint = ghostTintOverride ? ghostTint : (tintEnabled ? tintColor : null);
      for (const cell of paintDrag.cells) {
        if (activeItem && activeItem.layer === 'terrain') {
          const tile = tileImage('assets/tiles/' + activeItem.label + '.png');
          const [px, py] = cellToScreen(cell.x, cell.y);
          if (tile.complete) {
            ctx.globalAlpha = 0.5;
            ctx.drawImage(tile, px, py, size, size);
            ctx.globalAlpha = 1;
          }
        } else if (activeItem) {
          const previewItem = isDoorItem(activeItem)
            ? ghostDoorItemAt(cell.x, cell.y, dragGhostCells)
            : (activeItem.layer === 'walls'
              ? ghostWallItemAt(cell.x, cell.y, activeItem.dir, dragGhostCells)
              : activeItem);
          ctx.globalAlpha = 0.5;
          drawItemVisual(ctx, previewItem, cell.x, cell.y, size);
          ctx.globalAlpha = 1;
          if (dragTint) drawTintOverlay(ctx, dragTint, previewItem, cell.x, cell.y, size);
        }
        const [px2, py2] = cellToScreen(cell.x, cell.y);
        ctx.strokeStyle = 'rgba(74,163,255,0.9)';
        ctx.lineWidth = 1;
        ctx.strokeRect(px2 + 0.5, py2 + 0.5, size - 1, size - 1);
      }
      const anchor = paintDrag.anchor;
      const last = paintDrag.cells[paintDrag.cells.length - 1];
      const count = paintDrag.cells.length;
      const axisH = paintDrag.axis !== 'v';
      const forward = axisH ? last.x >= anchor.x : last.y >= anchor.y;
      const arrow = axisH ? (forward ? '→' : '←') : (forward ? '↓' : '↑');
      const [tx, ty] = cellToScreen(last.x, last.y);
      const label = arrow + ' ' + count + ' 格';
      ctx.font = 'bold ' + Math.max(12, Math.round(size * 0.34)) + 'px sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      const tw = ctx.measureText(label).width;
      ctx.fillStyle = 'rgba(8,18,30,0.8)';
      ctx.fillRect(tx + size / 2 - tw / 2 - 4, ty - size * 0.7, tw + 8, Math.max(16, size * 0.5));
      ctx.fillStyle = '#4aa3ff';
      ctx.fillText(label, tx + size / 2, ty - size * 0.7 + Math.max(8, size * 0.25));
    }

    // 鼠标格高亮
    const [hx, hy] = cellToScreen(mouseCell.x, mouseCell.y);
    ctx.strokeStyle = 'rgba(74,163,255,0.5)';
    ctx.lineWidth = 1;
    ctx.strokeRect(hx + .5, hy + .5, size - 1, size - 1);

    // 状态栏每次都跟着画（否则通过脚本改文档时状态会过期）
    refreshStatus();
  }
