# 新家具统一烘焙：裁透明边、按 32px 网格缩放到目标占地、四向变体。
from PIL import Image, ImageOps
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'assets', 'misc')
OUT = os.path.join(ROOT, 'assets', 'misc_baked')
os.makedirs(OUT, exist_ok=True)
CELL = 32

def trim(im):
    im = im.convert('RGBA')
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a <= 8:
                px[x, y] = (0, 0, 0, 0)
    bbox = im.getchannel('A').getbbox()
    return im.crop(bbox) if bbox else im

def bake(src_name, base, r, w, h, mirror=False):
    src = os.path.join(SRC, src_name)
    im = trim(Image.open(src))
    if mirror:
        im = ImageOps.mirror(im)
    im.thumbnail((w * CELL, h * CELL), Image.Resampling.LANCZOS)
    canvas = Image.new('RGBA', (w * CELL, h * CELL), (0, 0, 0, 0))
    canvas.alpha_composite(im, ((w * CELL - im.width) // 2, (h * CELL - im.height) // 2))
    path = os.path.join(OUT, '%s_r%d.png' % (base, r))
    canvas.save(path)
    return {'file': 'assets/misc_baked/%s_r%d.png' % (base, r), 'w': w, 'h': h}

# (id, label, kind, tintable, [ (source, w, h, mirror) ... ])
SPECS = [
    ('billiardstable', '台球桌', 'PASSABLE_COVER', False, [
        ('billiardstable_back.png', 2, 3, False), ('billiardstable_side.png', 3, 2, False),
        ('billiardstable_back.png', 2, 3, False), ('billiardstable_side.png', 3, 2, False),
    ]),
    ('cryo_generator_i', '低温发生器 I', 'IMPASSABLE_COVER', False, [
        ('CryoGeneratorI_east.png', 5, 5, False), ('CryoGeneratorI_north.png', 5, 5, False),
        ('CryoGeneratorI_south.png', 5, 5, False), ('CryoGeneratorI_east.png', 5, 5, True),
    ]),
    ('cryo_generator_ii', '低温发生器 II', 'IMPASSABLE_COVER', False, [
        ('CryoGeneratorII_east.png', 5, 5, False), ('CryoGeneratorII_north.png', 5, 5, False),
        ('CryoGeneratorII_south.png', 5, 5, False), ('CryoGeneratorII_east.png', 5, 5, True),
    ]),
    ('cryo_generator_iii', '低温发生器 III', 'IMPASSABLE_COVER', False, [
        ('CryoGeneratorIII_east.png', 5, 5, False), ('CryoGeneratorIII_north.png', 5, 5, False),
        ('CryoGeneratorIII_south.png', 5, 5, False), ('CryoGeneratorIII_east.png', 5, 5, True),
    ]),
    ('sbz_gravship_crate', '引力货箱', 'PASSABLE_COVER', False, [('sbz_GravshipCrateUI.png', 2, 2, False)]),
    ('sbz_large_gravship_crate', '大型引力货箱', 'PASSABLE_COVER', False, [('sbz_LargeGravshipCrateUI.png', 3, 3, False)]),
    ('sbz_long_gravship_crate', '长引力货箱', 'PASSABLE_COVER', False, [('sbz_LongGravshipCrateUI.png', 3, 1, False)]),
    ('sbz_crate_3x2', '引力货箱 3×2', 'PASSABLE_COVER', False, [('sbz_2x3GravshipCrateUI.png', 3, 2, False)]),
    ('sbz_crate_4x2', '引力货箱 4×2', 'PASSABLE_COVER', False, [('sbz_2x4GravshipCrateUI.png', 4, 2, False)]),
    ('sbz_crate_4x3', '引力货箱 4×3', 'PASSABLE_COVER', False, [('sbz_3x4GravshipCrateUI.png', 4, 3, False)]),
    ('sbz_crate_5x3', '引力货箱 5×3', 'PASSABLE_COVER', False, [('sbz_3x5GravshipCrateUI.png', 5, 3, False)]),
    ('refrigerated_box_trucks', '冷藏货车', 'IMPASSABLE_COVER', False, [
        ('Refrigerated_Box_Trucks_east.png', 2, 3, False), ('Refrigerated_Box_Trucks_north.png', 3, 2, False),
        ('Refrigerated_Box_Trucks_south.png', 3, 2, False), ('Refrigerated_Box_Trucks_east.png', 2, 3, True),
    ]),
    ('barrel_a', '木桶 A', 'PASSABLE_COVER', True, [
        ('Barrel_A_east.png', 1, 1, False), ('Barrel_A_north.png', 1, 1, False),
        ('Barrel_A_south.png', 1, 1, False), ('Barrel_A_east.png', 1, 1, True),
    ]),
    ('barrel_b', '木桶 B', 'PASSABLE_COVER', True, [
        ('Barrel_B_east.png', 1, 2, False), ('Barrel_B_north.png', 2, 1, False),
        ('Barrel_B_south.png', 2, 1, False), ('Barrel_B_east.png', 1, 2, True),
    ]),
    ('bundle_a', '补给捆 A', 'PASSABLE_COVER', False, [
        ('Bundle_A_east.png', 2, 2, False), ('Bundle_A_north.png', 2, 2, False),
        ('Bundle_A_south.png', 2, 2, False), ('Bundle_A_east.png', 2, 2, True),
    ]),
    ('bundle_b', '补给捆 B', 'PASSABLE_COVER', False, [
        ('Bundle_B_east.png', 2, 2, False), ('Bundle_B_north.png', 2, 2, False),
        ('Bundle_B_south.png', 2, 2, False), ('Bundle_B_east.png', 2, 2, True),
    ]),
    ('bundle_c', '补给捆 C', 'PASSABLE_COVER', False, [('Bundle_C.png', 2, 2, False)]),
    ('canister_a', '罐 A', 'PASSABLE_COVER', True, [
        ('Canister_A_east.png', 1, 1, False), ('Canister_A_north.png', 1, 1, False),
        ('Canister_A_south.png', 1, 1, False), ('Canister_A_east.png', 1, 1, True),
    ]),
    ('crate_a', '箱子 A', 'PASSABLE_COVER', True, [
        ('Crate_A_east.png', 1, 1, False), ('Crate_A_north.png', 1, 1, False),
        ('Crate_A_south.png', 1, 1, False), ('Crate_A_east.png', 1, 1, True),
    ]),
    ('crate_b', '箱子 B', 'PASSABLE_COVER', True, [
        ('Crate_B_east.png', 1, 1, False), ('Crate_B_north.png', 1, 1, False),
        ('Crate_B_south.png', 1, 1, False), ('Crate_B_east.png', 1, 1, True),
    ]),
    ('crate_c', '箱子 C', 'PASSABLE_COVER', True, [
        ('Crate_C_east.png', 1, 2, False), ('Crate_C_north.png', 2, 1, False),
        ('Crate_C_south.png', 2, 1, False), ('Crate_C_east.png', 1, 2, True),
    ]),
    ('crate_d', '箱子 D', 'PASSABLE_COVER', True, [
        ('Crate_D_east.png', 1, 2, False), ('Crate_D_north.png', 2, 1, False),
        ('Crate_D_south.png', 2, 1, False), ('Crate_D_east.png', 1, 2, True),
    ]),
    ('crate_e', '箱子 E', 'PASSABLE_COVER', True, [('Crate_E_east.png', 2, 2, False)]),
    ('crate_f', '箱子 F', 'PASSABLE_COVER', True, [('Crate_F_east.png', 2, 2, False)]),
    ('crate_g', '箱子 G', 'PASSABLE_COVER', True, [('Crate_G.png', 2, 2, False)]),
    ('african_violet', '非洲紫罗兰', 'OPEN', False, [
        ('AfricanViolet_east.png', 1, 1, False), ('AfricanViolet_north.png', 1, 1, False),
        ('AfricanViolet_south.png', 1, 1, False), ('AfricanViolet_west.png', 1, 1, False),
    ]),
    ('aquarium', '水族箱', 'PASSABLE_COVER', False, [('Aquarium.png', 1, 1, False)]),
    ('aquarium_basic', '基础水族箱', 'PASSABLE_COVER', False, [('AquariumBasic.png', 1, 1, False)]),
    ('atwood_candles', '阿特伍德蜡烛', 'OPEN', False, [
        ('AtwoodCandles_east.png', 1, 1, False), ('AtwoodCandles_north.png', 1, 1, False),
        ('AtwoodCandles_south.png', 1, 1, False), ('AtwoodCandles_west.png', 1, 1, False),
    ]),
    ('house_plant', '室内盆栽', 'IMPASSABLE_COVER', False, [
        ('HousePlant_east.png', 1, 1, False), ('HousePlant_north.png', 1, 1, False),
        ('HousePlant_south.png', 1, 1, False), ('HousePlant_west.png', 1, 1, False),
    ]),
    ('water_plant', '水生植物', 'OPEN', False, [
        ('WaterPlant_east.png', 1, 1, False), ('WaterPlant_north.png', 1, 1, False),
        ('WaterPlant_south.png', 1, 1, False), ('WaterPlant_west.png', 1, 1, False),
    ]),
]

items = []
for base, label, kind, tintable, variants in SPECS:
    baked = [dict(bake(src, base, i, w, h, mirror), kind=kind) for i, (src, w, h, mirror) in enumerate(variants)]
    first = baked[0]
    items.append({
        'id': base,
        'label': label,
        'base': base,
        'orientation': 'r0',
        'kind': kind,
        'tintable': tintable,
        'w': first['w'],
        'h': first['h'],
        'pieces': [{'file': first['file'], 'col': 0, 'row': 0}],
        'complete': True,
        'variants': [{'w': v['w'], 'h': v['h'], 'pieces': [{'file': v['file'], 'col': 0, 'row': 0}]} for v in baked],
    })
print('baked items', len(items))
import json
with open(os.path.join(ROOT, 'data', 'mapgen', 'new_furniture_catalog.json'), 'w', encoding='utf8') as f:
    json.dump({'_comment': '新家具变体目录（由 tools/asset_tools/bake_new_furniture.py 生成）', 'items': items}, f, ensure_ascii=False, indent=2)
