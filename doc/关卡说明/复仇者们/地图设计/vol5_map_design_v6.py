
# -*- coding: utf-8 -*-
"""第五章 winter_palace_01 地图设计 v4（手工设计：显式坐标，无随机/噪声/算法）
   v4：去掉白色 spatter/poolsoft 污渍（改成油污/潮渍/灰尘/碎石/破沙袋），
       广场加石砌步道+柱础+2×2 方柱，台球室，东区走廊与房间补细节。
"""
import json, os, sys
from collections import deque
from PIL import Image, ImageDraw, ImageFont

ROOT = r"D:\Genshin_chess\game"
CELL = 32
W, H = 150, 50

MAN = json.load(open(os.path.join(ROOT, "data/mapgen/editor_assets.json"), encoding="utf-8"))
BY_NAME = {}; BY_ID = {}
for tab in MAN["tabs"]:
    for it in tab["items"]:
        BY_ID[it["id"]] = it
        BY_NAME.setdefault((tab["id"], it["label"]), it["id"])
        BY_NAME.setdefault((tab["id"], it["id"]), it["id"])
def item_of(tab, name):
    k = (tab, name)
    if k not in BY_NAME: raise KeyError("素材清单里没有：%s / %s" % (tab, name))
    return BY_ID[BY_NAME[k]]

# ============================================================ 1. 地面
T = {}
def fill(x0, y0, x1, y1, name):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            T[(x, y)] = name

# 西区（A2 侧门外场）
fill(0, 25, 49, 49, "soil")
fill(0, 35, 49, 41, "flagstone")
fill(0, 33, 49, 34, "packeddirt")
fill(0, 42, 49, 43, "packeddirt")
fill(2, 27, 10, 32, "gravel")
fill(13, 26, 20, 31, "mud")
fill(23, 26, 30, 31, "mossy")
fill(40, 44, 47, 48, "gravel")
fill(2, 44, 8, 48, "mossy")
fill(33, 44, 38, 48, "mud")
fill(1, 26, 6, 29, "woodfloor")

# 中区（广场）
fill(50, 0, 74, 49, "tilestone")
fill(50, 0, 74, 2, "flagstone")
fill(50, 47, 74, 49, "flagstone")
fill(51, 3, 51, 46, "flagstone")
fill(73, 3, 73, 46, "flagstone")
fill(61, 4, 63, 45, "carpet")                # 中央红毯
fill(59, 4, 60, 45, "pavedtile")             # 红毯两侧深色石砌甬道
fill(64, 4, 65, 45, "pavedtile")
for (a, b, c, d) in [(54, 10, 59, 15), (66, 10, 71, 15), (54, 22, 59, 27), (66, 22, 71, 27)]:
    fill(a, b, c, d, "flagstone")            # 柱础

# 东区（正门后箱庭）
fill(75, 25, 149, 49, "tilestone")
fill(76, 35, 149, 41, "flagstone")
N_ROOMS = [(77, 85, "woodfloor"), (87, 99, "woodfloor"), (101, 113, "woodfloor"),
           (115, 127, "tilestone"), (129, 141, "tilestone"), (143, 148, "woodfloor")]
for (a, b, t) in N_ROOMS:
    fill(a, 26, b, 33, t)
    fill(a, 43, b, 48, t)
fill(92, 29, 95, 31, "carpet")
fill(105, 44, 108, 46, "carpet")

# ============================================================ 2. 墙 / 工事
WC = {}
def wput(x, y, g): WC[(x, y)] = g
SEAM_GAP = range(36, 41)
for y in range(25, 50): wput(0, y, "bricks")
for x in range(0, 50):  wput(x, 25, "bricks"); wput(x, 49, "bricks")
for y in range(25, 50):
    if y not in SEAM_GAP: wput(49, y, "bricks")
for x in range(50, 75): wput(x, 0, "bricks"); wput(x, 49, "bricks")
for y in range(0, 25):  wput(50, y, "bricks"); wput(74, y, "bricks")
for y in range(25, 50):
    if y not in SEAM_GAP: wput(75, y, "bricks")
for x in range(75, 150): wput(x, 25, "bricks"); wput(x, 49, "bricks")
for y in range(25, 50):
    if y not in SEAM_GAP: wput(149, y, "bricks")

for x in range(1, 8): wput(x, 30, "planks")
for y in range(26, 31): wput(7, y, "planks")

def west_line(x, rock_top, sand_a, sand_b, rock_bot):
    for y in rock_top: wput(x, y, "rock")
    for y in sand_a:   wput(x, y, "sandbags")
    for y in sand_b:   wput(x, y, "sandbags")
    for y in rock_bot: wput(x, y, "rock")
west_line(13, range(26, 31), range(31, 37), range(40, 45), range(45, 49))
west_line(25, range(26, 30), range(30, 36), range(39, 44), range(44, 49))
west_line(37, range(26, 33), range(33, 40), range(43, 47), range(47, 49))

# 广场：4 根 2×2 方柱（smooth）+ 2 道沙袋
PILLARS = []
for (bx, by) in [(56, 12), (68, 12), (56, 24), (68, 24)]:
    for dy in range(2):
        for dx in range(2):
            wput(bx + dx, by + dy, "bricks")
            PILLARS.append((bx + dx, by + dy))
for y in range(28, 35): wput(58, y, "sandbags")
for y in range(28, 35): wput(66, y, "sandbags")

ROOM_DOORS = [80, 93, 107, 121, 135, 146]
for x in range(76, 149):
    if x not in ROOM_DOORS:
        wput(x, 34, "planks"); wput(x, 42, "planks")
for x in (86, 100, 114, 128, 142):
    for y in range(26, 34): wput(x, y, "planks")
    for y in range(43, 49): wput(x, y, "planks")

for (x, grp, gap) in [(138, "sandbags", 38), (124, "fence:Brickfence_short", 37),
                      (110, "sandbags", 38), (96, "fence:Solidfence", 35),
                      (82, "sandbags", 38)]:
    for y in range(35, 42):
        if y == gap: continue
        wput(x, y, grp)

DOORS = {}
DOORS[(7, 28)] = ("door_wallplanks", 1)
for x in ROOM_DOORS:
    DOORS[(x, 34)] = ("door_wallplanks", 0)
    DOORS[(x, 42)] = ("door_wallplanks", 0)

# ============================================================ 3. 家具
PROPS = []
def P(name, x, y): PROPS.append((name, x, y))
# ---- 西区哨位 / 营地 / 工事旁 ----
P("shelf_side", 2, 26); P("tableshort_back", 4, 27); P("atwood_candles", 4, 26); P("african_violet", 5, 29)
P("crate_a", 11, 33); P("barrel_a", 12, 34); P("crate_b", 14, 33); P("crate_c", 15, 33)
P("canister_a", 14, 42); P("barrel_b", 11, 43)
P("tablelong_back", 18, 35); P("tablelong_back", 31, 39); P("tablelong_back", 44, 35)
P("bundle_a", 20, 27); P("crate_e", 26, 28)
P("crate_a", 26, 45); P("barrel_a", 27, 46); P("bundle_b", 29, 44)
P("target", 15, 47); P("target", 17, 47); P("target", 19, 44)
P("tablesmithingfueled_side", 40, 35)
P("crate_d", 41, 45); P("barrel_b", 45, 45)
P("water_plant", 4, 34); P("african_violet", 6, 35); P("atwood_candles", 8, 34)
P("tableshort_back", 6, 36); P("tableshort_back", 23, 39)
P("barrel_a", 34, 42); P("crate_a", 35, 34); P("crate_a", 9, 30)
P("water_plant", 46, 42); P("african_violet", 43, 32)
P("barrel_a", 38, 46); P("crate_b", 22, 44); P("canister_a", 30, 42)
P("crate_a", 47, 44); P("atwood_candles", 46, 33); P("bundle_c", 42, 26)
# ---- 广场 ----
for (x, y) in [(60, 6), (60, 12), (60, 18), (60, 24), (60, 30), (60, 36), (60, 42),
               (64, 6), (64, 12), (64, 18), (64, 24), (64, 30), (64, 36), (64, 42)]:
    P("atwood_candles", x, y)
P("armchair_back", 53, 14); P("armchair_back", 71, 14)
P("armchair_back", 53, 22); P("armchair_back", 71, 22)
P("armchair_back", 53, 32); P("armchair_back", 71, 32)
P("water_plant", 54, 4); P("water_plant", 70, 4); P("water_plant", 54, 46); P("water_plant", 70, 46)
P("african_violet", 56, 4); P("african_violet", 68, 4); P("african_violet", 56, 46); P("african_violet", 68, 46)
P("tableshort_back", 55, 30); P("tableshort_back", 69, 30)
P("house_plant", 52, 20); P("house_plant", 72, 20)
P("chesstable", 53, 38); P("chesstable", 71, 38)
P("atwood_candles", 56, 6); P("atwood_candles", 68, 6); P("atwood_candles", 56, 44); P("atwood_candles", 68, 44)
# ---- 东区 北排房间 ----
P("doublebed_back", 79, 27); P("armchair_side", 83, 29); P("atwood_candles", 78, 32)
P("house_plant", 84, 27); P("african_violet", 81, 32); P("chesstable", 83, 32); P("tableshort_back", 78, 29)
P("shelf_back", 88, 26); P("shelf_back", 95, 26); P("shelf_side", 87, 29)
P("tablelong_back", 93, 29); P("diningchair_back", 92, 30); P("diningchair_front", 94, 30)
P("african_violet", 98, 27); P("atwood_candles", 98, 32); P("house_plant", 99, 30)
P("tablelong_back", 106, 27); P("diningchair_back", 105, 27); P("diningchair_back", 107, 27)
P("diningchair_front", 105, 29); P("diningchair_front", 107, 29)
P("water_plant", 111, 27); P("atwood_candles", 101, 26); P("stool_side", 109, 31)
P("shelf_side", 102, 27); P("house_plant", 112, 33); P("crate_a", 112, 26)
P("tablestovefueled_side", 116, 26); P("shelf_side", 119, 28); P("barrel_a", 124, 30)
P("crate_a", 126, 27); P("canister_a", 121, 32); P("barrel_a", 116, 32); P("shelf_back", 123, 26)
P("tableshort_back", 126, 31); P("canister_a", 117, 31); P("atwood_candles", 127, 33)
P("crate_e", 130, 27); P("crate_b", 133, 30); P("barrel_b", 137, 27); P("bundle_a", 139, 30)
P("canister_a", 135, 32); P("crate_c", 132, 32); P("barrel_a", 141, 27); P("crate_d", 134, 26)
P("barrel_b", 138, 31); P("crate_a", 129, 32)
P("crate_a", 145, 27); P("barrel_a", 147, 31); P("shelf_side", 143, 29); P("atwood_candles", 147, 27); P("bundle_a", 146, 28)
# ---- 东区 南排房间 ----
P("bed_back", 79, 43); P("bed_back", 81, 43); P("bed_back", 83, 43)
P("crate_a", 77, 47); P("atwood_candles", 84, 46); P("shelf_side", 77, 44); P("crate_b", 85, 47)
P("bed_back", 89, 43); P("bed_back", 91, 43); P("bed_back", 93, 43)
P("tableshort_back", 96, 44); P("diningchair_back", 97, 44); P("african_violet", 98, 47); P("crate_a", 87, 47)
P("crate_a", 95, 47); P("armchair_side", 99, 45)
P("billiardstable", 106, 44); P("armchair_back", 103, 44); P("armchair_back", 110, 44)
P("atwood_candles", 104, 46); P("atwood_candles", 109, 46); P("water_plant", 101, 47); P("armchair_side", 112, 44)
P("tablesmithingfueled_side", 116, 43); P("shelf_side", 119, 43); P("crate_a", 124, 46)
P("barrel_a", 121, 43); P("crate_c", 126, 44); P("tablesculpting_side", 123, 43); P("canister_a", 127, 47)
P("shelf_side", 130, 43); P("shelf_side", 132, 43); P("crate_e", 135, 44); P("bundle_c", 138, 44)
P("canister_a", 133, 47); P("canister_a", 135, 47); P("barrel_a", 141, 47); P("crate_b", 131, 47); P("bundle_a", 129, 46)
P("tableshort_back", 145, 44); P("diningchair_back", 146, 45); P("target", 143, 44); P("crate_a", 147, 47)
P("shelf_side", 144, 46); P("atwood_candles", 148, 44)
# ---- 东区主通道 ----
P("water_plant", 77, 36); P("water_plant", 77, 40); P("water_plant", 148, 36); P("water_plant", 148, 40)
P("crate_a", 139, 35); P("crate_a", 95, 35); P("barrel_a", 137, 41); P("barrel_a", 125, 41)
P("barrel_a", 83, 41); P("atwood_candles", 120, 35); P("atwood_candles", 104, 41)
P("crate_a", 78, 35); P("barrel_a", 79, 41); P("crate_b", 84, 35); P("crate_a", 85, 41)
P("barrel_b", 89, 35); P("canister_a", 91, 41); P("crate_a", 92, 35); P("barrel_b", 90, 40)
P("crate_b", 99, 35); P("barrel_a", 100, 41); P("crate_a", 101, 35); P("atwood_candles", 105, 36)
P("crate_a", 108, 41); P("barrel_a", 109, 35); P("crate_b", 112, 41); P("crate_a", 113, 35)
P("canister_a", 114, 41); P("crate_a", 116, 35); P("barrel_a", 117, 41); P("crate_b", 119, 35)
P("crate_a", 120, 41); P("barrel_a", 123, 35); P("crate_a", 125, 35); P("crate_b", 127, 41)
P("crate_a", 128, 35); P("barrel_a", 129, 41); P("crate_a", 131, 35); P("crate_b", 132, 41)
P("canister_a", 133, 35); P("crate_a", 136, 35); P("crate_a", 143, 35); P("crate_b", 144, 41)

# ============================================================ 4. 装饰层
GRASS = []
def G(name, x, y): GRASS.append((name, x, y))
for (x, y, n) in [
    (2,31,"grassa"),(3,32,"bush"),(5,31,"dandelion"),(6,32,"daylily"),(9,29,"grassa"),
    (11,27,"rosea"),(11,29,"grassa"),(12,31,"haygrassa"),(14,31,"mossa"),(15,29,"dandelionb"),
    (17,27,"grassa"),(18,29,"bush"),(19,31,"daylily"),(22,27,"astragalusa"),(22,29,"grassa"),
    (23,30,"haygrassa"),(24,27,"mossb"),(26,31,"grassa"),(28,27,"dandelion"),(29,29,"rosea"),
    (30,31,"grassa"),(32,27,"healroot"),(34,29,"bush"),(35,31,"grassa"),(36,26,"dandelionc"),
    (38,29,"mossa"),(39,31,"grassa"),(41,27,"haygrassa"),(42,29,"dandelion"),(43,31,"grassa"),
    (44,30,"rosea"),(46,27,"bush"),(47,31,"grassa"),(48,29,"daylily"),
    (2,45,"grassa"),(3,47,"bush"),(4,48,"grassa"),(6,45,"dandelion"),(7,47,"daylily"),
    (9,44,"grassa"),(10,46,"haygrassa"),(11,48,"mossa"),(14,45,"grassa"),(16,46,"dandelionb"),
    (16,48,"grassa"),(18,44,"bush"),(19,46,"rosea"),(21,45,"grassa"),(22,47,"daylily"),
    (23,48,"astragalusa"),(24,45,"grassa"),(26,46,"haygrassa"),(27,48,"mossa"),(28,44,"dandelion"),
    (30,47,"grassa"),(31,46,"bush"),(32,48,"grassa"),(34,45,"rosea"),(39,45,"grassa"),
    (40,47,"mossa"),(41,48,"grassa"),(42,44,"dandelionc"),(43,46,"haygrassa"),(44,48,"grassa"),
    (45,44,"daylily"),(46,46,"rosea"),(47,48,"grassa"),(48,45,"mossb"),
    (5,34,"grassa"),(6,42,"grassa"),(9,34,"dandelion"),(16,42,"haygrassa"),(22,34,"grassa"),
    (31,42,"grassa"),(39,34,"grassa"),(47,42,"dandelion"),
    (52,4,"mossa"),(72,4,"grassa"),(52,46,"grassa"),(72,46,"dandelion"),(45,28,"grassa"),(46,29,"dandelionb"),
    (3,46,"mossa"),(12,47,"grassa"),(17,46,"bush"),
]:
    G(n, x, y)

TREES = [
    ("treeoaka", 10, 27), ("treebircha", 45, 27), ("treepinea", 2, 46),
    ("treeoaka", 20, 47), ("treepinea", 33, 47),
    ("treeoakb", 52, 6), ("treebircha", 72, 6), ("treeoakb", 52, 43), ("treepinea", 72, 43),
]

DEBRIS = [
    ("debrisstone_a", 4, 38), ("debrisstone_b", 15, 39), ("debrisstone_c", 24, 36),
    ("debrisstone_a", 27, 40), ("debrisstone_b", 36, 37), ("debrisstone_a", 43, 39),
    ("debrisstone_c", 7, 31), ("debrisstone_b", 21, 30), ("debrisstone_a", 29, 27),
    ("debrisstone_c", 35, 45), ("debrisstone_b", 12, 46), ("debrisstone_a", 40, 46),
    ("debrisstone_a", 57, 14), ("debrisstone_b", 67, 13), ("debrisstone_c", 58, 26),
    ("debrisstone_a", 67, 27), ("debrisstone_b", 57, 44), ("debrisstone_c", 69, 43),
    ("debrisstone_a", 86, 36), ("debrisstone_b", 100, 39), ("debrisstone_c", 113, 37),
    ("debrisstone_a", 122, 40), ("debrisstone_b", 131, 36), ("debrisstone_c", 140, 39),
    ("debrisstone_a", 145, 37), ("debrisstone_c", 54, 12), ("debrisstone_a", 68, 15),
    ("debrisstone_b", 60, 23), ("debrisstone_a", 65, 37), ("debrisstone_b", 55, 41),
]

FILTH = []
def F(p, x, y): FILTH.append((p, x, y))
# 西区：油污/潮渍/灰尘/碎石/破沙袋
for (p, x, y) in [
    ("assets/filth/liquidfuel/liquidfuela.png", 10, 39), ("assets/filth/liquidfuel/liquidfuela.png", 35, 36),
    ("assets/filth/corpsebile/bilea.png", 7, 40), ("assets/filth/corpsebile/bileb.png", 8, 40),
    ("assets/filth/corpsebile/bilec.png", 17, 33), ("assets/filth/corpsebile/bilea.png", 18, 33),
    ("assets/filth/ash/asha.png", 28, 33), ("assets/filth/ash/ashb.png", 12, 31),
    ("assets/filth/rubblerock/rubblea.png", 12, 26), ("assets/filth/rubblerock/rubblea.png", 24, 26),
    ("assets/filth/rubblerock/rubblea.png", 38, 26), ("assets/filth/rubblerock/rubblea.png", 14, 47),
    ("assets/filth/rubblerock/rubblea.png", 29, 28), ("assets/filth/rubblerock/rubblea.png", 45, 44),
    ("assets/filth/rubblesandbags/sandbagsa.png", 12, 34), ("assets/filth/rubblesandbags/sandbagsa.png", 24, 36),
    ("assets/filth/rubblesandbags/sandbagsa.png", 36, 41), ("assets/filth/rubblesandbags/sandbagsa.png", 14, 46),
    ("assets/filth/rubblebuilding/slagbitsa.png", 20, 38), ("assets/filth/rubblebuilding/slagbitsa.png", 32, 40),
    # 广场
    ("assets/filth/ash/ashb.png", 59, 15), ("assets/filth/corpsebile/bilea.png", 65, 28),
    ("assets/filth/ash/asha.png", 53, 10), ("assets/filth/corpsebile/bileb.png", 70, 40),
    ("assets/filth/ash/asha.png", 60, 20), ("assets/filth/ash/ashb.png", 62, 33),
    ("assets/filth/rubblerock/rubblea.png", 55, 20), ("assets/filth/rubblerock/rubblea.png", 69, 33),
    ("assets/filth/rubblerock/rubblea.png", 62, 46),
    ("assets/filth/rubblebuilding/slagbitsa.png", 52, 47), ("assets/filth/rubblebuilding/slagbitsa.png", 70, 47),
    ("assets/filth/rubblebuilding/slagbitsa.png", 54, 2), ("assets/filth/rubblebuilding/slagbitsa.png", 60, 30),
    ("assets/filth/rubblesandbags/sandbagsa.png", 56, 36), ("assets/filth/rubblesandbags/sandbagsa.png", 67, 26),
    # 东区
    ("assets/filth/rubblebuilding/slagbitsa.png", 90, 37), ("assets/filth/rubblebuilding/slagbitsa.png", 100, 38),
    ("assets/filth/rubblebuilding/slagbitsa.png", 118, 37), ("assets/filth/rubblebuilding/slagbitsa.png", 134, 38),
    ("assets/filth/rubblerock/rubblea.png", 86, 36), ("assets/filth/rubblerock/rubblea.png", 105, 40),
    ("assets/filth/rubblerock/rubblea.png", 122, 37), ("assets/filth/rubblerock/rubblea.png", 140, 36),
    ("assets/filth/rubblesandbags/sandbagsa.png", 139, 38), ("assets/filth/rubblesandbags/sandbagsa.png", 81, 38),
    ("assets/filth/rubblesandbags/sandbagsa.png", 95, 36), ("assets/filth/rubblesandbags/sandbagsa.png", 111, 39),
    ("assets/filth/ash/ashb.png", 98, 39), ("assets/filth/ash/ashc.png", 115, 36),
    ("assets/filth/corpsebile/bilea.png", 83, 31), ("assets/filth/corpsebile/bileb.png", 96, 28),
    ("assets/filth/corpsebile/bilec.png", 112, 45), ("assets/filth/corpsebile/bilea.png", 125, 31),
    ("assets/filth/corpsebile/bileb.png", 138, 44), ("assets/filth/liquidfuel/liquidfuela.png", 118, 31),
    ("assets/filth/liquidfuel/liquidfuela.png", 101, 39),
] + [("assets/filth/ash/asha.png", x, y) for (x, y) in
     [(80,30),(90,30),(104,30),(118,30),(132,30),(146,30),(80,45),(92,45),(104,45),(118,45),(132,45),(146,45)]]:
    F(p, x, y)

SPAWNS = {
    "A2": [(2, 36), (2, 38), (3, 37), (3, 39)],
    "A5": [(147, 36), (147, 38), (146, 37), (146, 39)],
    "BOSS": [(62, 14), (62, 22)],
    "ALYOSHA": [(62, 45)],
}

# ============================================================ 5. 自检
def footprint_of(name):
    it = item_of("furniture", "furniture:" + name)
    return it.get("w", 1), it.get("h", 1), it.get("kind", "OPEN")
errors = []
prop_cells = {}
for (name, x, y) in PROPS:
    w, h, kind = footprint_of(name)
    for dy in range(h):
        for dx in range(w):
            c = (x + dx, y + dy)
            if T.get(c) is None: errors.append("家具落在镂空区: %s @ %s" % (name, c)); continue
            if c in WC: errors.append("家具压墙: %s @ %s (%s)" % (name, c, WC[c]))
            if c in DOORS: errors.append("家具压门: %s @ %s" % (name, c))
            if c in prop_cells: errors.append("家具重叠: %s @ %s 与 %s" % (name, c, prop_cells[c]))
            prop_cells[c] = name
tree_cells = set()
for (name, x, y) in TREES:
    c = (x, y)
    if T.get(c) is None: errors.append("树在镂空区: %s" % (c,))
    if c in WC or c in DOORS: errors.append("树压墙/门: %s" % (c,))
    if c in prop_cells: errors.append("树压家具: %s" % (c,))
    tree_cells.add(c)
for (name, x, y) in GRASS:
    c = (x, y)
    if T.get(c) is None or c in WC or c in DOORS or c in prop_cells or c in tree_cells:
        errors.append("草丛位置非法: %s %s" % (name, c))
for (name, x, y) in DEBRIS:
    c = (x, y)
    if T.get(c) is None or c in WC or c in DOORS or c in prop_cells or c in tree_cells:
        errors.append("碎石位置非法: %s %s" % (name, c))
for (i, x, y) in FILTH:
    if T.get((x, y)) is None: errors.append("污渍在镂空区: %s %s" % (i, (x, y)))
BLOCK_GROUPS = {"bricks", "planks", "smooth", "rock"}
blocked = {(x, y) for (x, y), g in WC.items() if g in BLOCK_GROUPS and (x, y) not in DOORS}
blocked |= tree_cells
for (name, x, y) in PROPS:
    if name == "house_plant": blocked.add((x, y))
def flood(start):
    seen = {start}; q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= nx < W and 0 <= ny < H): continue
            if T.get((nx, ny)) is None or (nx, ny) in blocked or (nx, ny) in seen: continue
            seen.add((nx, ny)); q.append((nx, ny))
    return seen
a2 = flood((2, 36)); a5 = flood((147, 36))
free = {(x, y) for y in range(H) for x in range(W) if T.get((x, y)) is not None and (x, y) not in blocked}
print("errors", len(errors))
for e in errors[:20]: print("  ", e)
print("free", len(free), "A2 reach", len(a2), "A5 reach", len(a5),
      "merged", bool(a2 & a5), "unreachable", len(free - (a2 | a5)))
print("A2->boss", (62, 14) in a2, "A5->boss", (62, 14) in a5)

# ============================================================ 6. 渲染
CACHE = {}
def imgpath(path):
    if path not in CACHE: CACHE[path] = Image.open(path).convert("RGBA")
    return CACHE[path]
def asset_file(tab, name):
    return os.path.join(ROOT, item_of(tab, name)["pieces"][0]["file"])

canvas = Image.new("RGBA", (W * CELL, H * CELL), (11, 14, 19, 255))
for (x, y), n in T.items():
    canvas.alpha_composite(imgpath(os.path.join(ROOT, "assets/tiles/%s.png" % n)), (x * CELL, y * CELL))
for (fid, x, y) in FILTH:
    canvas.alpha_composite(imgpath(os.path.join(ROOT, fid)), (x * CELL, y * CELL))
for (n, x, y) in GRASS:
    canvas.alpha_composite(imgpath(asset_file("grass", n)), (x * CELL, y * CELL))
for (n, x, y) in DEBRIS:
    canvas.alpha_composite(imgpath(asset_file("debris", n)), (x * CELL, y * CELL))
GROUP_DIR = {"bricks": "assets/ui/wall/wall_atlas_bricks", "smooth": "assets/ui/wall/wall_atlas_smooth",
             "planks": "assets/ui/wall/wall_atlas_planks", "rock": "assets/ui/wall/rock_atlas",
             "sandbags": "assets/ui/wall/sandbags_atlas"}
def group_dir(g):
    if g.startswith("fence:"): return "assets/ui/fence/" + g.split(":", 1)[1]
    return GROUP_DIR[g]
def variant_label(x, y, g):
    mask = 0
    for (dx, dy, bit) in [(0, -1, 1), (1, 0, 2), (0, 1, 4), (-1, 0, 8)]:
        n = (x + dx, y + dy)
        ng = WC.get(n)
        if (ng is not None and ng == g) or n in DOORS: mask |= bit
    return "r%dc%d" % (3 - mask // 4, mask % 4)
for (x, y), g in WC.items():
    canvas.alpha_composite(imgpath(os.path.join(ROOT, group_dir(g), variant_label(x, y, g) + ".png")), (x * CELL, y * CELL))
for (x, y), (dname, rot) in DOORS.items():
    d = imgpath(asset_file("door", dname))
    if rot % 2 == 1: d = d.rotate(-90, expand=True)
    canvas.alpha_composite(d, (x * CELL, y * CELL))
for (name, x, y) in PROPS:
    it = item_of("furniture", "furniture:" + name)
    for p in it["pieces"]:
        f = p["file"]; fp = os.path.join(ROOT, f)
        if not os.path.exists(fp): fp = os.path.join(ROOT, "assets/ui/furniture", f)
        canvas.alpha_composite(imgpath(fp), ((x + p["col"]) * CELL, (y + p["row"]) * CELL))
for (n, x, y) in TREES:
    t = imgpath(asset_file("tree", n))
    canvas.alpha_composite(t, (int((x + 0.5) * CELL - t.width / 2), int(y * CELL - t.height / 2)))

ov = Image.new("RGBA", canvas.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
font = ImageFont.truetype(r"C:\Windows\Fonts\msyh.ttc", 26)
for name, pts in SPAWNS.items():
    col = (90, 255, 140, 255) if name in ("A2", "A5") else ((255, 80, 80, 255) if name == "BOSS" else (110, 190, 255, 255))
    for (x, y) in pts:
        d.rectangle([x*CELL, y*CELL, (x+1)*CELL-1, (y+1)*CELL-1], outline=col, width=3)
        d.ellipse([x*CELL+9, y*CELL+9, (x+1)*CELL-9, (y+1)*CELL-9], fill=col)
d.text((8, 8), "镂空（void）：无地基 / 不可通行 / 不画任何图块", font=font, fill=(210, 220, 235, 235))
d.text((8, 25*CELL-36), "A2 预备队 西区 50×25（由西向东）", font=font, fill=(255, 255, 255, 235))
d.text((52*CELL, 4), "广场 25×50", font=font, fill=(255, 255, 255, 235))
d.text((77*CELL, 25*CELL-36), "A5 特勤队 东区 75×25（由东向西）", font=font, fill=(255, 255, 255, 235))
canvas.alpha_composite(ov)

out = r"D:\Genshin_chess\_rollback\vol5_map_design_preview_v6.png"
rgb = canvas.convert("RGB")
rgb.resize((W*CELL//2, H*CELL//2), Image.LANCZOS).save(out)
CROP = r"D:\Genshin_chess\_rollback"
rgb.crop((0, 25*CELL, 50*CELL, 50*CELL)).save(os.path.join(CROP, "_v6_crop_west.png"))
rgb.crop((50*CELL, 0, 75*CELL, 50*CELL)).save(os.path.join(CROP, "_v6_crop_center.png"))
rgb.crop((75*CELL, 25*CELL, 113*CELL, 50*CELL)).save(os.path.join(CROP, "_v6_crop_east1.png"))
rgb.crop((113*CELL, 25*CELL, 150*CELL, 50*CELL)).save(os.path.join(CROP, "_v6_crop_east2.png"))
print("saved", out)
