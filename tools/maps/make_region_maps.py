"""Builds the journey's region maps (평택 휴게소, 대전역, 부산항).

Each region has its own layout and look ("theme"): a jammed expressway and
its rest area, a subway platform with stopped trains, and a container port
with the evacuation ship. Same schema as assets/data/map_block.json plus:
  theme   "highway" | "subway" | "port"   (ground and lamps, see WorldDecor)
  indoor  true for underground maps (no rain)
  decor   flat markings and set pieces, visual only
  blocks  solid non-building pieces (guardrail, jersey, pillar, water, ...)
  buildings[].loot false = a vehicle or stack with nothing to search
  mirror  axes MapShuffle may flip the map on each run ("x" east-west,
          "z" north-south); the port keeps its sea to the south
Run from the repo root:  python3 tools/maps/make_region_maps.py
"""
import json

SIZE = [75.0, 50.0]


def opening(oid, label, side, offset=0.5, width=1.875):
    return {"id": oid, "label": label, "side": side, "offset": offset, "width": width}


def shelter(name, kind, rect, color, sign, floor, outfit, openings, spots):
    return {"name": name, "kind": kind, "rect": rect, "wall": 0.5, "height": 1.5, "color": color,
            "sign_color": sign, "floor": floor, "zombie_outfit": outfit, "openings": openings,
            "spots": [{"label": l, "pos": p} for l, p in spots]}


def safehouse(name, rect, workbench, labels):
    n, s, w, e = labels
    return {"name": name, "rect": rect, "wall": 0.5, "height": 1.3, "workbench": workbench, "openings": [
        opening("door", s, "south", 0.5, 2.25), opening("north", n, "north"),
        opening("west", w, "west"), opening("east", e, "east")]}


def car(name, rect, side, color, loot=True, **kw):
    d = {"name": name, "kind": "car", "rect": rect, "color": color, "sign_color": "f2f2f2",
         "loot_side": side, "height": 1.4, "loot": loot}
    d.update(kw)
    return d


def truck(name, rect, side, color, text="", loot=True, facing="east"):
    d = {"name": name, "kind": "truck", "rect": rect, "color": color, "loot_side": side,
         "height": 2.6, "loot": loot, "facing": facing}
    if text:
        d["text"] = text
    return d


def pyeongtaek():
    vehicles = [
        car("버려진 차", [3, 5, 3.75, 1.875], "south", "6d7480", loot=False),
        truck("택배 트럭", [10, 7.6, 8, 2.4], "north", "e8e4d8", "한빛택배", facing="west"),
        car("버려진 차", [22, 4.8, 3.75, 1.875], "south", "a04838"),
        car("고속버스", [28, 7.3, 9, 2.5], "north", "c8c8c0", loot=True, bus=True, height=2.6, text="우등고속"),
        car("버려진 차", [42, 5.2, 3.75, 1.875], "south", "3a5a8a", loot=False),
        truck("냉동 트럭", [50, 7.4, 8.5, 2.4], "north", "d8dde0", "냉동식품", facing="west"),
        car("버려진 차", [63, 4.9, 3.75, 1.875], "south", "8a8a80"),
        car("버려진 차", [6, 12.6, 3.75, 1.875], "south", "506070", loot=False),
        car("버려진 차", [15, 15.4, 3.75, 1.875], "north", "b8a060"),
        truck("화물 트럭", [24, 12.3, 8, 2.4], "south", "2a6a4a", "건설자재"),
        car("버려진 차", [38, 15.6, 3.75, 1.875], "north", "702a2a", loot=False),
        car("관광버스", [45, 12.4, 9, 2.5], "south", "2a6ab0", loot=True, bus=True, height=2.6, text="관광버스"),
        car("버려진 차", [58, 15.2, 3.75, 1.875], "north", "d8d8d0"),
        truck("화물 트럭", [64, 12.6, 8, 2.4], "south", "9a3a2a", loot=False),
        car("주차된 차", [17.6, 21, 1.875, 3.75], "east", "4a4a52"),
        car("주차된 차", [55.1, 21, 1.875, 3.75], "west", "a8a8a0", loot=False),
    ]
    blocks = []
    for x0, x1 in ((0, 9), (13, 22), (26, 34), (38, 48), (52, 62), (66, 75)):
        blocks.append({"kind": "jersey", "rect": [x0, 10.6, x1 - x0, 0.8], "height": 0.9})
    for x0, x1 in ((0, 4.5), (12.5, 24), (28, 40), (44, 56), (66, 75)):
        blocks.append({"kind": "guardrail", "rect": [x0, 18.7, x1 - x0, 0.3], "height": 0.8})
    decor = [
        {"kind": "asphalt", "rect": [-20, 4, 115, 6.5], "lanes": [2.15, 4.3], "edges": [0.25, 6.25]},
        {"kind": "asphalt", "rect": [-20, 11.5, 115, 6.5], "lanes": [2.15, 4.3], "edges": [0.25, 6.25]},
        {"kind": "asphalt", "rect": [5, 18.5, 7, 32], "lanes": [3.5]},
        {"kind": "asphalt", "rect": [60, 18.5, 6, 11], "lanes": [3.0]},
        {"kind": "parking", "rect": [14, 20.5, 46, 6]},
        {"kind": "asphalt", "rect": [12, 26.5, 63, 3]},
        {"kind": "tiles", "rect": [12, 29.5, 63, 20.5], "color": "a8a296"},
        {"kind": "gantry_sign", "rect": [33, 11.5, 0.5, 6.5], "text": "부산 320 · 대전 140"},
        {"kind": "gantry_sign", "rect": [55, 4, 0.5, 6.5], "text": "서울 65 ↑"},
    ]
    shelters = [
        shelter("휴게소 편의점", "mart", [13, 31, 11, 7.5], "e8e0cc", "e07020", "a29e92", "mart",
                [opening("door", "편의점 문", "east", 0.5, 2.25), opening("back", "편의점 뒷문", "north", 0.8)],
                [("진열대", [3.0, 4.0]), ("냉장 코너", [8.5, 2.0]), ("창고", [8.5, 6.0])]),
        shelter("주유소 정비소", "garage", [52, 30.5, 12, 8], "d0c8b8", "d0a020", "8a8478", "construction",
                [opening("door", "정비소 셔터", "north", 0.4, 2.5), opening("west", "정비소 창", "west")],
                [("공구함", [2.0, 2.0]), ("리프트 옆", [6.5, 5.5]), ("부품 선반", [10.0, 2.0])]),
        shelter("고속도로 순찰대", "police", [55, 41, 13, 7.5], "c0c8d0", "203a6a", "9ea4ae", "police",
                [opening("door", "순찰대 정문", "west", 0.5, 2.25), opening("north", "순찰대 북쪽 창", "north", 0.75)],
                [("무기 보관함", [2.2, 2.0]), ("사물함", [7.0, 1.6]), ("압수품 창고", [10.5, 5.8])]),
        shelter("화물차 기사 쉼터", "office", [12, 41, 12, 7.5], "c8b8a0", "6a4a30", "8e8676", "construction",
                [opening("door", "쉼터 문", "east", 0.5, 2.25), opening("north", "쉼터 북쪽 창", "north", 0.3)],
                [("휴게실 책상", [2.0, 2.0]), ("사물함", [6.0, 5.0]), ("탕비실", [10.0, 2.0])]),
    ]
    return {
        "_note": "평택: 경부고속도로 정체 구간과 휴게소. tools/maps/make_region_maps.py가 만든다.",
        "theme": "highway",
        "mirror": ["x"],
        "size": SIZE,
        "safehouse": safehouse("평택휴게소 본관", [32, 31.5, 11.25, 7.5], [34.8, 32.7],
                               ("본관 북쪽 입구", "본관 정문", "본관 서쪽 창", "본관 동쪽 창")),
        "buildings": vehicles,
        "blocks": blocks,
        "decor": decor,
        "streetlights": [[14, 28], [30, 28], [46, 28], [62, 28], [27, 44], [48, 44], [8.5, 24], [8.5, 40],
                         [11, 11], [24, 11], [36, 11], [50, 11], [64, 11], [38, 20], [48.7, 37], [37.5, 42]],
        "props": [{"kind": "cone", "pos": [7, 19.5]}, {"kind": "cone", "pos": [8.5, 19.8]}, {"kind": "cone", "pos": [10, 19.5]},
                  {"kind": "trash", "pos": [26, 30]}, {"kind": "trash", "pos": [47, 39.5]}, {"kind": "crate", "pos": [49, 31]},
                  {"kind": "crack", "pos": [20, 8.5]}, {"kind": "crack", "pos": [47, 16.5]}],
        "roads": {"horizontal_z": [], "vertical_x": [], "width": 3.4},
        "shelters": shelters,
    }


def daejeon():
    trains = []
    for i, x in enumerate((1, 14, 27)):
        trains.append({"name": "멈춘 전동차", "kind": "train", "rect": [x, 8.6, 12, 3.3], "color": "c8ccd0",
                       "loot_side": "south", "height": 2.6, "loot": i == 1})
    for i, x in enumerate((36, 49, 62)):
        trains.append({"name": "멈춘 전동차", "kind": "train", "rect": [x, 38.1, 12, 3.3], "color": "c8ccd0",
                       "loot_side": "north", "height": 2.6, "loot": i == 1, "stripe": "c8a02a"})
    blocks = []
    for z in (16.5, 33):
        for x in (6, 15, 24, 51, 60, 69):
            blocks.append({"kind": "pillar", "rect": [x - 0.5, z - 0.5, 1.0, 1.0], "height": 4.5})
    blocks.append({"kind": "invisible", "rect": [20, 2, 6, 2], "height": 1.0})
    blocks.append({"kind": "invisible", "rect": [55, 45, 6, 2], "height": 1.0})
    decor = [
        {"kind": "tiles", "rect": [0, 0, 75, 8], "color": "a8a49a"},
        {"kind": "rails", "rect": [-20, 8, 115, 4.5]},
        {"kind": "tiles", "rect": [0, 12.5, 75, 25], "color": "bcb8ac"},
        {"kind": "rails", "rect": [-20, 37.5, 115, 4.5]},
        {"kind": "tiles", "rect": [0, 42, 75, 8], "color": "a8a49a"},
        {"kind": "safety_line", "rect": [0, 12.5, 75, 0.35]},
        {"kind": "safety_line", "rect": [0, 37.15, 75, 0.35]},
        {"kind": "safety_line", "rect": [0, 7.65, 75, 0.35]},
        {"kind": "safety_line", "rect": [0, 42, 75, 0.35]},
        {"kind": "escalator", "rect": [20, 2, 6, 2], "text": "출구 1"},
        {"kind": "escalator", "rect": [55, 45, 6, 2], "text": "출구 4"},
        {"kind": "sign", "pos": [37.5, 15.2], "text": "대전역  Daejeon", "y": 3.6, "px": 80, "color": "8fd0ff"},
        {"kind": "sign", "pos": [37.5, 35.2], "text": "← 판암 · 반석 →", "y": 3.4, "px": 56},
    ]
    shelters = [
        shelter("역내 편의점", "mart", [5, 20, 11, 7.5], "e0e4e6", "2fa84f", "a29e92", "mart",
                [opening("door", "편의점 문", "east", 0.5, 2.25), opening("back", "편의점 뒷문", "north", 0.8)],
                [("진열대", [3.0, 4.0]), ("냉장 코너", [8.5, 2.0]), ("창고", [8.5, 6.0])]),
        shelter("매표소", "office", [59, 20, 11, 7.5], "d8dce0", "2a6ab0", "9aa4a6", "office",
                [opening("door", "매표소 문", "west", 0.5, 2.25), opening("north", "매표소 창구", "north", 0.6)],
                [("금고", [2.0, 2.0]), ("분실물 보관함", [6.0, 5.0]), ("직원 사물함", [9.5, 2.0])]),
        shelter("화장실·창고", "warehouse", [46, 1, 12, 6.3], "c8c4b8", "6a6a6a", "9a968a", "",
                [opening("door", "창고 문", "south", 0.5, 2.25), opening("east", "창고 동쪽 문", "east")],
                [("청소 용품", [2.0, 2.0]), ("비품 상자", [6.0, 4.5]), ("화장실", [10.0, 2.0])]),
        shelter("지하철 경찰센터", "police", [14, 43, 13, 6.5], "c8ccd4", "1e3c8a", "9ea4ae", "police",
                [opening("door", "경찰센터 문", "north", 0.5, 2.25), opening("east", "경찰센터 동쪽 창", "east")],
                [("무기 보관함", [2.2, 2.0]), ("사물함", [7.0, 1.6]), ("압수품 창고", [10.5, 4.6])]),
    ]
    return {
        "_note": "대전: 지하철 대전역 승강장. 멈춘 전동차와 기둥 사이에서 버틴다. tools/maps/make_region_maps.py가 만든다.",
        "theme": "subway",
        "indoor": True,
        "mirror": ["x", "z"],
        "size": SIZE,
        "safehouse": safehouse("역무실", [31.875, 21.25, 11.25, 7.5], [34.8, 22.4],
                               ("역무실 북쪽 창", "역무실 문", "역무실 서쪽 창", "역무실 동쪽 창")),
        "buildings": trains,
        "blocks": blocks,
        "decor": decor,
        "streetlights": [[10, 15], [25, 15], [50, 15], [65, 15], [10, 35], [25, 35], [50, 35], [65, 35], [30, 4], [45, 46], [37.5, 31.5],
                         [37.5, 17.5], [20, 25], [55, 25], [66, 4], [30.5, 45.5], [69, 45.5]],
        "props": [{"kind": "trash", "pos": [18, 21]}, {"kind": "trash", "pos": [56, 29]}, {"kind": "crate", "pos": [48, 23]},
                  {"kind": "crate", "pos": [27, 30]}, {"kind": "bike", "pos": [9, 4]}],
        "roads": {"horizontal_z": [], "vertical_x": [], "width": 3.4},
        "shelters": shelters,
    }


def busan():
    palette = [["b04a30", "2a6a9a"], ["2a7a4a", "c8a02a"], ["2a6a9a", "8a3a5a"], ["c8a02a", "b04a30"],
               ["5a6a7a", "2a7a4a"], ["8a3a5a", "2a6a9a"]]
    stacks = []
    k = 0
    for z in (3, 8.5, 14):
        for x0 in (3, 19, 44, 60):
            stacks.append({"name": "컨테이너", "kind": "container", "rect": [x0, z, 12, 2.6],
                           "colors": palette[k % len(palette)], "tiers": 2 + (k % 2), "height": 3.0,
                           "loot_side": "south", "loot": k in (1, 6, 9, 11), "text": ["HANJIN", "KMTC", "부산", "SM LINE"][k % 4]})
            k += 1
    stacks.append(truck("컨테이너 트럭", [18, 27, 2.4, 7.5], "east", "2a4a8a", facing="south"))
    stacks.append(truck("지게차", [50, 26, 2.4, 5.0], "west", "e0b020", loot=False, facing="north"))
    blocks = [{"kind": "water", "rect": [-2, 42, 79, 10], "height": 1.0}]
    decor = [
        {"kind": "concrete", "rect": [0, 0, 75, 42], "color": "8e8f8a"},
        {"kind": "asphalt", "rect": [-20, 19.2, 115, 3.6], "lanes": [1.8], "line": "e0c040"},
        {"kind": "water", "rect": [-2, 42, 79, 10]},
        {"kind": "crane", "pos": [24, 38], "height": 8.0},
        {"kind": "crane", "pos": [52, 38], "height": 8.0, "color": "c84a2a"},
        {"kind": "ship", "rect": [6, 44.5, 36, 5.5], "name": "피난선 부산호"},
        {"kind": "sign", "pos": [37.5, 41], "text": "출항까지 버텨라", "y": 2.6, "px": 60, "color": "ffd24a"},
    ]
    shelters = [
        shelter("자갈치 수산시장", "mart", [4, 24, 12, 8], "c8d8d8", "1a8a9a", "9aa4a6", "mart",
                [opening("door", "시장 입구", "east", 0.5, 2.25), opening("back", "시장 뒷문", "north", 0.8)],
                [("좌판", [3.0, 4.0]), ("냉동 창고", [9.0, 2.0]), ("상인 창고", [9.5, 6.2])]),
        shelter("세관 창고", "warehouse", [59, 24, 12, 8], "b8a898", "6a4a30", "9a968a", "construction",
                [opening("door", "창고 문", "west", 0.5, 2.5), opening("north", "창고 북쪽 창", "north", 0.75)],
                [("압수품 선반", [2.0, 2.0]), ("화물 상자", [6.0, 5.5]), ("세관 사무실", [10.0, 2.0])]),
        shelter("해양경찰 파출소", "police", [4, 34, 12, 6.5], "c8ccd4", "1e3c8a", "9ea4ae", "police",
                [opening("door", "파출소 정문", "east", 0.5, 2.25), opening("north", "파출소 북쪽 창", "north", 0.75)],
                [("무기 보관함", [2.2, 2.0]), ("사물함", [7.0, 1.6]), ("구명 장비", [10.0, 4.6])]),
        shelter("선박 수리소", "garage", [59, 34, 12, 6.5], "d0c8b8", "c8a02a", "8a8478", "construction",
                [opening("door", "수리소 셔터", "west", 0.5, 2.5), opening("north", "수리소 북쪽 창", "north", 0.4)],
                [("공구함", [2.0, 2.0]), ("엔진 부품", [6.5, 4.6]), ("기름통", [10.0, 2.0])]),
    ]
    return {
        "_note": "부산항: 컨테이너 부두. 남쪽은 바다, 피난선이 떠 있다. tools/maps/make_region_maps.py가 만든다.",
        "theme": "port",
        "mirror": ["x"],
        "size": SIZE,
        "safehouse": safehouse("여객터미널 대합실", [31.875, 25, 11.25, 7.5], [34.8, 26.2],
                               ("대합실 북쪽 입구", "대합실 정문", "대합실 서쪽 창", "대합실 동쪽 창")),
        "buildings": stacks,
        "blocks": blocks,
        "decor": decor,
        "streetlights": [[17, 23.5], [33, 23.5], [50, 23.5], [66, 23.5], [20, 40.5], [44, 40.5], [37.5, 6.5],
                         [16.6, 12.5], [33, 12.5], [42, 12.5], [57.6, 12.5], [23, 31.5], [47, 31.5], [31, 40.5], [56.5, 39], [37.5, 18.2]],
        "props": [{"kind": "crate", "pos": [28, 36]}, {"kind": "crate", "pos": [46, 37]}, {"kind": "cone", "pos": [40, 22.5]},
                  {"kind": "trash", "pos": [17, 33]}, {"kind": "crate", "pos": [57, 21]}],
        "roads": {"horizontal_z": [], "vertical_x": [], "width": 3.4},
        "shelters": shelters,
    }


def main():
    for path, m in (("assets/data/map_pyeongtaek.json", pyeongtaek()),
                    ("assets/data/map_daejeon.json", daejeon()),
                    ("assets/data/map_busan.json", busan())):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(m, f, ensure_ascii=False, indent=2)
            f.write("\n")


if __name__ == "__main__":
    main()
