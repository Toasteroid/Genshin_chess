  // ---------------- 墙自动连接（同材质组 rXcY 16 变体） ----------------
  // 变体图按 alpha 边缘自动建 mask -> item 映射，不依赖文件名约定。
  const WALL_GROUPS = new Map();   // dir -> {ready, items, maskToItem}
  const WALL_MASKS = { N: 1, E: 2, S: 4, W: 8 };
  // 用户确认的栅栏 4×4 方向表（不是由行列公式猜）
  const FENCE_MASK_LABELS = [
    'r3c0', 'r3c1', 'r3c2', 'r3c3',
    'r2c0', 'r2c1', 'r2c2', 'r2c3',
    'r1c0', 'r1c1', 'r1c2', 'r1c3',
    'r0c0', 'r0c1', 'r0c2', 'r0c3',
  ];

  function wallItemsOf(dir) {
    return TABS
      .filter((tab) => tab.id === 'wall' || tab.id === 'fence')
      .flatMap((tab) => tab.items)
      .filter((item) => item.dir === dir);
  }

  function edgeMaskOf(data, width, height) {
    const margin = Math.max(2, Math.floor(width / 8));
    const middle = (points) => {
      let hit = 0;
      for (const [x, y] of points) if (data[(y * width + x) * 4 + 3] > 128) hit += 1;
      return hit / Math.max(1, points.length) > 0.3;
    };
    const nx = [], ex = [], sx = [], wx = [];
    for (let i = margin; i < width - margin; i++) { nx.push([i, margin]); sx.push([i, height - 1 - margin]); }
    for (let i = margin; i < height - margin; i++) { ex.push([width - 1 - margin, i]); wx.push([margin, i]); }
    let mask = 0;
    if (middle(nx)) mask |= WALL_MASKS.N;
    if (middle(ex)) mask |= WALL_MASKS.E;
    if (middle(sx)) mask |= WALL_MASKS.S;
    if (middle(wx)) mask |= WALL_MASKS.W;
    return mask;
  }

  // rXcY 命名与 mask 的固定约定：mask = (3 - row) * 4 + col
  // （smooth/planks/bricks 的 alpha 边缘实测完全一致；有阴影的图集靠约定避免误判）
  function wallMaskFromLabel(label) {
    const match = /^r([0-3])c([0-3])$/.exec(String(label));
    if (!match) return -1;
    return (3 - Number(match[1])) * 4 + Number(match[2]);
  }

  function wallGroup(dir) {
    if (WALL_GROUPS.has(dir)) return WALL_GROUPS.get(dir);
    const items = wallItemsOf(dir);
    const cache = { ready: false, items, maskToItem: new Map() };
    WALL_GROUPS.set(dir, cache);
    const isFence = items.some((item) => item.fence);
    if (isFence) {
      // 栅栏：直接按用户确认的方向表绑定；不依赖行列公式
      for (let mask = 0; mask < 16; mask++) {
        const item = items.find((entry) => entry.label === FENCE_MASK_LABELS[mask]);
        if (item) cache.maskToItem.set(mask, item);
      }
    } else {
      // 墙：优先用文件名约定；只有命名不齐才退回 alpha 边缘分析
      for (const item of items) {
        const mask = wallMaskFromLabel(item.label);
        if (mask >= 0) cache.maskToItem.set(mask, item);
      }
    }
    if (cache.maskToItem.size === 16) {
      cache.ready = true;
      return cache;
    }
    let pending = items.length;
    const finish = () => {
      pending -= 1;
      if (pending <= 0) { cache.ready = true; autotileAll(dir); draw(); }
    };
    for (const item of items) {
      const img = new Image();
      img.onload = () => {
        try {
          const surface = document.createElement('canvas');
          surface.width = img.width; surface.height = img.height;
          const g = surface.getContext('2d');
          g.drawImage(img, 0, 0);
          const data = g.getImageData(0, 0, img.width, img.height).data;
          cache.maskToItem.set(edgeMaskOf(data, img.width, img.height), item);
        } catch (error) {
          console.warn('墙变体分析失败：' + item.id, error);
        }
        finish();
      };
      img.onerror = finish;
      const file = item.pieces[0].file;
      img.src = '../' + (file.startsWith('res://') ? file.slice(6) : file);
    }
    if (items.length === 0) cache.ready = true;
    return cache;
  }

  // 家具变体：R0..R3 不只是几何旋转，可切换不同朝向/颜色/型号图。
  function furnitureVariant(item, rotation) {
    if (!item || !Array.isArray(item.variants) || item.variants.length === 0) return item;
    const v = item.variants[((rotation % 4) + 4) % 4];
    if (!v) return item;
    return { ...item, w: v.w, h: v.h, pieces: v.pieces.map((p) => ({ ...p })), rotated: 0, variantRotation: ((rotation % 4) + 4) % 4 };
  }

  function furnitureForRotation(item, rotation) {
    return (item && Array.isArray(item.variants) && item.variants.length > 0)
      ? furnitureVariant(item, rotation)
      : EditorCore.rotateItem(item, rotation);
  }

  // 门的唯一判据 = 声明表的 door 字段（清单里物化的 item.door）。
  // 旧实现用 kind==='OPEN' 当代理；声明把门改成 IMPASSABLE_COVER + door:true 后就是错的（REGRESSIONS 四十三）。
  function isDoorItem(item) {
    return !!item && item.layer === 'walls' && item.door === true;
  }

  // 门只看四邻有没有墙/门（不看材质系列），决定横/竖。
  function doorNeighborFlags(x, y, ghostCells) {
    const has = (nx, ny) => {
      if (nx < 0 || ny < 0 || nx >= doc.width || ny >= doc.height) return false;
      if (ghostCells && ghostCells.has(ny * doc.width + nx)) return true;
      return !!hand.walls.get(ny * doc.width + nx);
    };
    return { n: has(x, y - 1), e: has(x + 1, y), s: has(x, y + 1), w: has(x - 1, y) };
  }

  // 唯一规则在 mapgen/door_orient.mjs：沿墙段更长的那条轴决定横/竖（墙角附近也稳）。
  function isWallCellForDoor(nx, ny, ghostCells) {
    if (nx < 0 || ny < 0 || nx >= doc.width || ny >= doc.height) return false;
    if (ghostCells && ghostCells.has(ny * doc.width + nx)) return true;
    return !!hand.walls.get(ny * doc.width + nx);
  }

  function autoDoorRotation(x, y, ghostCells) {
    return DoorOrient.doorOrientation((nx, ny) => isWallCellForDoor(nx, ny, ghostCells), x, y);
  }

  // 门朝向自检结果的可读摘要：让玩家看到自检确实跑过（用户 2026-11-28 要求可见）
  function doorSummary(fixed) {
    let doors = 0;
    let vertical = 0;
    for (const [index, item] of hand.walls) {
      if (!isDoorItem(item)) continue;
      doors += 1;
      if ((handDoorRotation.get(index) || 0) % 2 === 1) vertical += 1;
    }
    if (doors === 0) return '';
    return '门朝向自检：竖门 ' + vertical + ' / 共 ' + doors + ' 扇' + (fixed ? '（纠正 ' + fixed + ' 扇）' : '（无需纠正）');
  }

  // 门朝向自检：把所有已放门的朝向按「它所在的那段墙」重算一遍（竖墙 → 竖门）。
  // 返回纠正数量；这是「旧图/手工图里的横门」自动纠正的入口。
  function normalizeDoors() {
    let fixed = 0;
    for (const [index, item] of hand.walls) {
      if (!isDoorItem(item)) continue;
      const x = index % doc.width;
      const y = Math.floor(index / doc.width);
      const want = DoorOrient.doorOrientation((nx, ny) => isWallCellForDoor(nx, ny, null), x, y);
      const have = handDoorRotation.get(index) || 0;
      if (want !== have) {
        if (want === DoorOrient.DOOR_VERTICAL) handDoorRotation.set(index, want);
        else handDoorRotation.delete(index);
        fixed += 1;
      }
    }
    return fixed;
  }

  function doorRotationAt(x, y, ghostCells) {
    if (doorRotationLocked) return ghostRotation % 2;
    return autoDoorRotation(x, y, ghostCells);
  }

  function ghostDoorItemAt(x, y, ghostCells) {
    if (!isDoorItem(activeItem)) return activeItem;
    const rotation = doorRotationAt(x, y, ghostCells);
    return EditorCore.rotateItem(activeItem, rotation);
  }

  function wallMaskAt(x, y, dir, ghostCells) {
    let mask = 0;
    const at = (nx, ny, bit) => {
      if (nx < 0 || ny < 0 || nx >= doc.width || ny >= doc.height) return;
      const item = hand.walls.get(ny * doc.width + nx);
      if ((item && (item.dir === dir || isDoorItem(item))) || (ghostCells && ghostCells.has(ny * doc.width + nx))) mask |= bit;
    };
    at(x, y - 1, WALL_MASKS.N);
    at(x + 1, y, WALL_MASKS.E);
    at(x, y + 1, WALL_MASKS.S);
    at(x - 1, y, WALL_MASKS.W);
    return mask;
  }

  function autotileWallAt(x, y) {
    const index = y * doc.width + x;
    const item = hand.walls.get(index);
    if (!item || isDoorItem(item)) return false;
    const cache = wallGroup(item.dir);
    if (!cache.ready) return false;
    const variant = cache.maskToItem.get(wallMaskAt(x, y, item.dir));
    if (!variant || variant === item) return false;
    hand.walls.set(index, variant);
    return true;
  }

  // 拖拽期间：当前画笔墙格也要参与四邻判断（真实墙 + 幽灵墙一起看）
  function wallGhostCellsForDrag() {
    if (!paintDrag || !activeItem || activeItem.layer !== 'walls' || !paintDrag.cells) return null;
    const set = new Set();
    for (const cell of paintDrag.cells) set.add(cell.y * doc.width + cell.x);
    return set;
  }

  // 幽灵墙在格 (x,y) 应显示的变体：真实墙 + 当前拖拽墙格共同决定 mask。
  function ghostWallItemAt(x, y, dir, ghostCells) {
    if (!activeItem || activeItem.layer !== 'walls') return activeItem;
    const cache = wallGroup(dir);
    if (cache.ready) {
      const variant = cache.maskToItem.get(wallMaskAt(x, y, dir, ghostCells));
      if (variant) return variant;
    }
    return activeItem;
  }

  function autotileAround(cells) {
    // 栅栏必须始终连接；墙保留用户开关
    if (!wallAuto && !(activeItem && activeItem.fence)) return;
    const affected = new Set();
    for (const [x, y] of cells) {
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= doc.width || ny >= doc.height) continue;
          affected.add(ny * doc.width + nx);
        }
      }
    }
    for (const index of affected) autotileWallAt(index % doc.width, Math.floor(index / doc.width));
  }

  function autotileAll(dir) {
    for (let y = 0; y < doc.height; y++) {
      for (let x = 0; x < doc.width; x++) {
        const item = hand.walls.get(y * doc.width + x);
        if (item && item.dir === dir) autotileWallAt(x, y);
      }
    }
  }

  // ---------------- 画笔 ----------------
  function updatePaintDrag(cell) {
    const anchor = paintDrag.anchor;
    const cx = Math.max(0, Math.min(doc.width - 1, cell.x));
    const cy = Math.max(0, Math.min(doc.height - 1, cell.y));
    if (!paintDrag.axis) {
      const dx = cx - anchor.x, dy = cy - anchor.y;
      if (Math.abs(dx) + Math.abs(dy) > 0) paintDrag.axis = Math.abs(dx) >= Math.abs(dy) ? 'h' : 'v';
    }
    const cells = [];
    if (paintDrag.axis === 'h') {
      for (let x = Math.min(anchor.x, cx); x <= Math.max(anchor.x, cx); x++) cells.push({ x, y: anchor.y });
    } else if (paintDrag.axis === 'v') {
      for (let y = Math.min(anchor.y, cy); y <= Math.max(anchor.y, cy); y++) cells.push({ x: anchor.x, y });
    } else {
      cells.push({ x: anchor.x, y: anchor.y });
    }
    paintDrag.cells = cells;
  }

  // 「选中」工具下的复制优先级：家具 > 墙/栅栏 > 树 > 碎石 > 草 > 污渍 > 地皮
  const COPY_PRIORITY = ['furniture', 'walls', 'trees', 'debris', 'grass', 'filth', 'terrain'];

  function layerLabelOf(layer) {
    const labels = {
      furniture: '家具', walls: '墙/栅栏', trees: '树', debris: '碎石', grass: '草',
      filth: '污渍', terrain: '地皮',
    };
    return labels[layer] || layer;
  }

  // Ctrl+C 的真正语义：**复制光标下、当前图层**的物件；没切工具时取该格最上层的物件。
  // 以前一律拿「选中」面板第 1 行（= 地皮），所以永远只能复制地皮。
  function copySelectedAsset() {
    let entry = null;
    let source = '';
    if (selectedEntryExplicit && selectedEntryIndex >= 0 && cellObjects[selectedEntryIndex]) {
      entry = cellObjects[selectedEntryIndex];
      source = '选中面板';
    } else {
      const cell = (mouseCell.x >= 0 && mouseCell.y >= 0) ? mouseCell : selectedCell;
      if (!cell) { say('把鼠标移到要复制的格子上再 Ctrl+C'); return false; }
      const entries = cellEntriesFor(cell).filter((e) => e && e.asset && e.asset.item);
      const layer = tool === 'prop' ? 'furniture' : (tool === 'paint' && activeItem ? activeItem.layer : null);
      if (layer) {
        entry = entries.find((e) => e.asset.layer === layer) || null;
        if (!entry) {
          const available = [...new Set(entries.map((e) => layerLabelOf(e.asset.layer)))].join('、') || '空';
          say('这一格没有「' + layerLabelOf(layer) + '」可复制（这格有：' + available + '）；切到对应工具，或用「选中」面板点一行');
          return false;
        }
      } else {
        for (const candidate of COPY_PRIORITY) {
          entry = entries.find((e) => e.asset.layer === candidate) || null;
          if (entry) break;
        }
        if (!entry) { say('这一格没有可复制的对象'); return false; }
        source = '格子最上层';
      }
    }
    if (!entry || !entry.asset || !entry.asset.item) { say('这一格没有可复制的对象'); return false; }
    clipboardAsset = {
      item: entry.asset.item,
      layer: entry.asset.layer,
      tint: entry.asset.tint || null,
      rotation: entry.asset.rotation || 0,
      flipX: !!entry.asset.flipX,
      flipY: !!entry.asset.flipY,
    };
    say('已复制[' + layerLabelOf(entry.asset.layer) + '] ' + (entry.asset.item.label || entry.asset.item.id) + (
      entry.asset.tint ? '（染色 ' + entry.asset.tint + '）' : '') + (
      entry.asset.flipX || entry.asset.flipY ? '（镜像）' : '') + ' · 来源：' + source + '；Ctrl+V 粘贴幽灵');
    return true;
  }

  function pasteClipboardAsset() {
    if (!clipboardAsset || !clipboardAsset.item) {
      say('剪贴板里还没有素材（选中格子后 Ctrl+C）');
      return false;
    }
    const asset = clipboardAsset;
    activeItem = asset.item;
    ghostRotation = asset.rotation || 0;
    ghostFlipX = !!asset.flipX;
    ghostFlipY = !!asset.flipY;
    ghostTint = asset.tint || null;
    ghostTintOverride = true;
    selectedEntryExplicit = false;
    selected = null;
    if (asset.layer === 'furniture') {
      setTool('prop');
      dragging = { item: asset.item };
      moving = null;
    } else {
      setTool('paint');
      dragging = null;
    }
    ghostCell = (mouseCell.x >= 0 && mouseCell.y >= 0)
      ? { x: mouseCell.x, y: mouseCell.y }
      : screenToCell(canvas.width / 2, canvas.height / 2);
    say('粘贴幽灵：左键连续放置，Esc 取消');
    draw();
    return true;
  }

  function ensureGeneratedForTerrain() {
    if (generated) return;
    generated = {
      width: doc.width, height: doc.height, seed: +document.getElementById('pSeed').value || 1,
      terrainNames: new Array(doc.width * doc.height).fill(null),
      grass: { cells: new Set() }, trees: { cells: new Set() }, debris: { cells: new Set() },
      regionBiomes: [], options: {},
    };
  }

  function applyPaintAt(x, y, ghostCells) {
    if (!activeItem) return;
    const layer = activeItem.layer;
    const i = y * doc.width + x;
    const paintTint = ghostTintOverride ? ghostTint : (tintEnabled ? tintColor : null);
    if (layer === 'terrain') {
      ensureGeneratedForTerrain();
      generated.terrainNames[i] = activeItem.label || activeItem.id;
      if (paintTint) handTint.terrain.set(i, paintTint); else handTint.terrain.delete(i);
      paint[i] = -1;
      lakeCells.delete(i);
      return;
    }
    if (!hand[layer]) return;
    const door = isDoorItem(activeItem);
    const rotation = door ? doorRotationAt(x, y, ghostCells) : 0;
    // 门只存**原始素材**，朝向单独记在 handDoorRotation（绘制/导出都按它来）。
    // 以前这里存的是旋转后的 item，于是「导入还原了朝向表但贴图没旋转」就画成横门。
    hand[layer].set(i, activeItem);
    if (door) {
      if (rotation) handDoorRotation.set(i, rotation); else handDoorRotation.delete(i);
    } else {
      handDoorRotation.delete(i);
    }
    if (layer === 'walls') { if (paintTint) handTint.walls.set(i, paintTint); else handTint.walls.delete(i); }
    if (layer !== 'filth') { paint[i] = -1; lakeCells.delete(i); }
  }

  function paintCellsAt(cell) {
    const half = Math.floor((brush - 1) / 2);
    const touched = [];
    for (let dy = -half; dy <= brush - 1 - half; dy++) {
      for (let dx = -half; dx <= brush - 1 - half; dx++) {
        const x = cell.x + dx, y = cell.y + dy;
        if (x < 0 || y < 0 || x >= doc.width || y >= doc.height) continue;
        const i = y * doc.width + x;
        if (tool === 'region') { paint[i] = BIOME_IDS.indexOf(biome); lakeCells.delete(i); }
        else if (tool === 'lake') { lakeCells.add(i); paint[i] = -1; }
        else if (tool === 'erase') {
          paint[i] = -1;
          lakeCells.delete(i);
          for (const layer of HAND_LAYERS) hand[layer].delete(i);
          handTint.walls.delete(i);
          handTint.terrain.delete(i);
          handDoorRotation.delete(i);
          touched.push([x, y]);
        } else if (tool === 'paint') {
          applyPaintAt(x, y);
          if (activeItem && activeItem.layer === 'walls') touched.push([x, y]);
        }
      }
    }
    // 墙：同材质四邻自动选变体；擦除后也要重算邻居
    if (touched.length > 0) autotileAround(touched);
    draw();
  }

  function hasPainting() {
    for (let i = 0; i < paint.length; i++) if (paint[i] >= 0) return true;
    return lakeCells.size > 0;
  }

  function resetPainting(width, height) {
    const next = new Int32Array(width * height).fill(-1);
    for (let y = 0; y < Math.min(height, Math.floor(paint.length / doc.width)); y++) {
      for (let x = 0; x < Math.min(width, doc.width); x++) {
        next[y * width + x] = paint[y * doc.width + x];
      }
    }
    paint = next;
    const kept = new Set();
    for (const i of lakeCells) {
      const x = i % doc.width, y = Math.floor(i / doc.width);
      if (x < width && y < height) kept.add(y * width + x);
    }
    lakeCells = kept;
    generated = null;
  }

  // 生成结果预览：每格 8 像素 + **真实贴图**（1 像素 1 格的色块会被看成马赛克）
  const PREVIEW_PX = 8;
  const tileImages = new Map();
  function tileImage(assetPath) {
    if (tileImages.has(assetPath)) return tileImages.get(assetPath);
    const img = new Image();
    img.src = '../' + assetPath;
    // 贴图是异步加载的：加载完必须重绘，否则导入后只画到一次空图 → 看起来是「空地图」
    img.onload = () => draw();
    img.onerror = () => console.warn('地图编辑器：贴图加载失败 ' + img.src);
    tileImages.set(assetPath, img);
    return img;
  }
  // 生成结果的贴图按需缓存；真正的绘制在 draw() 里按屏幕尺度做可见区域
  function renderGenerated(map) {
    for (const name of new Set(map.terrainNames)) {
      if (name) tileImage('assets/tiles/' + name + '.png');
    }
    tileImage('assets/ui/plant/grass/grassa.png');
    tileImage('assets/ui/debris/debrisstone_a.png');
    tileImage('assets/ui/plant/treeoak/treeoaka.png');
  }

  // 导入成品地图：恢复尺寸/背景/家具/出生格
  // 文件路径 -> 素材（含 res:// 与裸路径两种键），供导入/生成共用
  function itemByFileMap() {
    const map = new Map();
    for (const tab of TABS) {
      for (const item of tab.items) {
        const addItem = (target, pieces) => {
          for (const piece of pieces || []) {
            const raw = piece.file || '';
            const resPath = raw.startsWith('res://') ? raw : ('res://' + raw);
            map.set(raw, target);
            map.set(resPath, target);
          }
        };
        addItem(item, item.pieces);
        if (Array.isArray(item.variants)) {
          for (const v of item.variants) {
            addItem({ ...item, w: v.w, h: v.h, pieces: v.pieces, rotated: 0 }, v.pieces);
          }
        }
      }
    }
    return map;
  }

  // 生成结果里的物种 Map 落到 hand 层（否则生成后仍按单种贴图显示）
  function adoptGeneratedSpecies(map, stats) {
    const itemByFile = itemByFileMap();
    for (const layer of ['grass', 'trees', 'debris']) {
      hand[layer].clear();
      const scatter = map[layer];
      if (!scatter) continue;
      if (stats) stats[layer] = scatter.species ? scatter.species.size : scatter.cells.size;
      for (const [i, file] of (scatter.species || new Map())) {
        const item = itemByFile.get(file) || itemByFile.get('res://' + file);
        if (item) hand[layer].set(i, item);
      }
      if (scatter.cells) scatter.cells.clear();
    }
  }

  // 调整画布尺寸：保留当前地图内容（家具越界由 doc.resize 丢弃），并重建以新宽度为 stride 的层
  function resizeEditorTo(W, H) {
    const oldW = doc.width, oldH = doc.height;
    if (W === oldW && H === oldH) return { ok: true, dropped: 0 };
    const handOld = {};
    for (const layer of HAND_LAYERS) {
      handOld[layer] = [...hand[layer]].map(([index, item]) => [index % oldW, Math.floor(index / oldW), item]);
    }
    const doorOld = [...handDoorRotation].map(([index, rotation]) => [index % oldW, Math.floor(index / oldW), rotation]);
    const tintOld = {
      walls: [...handTint.walls].map(([index, color]) => [index % oldW, Math.floor(index / oldW), color]),
      terrain: [...handTint.terrain].map(([index, color]) => [index % oldW, Math.floor(index / oldW), color]),
    };
    const paintOld = Array.from(paint);
    const lakeOld = [...lakeCells].map((index) => [index % oldW, Math.floor(index / oldW)]);
    const generatedOld = generated ? {
      seed: generated.seed, regionBiomes: generated.regionBiomes, options: generated.options,
      terrainNames: Array.from(generated.terrainNames || []),
      grass: new Set(generated.grass && generated.grass.cells ? generated.grass.cells : []),
      trees: new Set(generated.trees && generated.trees.cells ? generated.trees.cells : []),
      debris: new Set(generated.debris && generated.debris.cells ? generated.debris.cells : []),
    } : null;
    const result = doc.resize(W, H);
    for (const layer of HAND_LAYERS) {
      hand[layer].clear();
      for (const [x, y, item] of handOld[layer]) if (x < W && y < H) hand[layer].set(y * W + x, item);
    }
    handDoorRotation.clear();
    for (const [x, y, rotation] of doorOld) if (x < W && y < H) handDoorRotation.set(y * W + x, rotation);
    handTint.walls.clear();
    handTint.terrain.clear();
    for (const [x, y, color] of tintOld.walls) if (x < W && y < H) handTint.walls.set(y * W + x, color);
    for (const [x, y, color] of tintOld.terrain) if (x < W && y < H) handTint.terrain.set(y * W + x, color);
    paint = new Int32Array(W * H).fill(-1);
    for (let y = 0; y < Math.min(H, oldH); y++) {
      for (let x = 0; x < Math.min(W, oldW); x++) paint[y * W + x] = paintOld[y * oldW + x];
    }
    lakeCells.clear();
    for (const [x, y] of lakeOld) if (x < W && y < H) lakeCells.add(y * W + x);
    if (generatedOld) {
      generated = {
        width: W, height: H, seed: generatedOld.seed, regionBiomes: generatedOld.regionBiomes,
        options: generatedOld.options, terrainNames: new Array(W * H).fill(null),
        grass: { cells: new Set() }, trees: { cells: new Set() }, debris: { cells: new Set() },
      };
      for (let y = 0; y < Math.min(H, oldH); y++) {
        for (let x = 0; x < Math.min(W, oldW); x++) {
          const oldIndex = y * oldW + x, newIndex = y * W + x;
          generated.terrainNames[newIndex] = generatedOld.terrainNames[oldIndex] || null;
          if (generatedOld.grass.has(oldIndex)) generated.grass.cells.add(newIndex);
          if (generatedOld.trees.has(oldIndex)) generated.trees.cells.add(newIndex);
          if (generatedOld.debris.has(oldIndex)) generated.debris.cells.add(newIndex);
        }
      }
    }
    document.getElementById('inW').value = W;
    document.getElementById('inH').value = H;
    selected = null;
    selectedCell = null;
    selectRect = null;
    resizeCanvas();
    refreshStatus();
    draw();
    return result;
  }

  // 单文件导出：地图所有内容 + 关卡单位/波次都放在顶层
  function buildExportBundle() {
    normalizeDoors();
    const map = buildExport();
    const level = doc.exportLevel('fairy_village_01', UNIT_ROSTER.units);
    return {
      ...map,
      grid_size: [doc.width, doc.height],
      level_id: level.id,
      seed: level.seed,
      units: level.units,
      waves: level.waves,
      wave_count: level.wave_count,
    };
  }

  // 兼容旧「关卡+内嵌 map」格式
  function buildLevelBundle() {
    const level = doc.exportLevel('fairy_village_01', UNIT_ROSTER.units);
    level.map = buildExport();
    return level;
  }

  function applyLevelUnits(json) {
    doc.snapshot();
    doc.spawns = [];
    const waveOf = new Map();
    let maxWave = 0;
    for (const wave of json.waves || []) {
      const id = Number(wave.id) || 0;
      maxWave = Math.max(maxWave, id);
      for (const unit of wave.units || []) waveOf.set(unit, id);
    }
    doc.waveCount = Math.max(1, maxWave + 1);
    let added = 0;
    const pushUnit = (unit, wave) => {
      const cell = unit.cell || [];
      if (cell.length !== 2 || !unit.config) return;
      doc.spawns.push({
        config: String(unit.config),
        side: unit.side || (String(unit.faction || '') === 'ally' ? 'PLAYER' : 'ENEMY'),
        faction: unit.faction || (String(unit.side || 'PLAYER') === 'PLAYER' ? 'ally' : 'enemy'),
        wave: Number.isInteger(wave) ? wave : 0,
        x: Number(cell[0]),
        y: Number(cell[1]),
      });
      added += 1;
    };
    for (const unit of json.units || []) pushUnit(unit, 0);
    for (const [unit, wave] of waveOf.entries()) pushUnit(unit, wave);
    currentWave = 0;
    return { units: added, waves: doc.waveCount - 1 };
  }

  // 导入关卡 JSON（grid_size + units/waves；若带 map 则先还原地图）
  function importLevelJson(json) {
    if (json.map && typeof json.map === 'object') {
      const mapResult = importMapJson(json.map);
      if (!mapResult.ok) return { ok: false, reason: '关卡内嵌地图导入失败：' + mapResult.reason };
    }
    const applied = applyLevelUnits(json);
    return { ok: true, kind: 'level', units: applied.units, waves: applied.waves, reason: '' };
  }

  function importMapJson(json) {
    if (!json) return { ok: false, reason: '不是地图 JSON（缺 size），也不是关卡 JSON（缺 grid_size/units）' };
    // 统一入口：先按导入文件的尺寸扩/缩当前画布，再交给具体导入逻辑。
    // 地图 JSON 用 size，关卡 JSON 用 grid_size；不再区分路径各做一套。
    const targetSize = Array.isArray(json.size) ? json.size : (Array.isArray(json.grid_size) ? json.grid_size : null);
    let didResize = false;
    if (targetSize && targetSize.length === 2) {
      const targetW = Number(targetSize[0]), targetH = Number(targetSize[1]);
      if (targetW > 0 && targetH > 0 && (targetW !== doc.width || targetH !== doc.height)) {
        resizeEditorTo(targetW, targetH);
        didResize = true;
      }
    }
    // 单文件/地图：有 size 就按地图导入；如果同时带 units/waves，再覆盖单位
    if (!Array.isArray(json.size)) {
      if (Array.isArray(json.grid_size) && Array.isArray(json.units)) {
        const levelResult = importLevelJson(json);
        levelResult.resized = didResize;
        return levelResult;
      }
      return { ok: false, reason: '不是地图 JSON（缺 size），也不是关卡 JSON（缺 grid_size/units）' };
    }
    const W = Number(json.size[0]), H = Number(json.size[1]);
    const result = doc.importMap(json, (id) => lookup.get(id));
    if (!result.ok) return result;
    // 先重置画笔层：resetPainting 会把 generated 置空，晚于赋值就会把刚导入的背景清掉
    resetPainting(W, H);
    paint.fill(-1);
    lakeCells.clear();
    const widthInput = document.getElementById('inW');
    const heightInput = document.getElementById('inH');
    if (widthInput) widthInput.value = W;
    if (heightInput) heightInput.value = H;
    if (json.layers && json.palette) {
      const terrainRows = Array.isArray(json.layers.terrain) ? json.layers.terrain : [];
      const terrain = terrainRows.length ? MapGen.rleDecode(W, H, terrainRows) : new Int32Array(W * H).fill(-1);
      const palette = json.palette.terrain || [];
      const names = new Array(W * H).fill(null);
      for (let i = 0; i < terrain.length; i++) {
        if (terrain[i] >= 0) names[i] = palette[terrain[i]] || null;
      }
      const layerSet = (key) => {
        const rows = json.layers[key];
        if (!Array.isArray(rows) || rows.length === 0) return new Set();
        const cells = MapGen.rleDecode(W, H, rows);
        const set = new Set();
        for (let i = 0; i < cells.length; i++) if (cells[i] >= 0) set.add(i);
        return set;
      };
      generated = {
        width: W, height: H, terrainNames: names,
        grass: { cells: layerSet('grass') },
        trees: { cells: layerSet('trees') },
        debris: { cells: layerSet('debris') },
      };
      renderGenerated(generated);
    } else {
      generated = null;
    }
    // 手绘墙 / 污渍不在 generated 里：导出时被合并进 layers，导入必须还原回 hand
    const itemByFile = itemByFileMap();
    for (const layer of HAND_LAYERS) hand[layer].clear();
    handDoorRotation.clear();
    for (const layer of ['grass', 'trees', 'debris', 'walls', 'filth']) {
      const encoded = json.layers && json.layers[layer];
      if (!encoded) continue;
      const palette = (json.palette && json.palette[layer]) || [];
      const cells = MapGen.rleDecode(W, H, encoded);
      let missing = 0;
      for (let i = 0; i < cells.length; i++) {
        if (cells[i] < 0) continue;
        const file = palette[cells[i]];
        const item = itemByFile.get(file) || itemByFile.get('res://' + file);
        if (item) hand[layer].set(i, item);
        else missing += 1;
      }
      if (missing > 0) console.warn('导入 ' + layer + '：' + missing + ' 格找不到对应素材');
    }
    // 门的朝向必须从文件里恢复（以前这里只 clear、从不读 json.door_rotations，
    // 结果导入一张有竖门的图后全变横门，再导出就把横门写回去了）
    const rawRotations = json.door_rotations || {};
    for (const [key, value] of Object.entries(rawRotations)) {
      const index = Number(key);
      const rotation = Number(value) || 0;
      if (Number.isInteger(index) && index >= 0 && index < W * H && rotation % 2 === 1) {
        handDoorRotation.set(index, rotation);
      }
    }
    const doorFixed = normalizeDoors();
    result.doorFixed = doorFixed;
    result.doorRestored = handDoorRotation.size;
    handTint.walls.clear();
    handTint.terrain.clear();
    const wallTints = (json.tints && json.tints.walls) || {};
    for (const [key, color] of Object.entries(wallTints)) handTint.walls.set(Number(key), color);
    const terrainTints = (json.tints && json.tints.terrain) || {};
    for (const [key, color] of Object.entries(terrainTints)) handTint.terrain.set(Number(key), color);
    // 叠加层已经还原成 hand（带物种），清掉 generated 里的单种叠加，避免重影/物种被覆盖
    if (generated) {
      generated.grass.cells.clear();
      generated.trees.cells.clear();
      generated.debris.cells.clear();
    }
    if (Array.isArray(json.units) || Array.isArray(json.waves)) {
      const applied = applyLevelUnits(json);
      result.units = applied.units;
      result.waves = applied.waves;
    }
    result.resized = didResize;
    return result;
  }

  function generateMapFromPainting() {
    if (!hasPainting()) { say('先画一片区域，再生成地图'); return { ok: false, reason: '没有区域' }; }
    const grouped = new Map();
    for (let i = 0; i < paint.length; i++) {
      if (paint[i] < 0) continue;
      const id = BIOME_IDS[paint[i]];
      if (!grouped.has(id)) grouped.set(id, []);
      grouped.get(id).push(i);
    }
    const painted = [...grouped.entries()].map(([id, cells]) => ({ biome: id, cells }));
    const seed = +document.getElementById('pSeed').value;
    const options = {
      colorThreshold: +document.getElementById('pColor').value,
      paintJitter: +document.getElementById('pJitter').value,
      lakeJitter: +document.getElementById('pLake').value,
      waterWidth: [+document.getElementById('pShallow').value, +document.getElementById('pDeep').value],
      clusterSize: [+document.getElementById('pClusterMin').value, +document.getElementById('pClusterMax').value],
    };
    const labelOut = MapGen.paintToLabel(doc.width, doc.height, painted, seed, options);
    const map = MapGen.generateMap({
      width: doc.width, height: doc.height, seed,
      label: labelOut.label, regionBiomes: labelOut.regionBiomes,
      lakes: lakeCells.size ? [{ cells: [...lakeCells] }] : [],
      colors: TILE_COLORS, options,
    });
    generated = map;
    renderGenerated(map);
    const speciesCounts = {};
    adoptGeneratedSpecies(map, speciesCounts);
    const stat = map.layerStats.map((s) => s.biome + ' ' + (s.ratio * 100).toFixed(0) + '%').join('，');
    let water = 0;
    for (const v of map.water.ring.cells) if (v >= 0) water++;
    document.getElementById('genStats').textContent =
      '区域 ' + map.layerStats.length + ' 块（色差 ' + stat + '）\n'
      + '草 ' + (speciesCounts.grass || 0) + '，树 ' + (speciesCounts.trees || 0) + '，碎石 ' + (speciesCounts.debris || 0) + '\n'
      + '水域 ' + water + ' 格（浅 ' + map.water.shallowWidth + ' / 深 ' + map.water.deepWidth + '）';
    say('已生成：' + map.width + '×' + map.height);
    draw();
    return { ok: true, stats: map.layerStats.length, water };
  }

  function refreshStatus() {
    document.getElementById('stCell').textContent = '格 ' + mouseCell.x + ',' + mouseCell.y;
    document.getElementById('stCount').textContent = '家具 ' + doc.props.length;
    document.getElementById('stZoom').textContent = '缩放 ' + Math.round(zoom * 100) + '%';
    document.getElementById('inW').value = doc.width;
    document.getElementById('inH').value = doc.height;
  }

  // ---------------------------------------------------------------- 左侧列表
  function setTab(tabId) {
    activeTab = tabId;
    for (const button of document.querySelectorAll('#tabs button')) {
      button.classList.toggle('on', button.dataset.tab === tabId);
    }
    const tab = TABS.find((t) => t.id === tabId);
    document.getElementById('tabHint').textContent = tab ? tab.hint + '（' + tab.items.length + ' 件）' : '';
    if (typeof updateTintPanel === 'function') updateTintPanel(tabId);
    buildList(document.getElementById('search').value);
  }

  function makeCard(item) {
    const title = item.label || item.id;
    const card = document.createElement('div');
    card.className = 'card';
    card.dataset.id = item.id;
    const preview = document.createElement('canvas');
    const scale = Math.min(2, Math.max(1, Math.floor(56 / Math.max(item.w, item.h) / CELL)));
    preview.width = item.w * CELL * scale;
    preview.height = item.h * CELL * scale;
    const pctx = preview.getContext('2d');
    pctx.imageSmoothingEnabled = false;
    for (const piece of item.pieces) {
      const img = imageOf(piece.file);
      const px = piece.col * CELL * scale;
      const py = piece.row * CELL * scale;
      // 整图家具（160×160 等）不能挤进一个 32 格；按图片原始大小绘制
      const iw = (img.complete && img.naturalWidth) ? img.naturalWidth : CELL;
      const ih = (img.complete && img.naturalHeight) ? img.naturalHeight : CELL;
      const dw = iw * scale;
      const dh = ih * scale;
      if (img.complete) pctx.drawImage(img, px, py, dw, dh);
      else img.addEventListener('load', () => {
        pctx.imageSmoothingEnabled = false;
        pctx.drawImage(img, px, py, img.naturalWidth * scale, img.naturalHeight * scale);
      }, { once: true });
    }
    const meta = document.createElement('div');
    meta.className = 'meta';
    const kindText = KIND_LABEL[item.kind] || '';
    meta.innerHTML = '<div class="name">' + title + '</div>'
      + '<div class="size">' + item.w + '×' + item.h + ' 格'
      + (item.visual ? '（视觉 ' + item.visual[0] + '×' + item.visual[1] + '）' : '')
      + (kindText ? '  ' + kindText : '')
      + (item.dir && item.dir !== 'tiles' ? '  ' + item.dir : '') + '</div>';
    card.appendChild(preview);
    card.appendChild(meta);
    card.addEventListener('mousedown', (event) => {
      event.preventDefault();
      if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
      activeItem = item;
      selectedEntryExplicit = false;
      selected = null;
      ghostRotation = 0;
      ghostFlipX = false;
      ghostFlipY = false;
      doorRotationLocked = false;
      ghostTint = null;
      ghostTintOverride = false;
      if (item.layer && item.layer !== 'furniture') { setTool('paint'); dragging = null; }
      else { setTool('prop'); dragging = { item }; }
      ghostCell = (mouseCell.x >= 0 && mouseCell.y >= 0) ? { x: mouseCell.x, y: mouseCell.y } : null;
      for (const el of listEl.querySelectorAll('.card.sel')) el.classList.remove('sel');
      card.classList.add('sel');
      say('已选 ' + title + '：幽灵跟随鼠标，R 或「旋转 90°」旋转');
      draw();
    });
    return card;
  }

  function buildList(filter = '') {
    listEl.innerHTML = '';
    const needle = filter.trim().toLowerCase();
    const items = itemsOf(activeTab);
    if (needle) {
      for (const item of items) {
        const title = item.label || item.id;
        if (!(title + ' ' + (item.dir || '')).toLowerCase().includes(needle)) continue;
        listEl.appendChild(makeCard(item));
      }
      return;
    }
    // 墙：同系列（同 dir）合并成一个分类，默认收起；点分类直接拿第一块墙，三角展开全量
    if (activeTab === 'wall' || activeTab === 'fence') {
      const groups = new Map();
      for (const item of items) {
        if (!groups.has(item.dir)) groups.set(item.dir, []);
        groups.get(item.dir).push(item);
      }
      for (const [dir, group] of groups) {
        const series = document.createElement('div');
        series.className = 'series';
        const head = document.createElement('div');
        head.className = 'series-head';
        const caret = document.createElement('span');
        caret.className = 'series-caret';
        caret.textContent = expandedWallSeries.has(dir) ? '▾' : '▸';
        const name = document.createElement('span');
        name.className = 'series-name';
        name.textContent = dir;
        const count = document.createElement('span');
        count.className = 'series-count';
        count.textContent = group.length + ' 块';
        head.appendChild(caret);
        head.appendChild(name);
        head.appendChild(count);
        const body = document.createElement('div');
        body.className = 'series-items';
        body.style.display = expandedWallSeries.has(dir) ? 'block' : 'none';
        for (const item of group) body.appendChild(makeCard(item));
        caret.addEventListener('click', (event) => {
          event.stopPropagation();
          if (expandedWallSeries.has(dir)) expandedWallSeries.delete(dir);
          else expandedWallSeries.add(dir);
          buildList('');
        });
        head.addEventListener('click', () => {
          activeItem = group[0];
          ghostRotation = 0;
          doorRotationLocked = false;
          ghostTint = null;
          ghostTintOverride = false;
          setTool('paint');
          dragging = null;
          // 鼠标还在左侧面板上：把幽灵放到画布中心，保证点分类立刻看得见
          const center = screenToCell(canvas.width / 2, canvas.height / 2);
          mouseCell = center;
          ghostCell = center;
          say((activeTab === 'fence' ? '已选栅栏系列 ' : '已选墙系列 ') + dir + '：幽灵跟随鼠标，点三角展开 16 个变体');
          draw();
        });
        series.appendChild(head);
        series.appendChild(body);
        listEl.appendChild(series);
      }
      return;
    }
    for (const item of items) listEl.appendChild(makeCard(item));
  }
  // ---------------------------------------------------------------- 交互
  canvas.addEventListener('mousemove', (event) => {
    const rect = canvas.getBoundingClientRect();
    const px = event.clientX - rect.left;
    const py = event.clientY - rect.top;
    mouseCell = screenToCell(px, py);
    if (paintDrag) {
      updatePaintDrag(mouseCell);
      refreshStatus();
      draw();
      return;
    }
    if (painting) { paintCellsAt(mouseCell); refreshStatus(); return; }
    if (tool === 'select' && selectAnchor) {
      selectRect = { x0: selectAnchor.x, y0: selectAnchor.y, x1: mouseCell.x, y1: mouseCell.y };
      refreshStatus();
      draw();
      return;
    }
    if (dragging) ghostCell = mouseCell;
    if (moving) {
      moving.prop.x = mouseCell.x - moving.offX;
      moving.prop.y = mouseCell.y - moving.offY;
    }
    refreshStatus();
    draw();
  });

  canvas.addEventListener('mousedown', (event) => {
    const rect = canvas.getBoundingClientRect();
    const px = event.clientX - rect.left;
    const py = event.clientY - rect.top;
    const cell = screenToCell(px, py);
    // 平移：中键、右键（任何工具下）、或「拖拽」工具的左键
    if (event.button === 1 || event.button === 2 || tool === 'pan') {
      if (event.button === 2) event.preventDefault();
      panning = { x: event.clientX, y: event.clientY, button: event.button, moved: false, cell };
      canvas.style.cursor = 'grabbing';
      return;
    }
    // 画笔：按下先记起点，拖动时按主方向出「整排/整列」预览，松开才落笔
    if (tool === 'paint') {
      if (event.button === 2) return;
      paintDrag = { anchor: { x: cell.x, y: cell.y }, axis: null, cells: [{ x: cell.x, y: cell.y }] };
      mouseCell = cell;
      draw();
      return;
    }
    // 区域/湖/橡皮：连续涂抹
    if (tool === 'region' || tool === 'lake' || tool === 'erase') {
      if (event.button === 2) return;
      painting = true;
      paintCellsAt(cell);
      return;
    }
    if (tool === 'select') {
      const wasSameCell = selectedCell && selectedCell.x === cell.x && selectedCell.y === cell.y
        && !isRegionSelection();
      const previousIndex = selectedEntryIndex;
      dragging = null;
      moving = null;
      selectedCell = { x: cell.x, y: cell.y };
      selectAnchor = { x: cell.x, y: cell.y };
      selectRect = { x0: cell.x, y0: cell.y, x1: cell.x, y1: cell.y };
      refreshCellObjects();
      if (cellObjects.length > 0) {
        // 同一格再点：轮换到下一个素材；换格：落到「最上层」的对象（家具优先，不是地皮）
        selectedEntryIndex = wasSameCell ? (previousIndex + 1) % cellObjects.length : defaultEntryIndex();
        selectedEntryExplicit = true;
      } else {
        selectedEntryIndex = -1;
        selectedEntryExplicit = false;
      }
      // 让「选中」与面板保持一致：镜像/删除都作用于当前这一行
      const picked = selectedEntryIndex >= 0 ? cellObjects[selectedEntryIndex] : null;
      selected = picked && picked.prop ? picked.prop : null;
      renderCellObjects();
      draw();
      return;
    }
    if (tool === 'spawn') {
      const existing = doc.spawnAt(cell.x, cell.y);
      if (event.button === 2) {
        if (existing) { doc.removeSpawn(existing); say('已删除 ' + existing.config + ' 的出生格'); }
        refreshWavePanel();
        draw();
        return;
      }
      if (existing) {
        doc.setSpawnFaction(existing, spawnFaction);
        const moved = doc.setSpawnWave(existing, currentWave);
        say(moved.ok ? '已把 ' + existing.config + ' 改成' + FACTION_LABELS[spawnFaction] + '，第 ' + currentWave + ' 波' : moved.reason);
        refreshWavePanel();
        draw();
        return;
      }
      if (!spawnConfig) { say('先在右侧选一个单位'); draw(); return; }
      const placed = doc.addSpawn(spawnConfig, spawnFaction === 'ally' ? 'PLAYER' : 'ENEMY', cell.x, cell.y, spawnFaction, currentWave);
      say(placed.ok ? '已放 ' + spawnConfig + ' 出生格（' + FACTION_LABELS[spawnFaction] + '，第 ' + currentWave + ' 波）' : placed.reason);
      refreshWavePanel();
      draw();
      return;
    }

    // 家具：先点选素材，再点画布放置
    if (dragging) {
      if (event.button !== 0) { dragging = null; say('已取消'); draw(); return; }
      const item = furnitureForRotation(dragging.item, ghostRotation);
      const placed = doc.addProp(item, cell.x, cell.y, { flipX: ghostFlipX, flipY: ghostFlipY });
      if (placed.ok) {
        selected = placed.prop;
        const propTint = ghostTintOverride ? ghostTint : (tintEnabled ? tintColor : null);
        if (propTint) placed.prop.tint = propTint;
        // 幽灵保留：可以继续点放一模一样的素材（含旋转/染色），Esc 取消
        say('已放置，幽灵保留，可继续点放（Esc 取消）');
      } else {
        say(placed.reason + '，换个位置再点');
      }
      draw();
      return;
    }
    const prop = doc.propAtPixel(cell.x * CELL, cell.y * CELL);
    if (!prop) { selected = null; draw(); return; }
    selected = prop;
    moving = { prop, offX: cell.x - prop.x, offY: cell.y - prop.y, startX: prop.x, startY: prop.y };
    draw();
  });

  window.addEventListener('mouseup', (event) => {
    if (tool === 'select' && selectAnchor) {
      selectAnchor = null;
      selectedCell = { x: selectRect.x1, y: selectRect.y1 };
      refreshCellObjects();
      const w = Math.abs(selectRect.x1 - selectRect.x0) + 1;
      const h = Math.abs(selectRect.y1 - selectRect.y0) + 1;
      say('选中区域 ' + w + '×' + h + '（' + cellObjects.length + ' 类资产）');
      draw();
      return;
    }
    if (panning) {
      const wasClick = !panning.moved && panning.button === 2 && tool !== 'pan';
      const cell = panning.cell;
      panning = null;
      canvas.style.cursor = tool === 'pan' ? 'grab' : 'crosshair';
      if (wasClick) {
        // 右键**点**（没拖动）才删除；拖动则是平移
        const prop = doc.propAtPixel(cell.x * CELL, cell.y * CELL);
        if (prop) { doc.removeProp(prop); if (selected === prop) selected = null; }
      }
      draw();
      return;
    }
    if (paintDrag) {
      const cells = paintDrag.cells;
      const anchor = paintDrag.anchor;
      paintDrag = null;
      if (cells.length <= 1) {
        paintCellsAt(anchor);
      } else {
        const ghostCells = new Set(cells.map((cell) => cell.y * doc.width + cell.x));
        for (const cell of cells) applyPaintAt(cell.x, cell.y, ghostCells);
        if (activeItem && activeItem.layer === 'walls') autotileAround(cells.map((cell) => [cell.x, cell.y]));
        draw();
      }
      return;
    }
    if (painting) { painting = false; return; }
    if (moving) {
      const targetX = moving.prop.x;
      const targetY = moving.prop.y;
      // 先还原到起点，再走 moveProp（这样撤销快照才是「移动前」）
      moving.prop.x = moving.startX;
      moving.prop.y = moving.startY;
      const result = doc.moveProp(moving.prop, targetX, targetY);
      say(result.ok ? '' : result.reason + '，已放回原位');
      moving = null;
      draw();
    }
  });

  canvas.addEventListener('mousemove', (event) => {
    if (!panning) return;
    const dx = event.clientX - panning.x;
    const dy = event.clientY - panning.y;
    if (Math.abs(dx) + Math.abs(dy) > 1) panning.moved = true;
    camX -= dx / zoom;
    camY -= dy / zoom;
    panning.x = event.clientX;
    panning.y = event.clientY;
    draw();
  });

  canvas.addEventListener('wheel', (event) => {
    event.preventDefault();
    const rect = canvas.getBoundingClientRect();
    const px = event.clientX - rect.left;
    const py = event.clientY - rect.top;
    const before = { x: px / zoom + camX, y: py / zoom + camY };
    zoom = Math.max(0.2, Math.min(3, zoom * (event.deltaY < 0 ? 1.12 : 1 / 1.12)));
    camX = before.x - px / zoom;
    camY = before.y - py / zoom;
    refreshStatus();
    draw();
  }, { passive: false });

  canvas.addEventListener('contextmenu', (event) => event.preventDefault());

  function rotateHeldItem() {
    if (tool === 'paint' && isDoorItem(activeItem)) {
      doorRotationLocked = true;
      ghostRotation = (ghostRotation + 1) % 2;
      say('门旋转：' + (ghostRotation === 0 ? '横向' : '纵向') + '（R 再切）');
      draw();
      return true;
    }
    if (dragging) {
      ghostRotation = (ghostRotation + 1) % 4;
      say('旋转 ' + (ghostRotation * 90) + '°');
      draw();
      return true;
    }
    if (moving) {
      moving.prop.item = furnitureForRotation(moving.prop.item, 1);
      say('旋转后的占格 ' + moving.prop.item.w + '×' + moving.prop.item.h);
      draw();
      return true;
    }
    say('先在左侧选一件家具，或拿起已放置的家具');
    return false;
  }

  // T：镜像。T = 左右翻，Shift+T = 上下翻。作用于「幽灵 / 正在搬的家具 / 选中面板里点中的家具」
  function flipHeldItem(axis) {
    const which = axis === 'y' ? '上下' : '左右';
    // 用户明确点过「选中」面板的行 → 就翻那一件（优先于残留的幽灵/搬动状态）
    if (selectedEntryExplicit && selectedEntryIndex >= 0 && cellObjects[selectedEntryIndex]
        && cellObjects[selectedEntryIndex].prop && doc.props.includes(cellObjects[selectedEntryIndex].prop)) {
      const entry = cellObjects[selectedEntryIndex];
      doc.flipProp(entry.prop, axis);
      say('已镜像：' + entry.name + '（' + which + '）');
      refreshCellObjects();
      draw();
      return true;
    }
    if (dragging) {
      if (axis === 'y') ghostFlipY = !ghostFlipY; else ghostFlipX = !ghostFlipX;
      say('幽灵镜像：' + which + '（' + (ghostFlipX ? '左右翻 ' : '') + (ghostFlipY ? '上下翻' : '') + '）');
      draw();
      return true;
    }
    if (moving) {
      doc.flipProp(moving.prop, axis);
      say('已镜像：' + (moving.prop.item.label || moving.prop.item.id) + '（' + which + '）');
      draw();
      return true;
    }
    if (selected && doc.props.includes(selected)) {
      doc.flipProp(selected, axis);
      say('已镜像：' + (selected.item.label || selected.item.id) + '（' + which + '）');
      draw();
      return true;
    }
    if (selectedEntryIndex >= 0 && cellObjects[selectedEntryIndex]) {
      const entry = cellObjects[selectedEntryIndex];
      if (entry.prop && doc.props.includes(entry.prop)) {
        doc.flipProp(entry.prop, axis);
        say('已镜像：' + entry.name + '（' + which + '）');
        refreshCellObjects();
        draw();
        return true;
      }
    }
    say('先拿起家具、点一下已放置的家具，或在「选中」面板点一行，再按 T 镜像');
    return false;
  }

  function onFlipShortcut(event) {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    const isT = event.key === 't' || event.key === 'T' || event.code === 'KeyT';
    if (!isT) return;
    const target = event.target;
    if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA')) return;
    event.preventDefault();
    flipHeldItem(event.shiftKey ? 'y' : 'x');
  }

  // R：用 event.code 兜底（中文输入法/键盘布局下 event.key 可能不是 'r'）
  function onRotateShortcut(event) {
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    const isR = event.key === 'r' || event.key === 'R' || event.code === 'KeyR';
    if (!isR) return;
    const target = event.target;
    if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA')) return;
    if (!dragging && !moving && !(tool === 'paint' && isDoorItem(activeItem))) return;
    event.preventDefault();
    rotateHeldItem();
  }
  document.addEventListener('keydown', onRotateShortcut, true);
  document.addEventListener('keydown', onFlipShortcut, true);
  document.getElementById('btnRotateGhost').addEventListener('click', rotateHeldItem);
  const flipButton = document.getElementById('btnFlipGhost');
  if (flipButton) flipButton.addEventListener('click', () => flipHeldItem('x'));
  const selfCheckButton = document.getElementById('btnSelfCheck');
  if (selfCheckButton) {
    selfCheckButton.addEventListener('click', () => {
      const fixed = normalizeDoors();
      draw();
      say((doorSummary(fixed) || '自检：当前没有门') + (fixed ? '，已自动纠正' : ''));
    });
  }

  window.addEventListener('keydown', (event) => {
    if (event.key === 'Delete' || event.key === 'Backspace') {
      if (selected) { doc.removeProp(selected); selected = null; draw(); }
    } else if (event.key === 'Escape') {
      dragging = null; moving = null; selected = null; ghostRotation = 0;
      ghostFlipX = false; ghostFlipY = false; ghostTint = null; ghostTintOverride = false; say(''); draw();
    } else if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'c') {
      if (event.target && (event.target.tagName === 'INPUT' || event.target.tagName === 'TEXTAREA')) return;
      event.preventDefault();
      copySelectedAsset();
    } else if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'v') {
      if (event.target && (event.target.tagName === 'INPUT' || event.target.tagName === 'TEXTAREA')) return;
      event.preventDefault();
      pasteClipboardAsset();
    } else if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'z') {
      doc.undo((id) => lookup.get(id)); selected = null; draw();
    } else if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'y') {
      doc.redo((id) => lookup.get(id)); selected = null; draw();
    }
  });
