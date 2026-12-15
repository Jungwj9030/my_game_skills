"""Builds the region maps for the journey from the Seoul block map.

Each region is the Seoul layout mirrored (so routes and openings stay
valid) with its own names and colours. Run from the repo root:
    python3 tools/maps/make_region_maps.py
"""
import copy
import json

SRC = "assets/data/map_block.json"
FLIP_SIDE = {"x": {"west": "east", "east": "west"}, "z": {"north": "south", "south": "north"}}


def mirror(m, axis):
    """Mirrors map m left-right (axis "x") or top-bottom (axis "z")."""
    m = copy.deepcopy(m)
    w, h = m["size"]
    k = 0 if axis == "x" else 1
    span = w if axis == "x" else h
    along = ("north", "south") if axis == "x" else ("west", "east")

    def flip_rect(r):
        r[k] = round(span - r[k] - r[k + 2], 3)

    def flip_point(p):
        p[k] = round(span - p[k], 3)

    words = ("동쪽", "서쪽") if axis == "x" else ("북쪽", "남쪽")

    def flip_openings(d):
        for o in d.get("openings", []):
            a, b = words
            o["label"] = o["label"].replace(a, "\0").replace(b, a).replace("\0", b)
            o["side"] = FLIP_SIDE[axis].get(o["side"], o["side"])
            if o["side"] in along:
                o["offset"] = round(1.0 - o["offset"], 3)

    sh = m["safehouse"]
    flip_rect(sh["rect"])
    flip_openings(sh)
    flip_point(sh["workbench"])
    for b in m["buildings"]:
        flip_rect(b["rect"])
        b["loot_side"] = FLIP_SIDE[axis].get(b["loot_side"], b["loot_side"])
    for s in m["shelters"]:
        flip_rect(s["rect"])
        flip_openings(s)
    for p in m["streetlights"]:
        flip_point(p)
    for p in m["props"]:
        flip_point(p["pos"])
    roads = m["roads"]
    key = "vertical_x" if axis == "x" else "horizontal_z"
    roads[key] = sorted(round(span - v, 3) for v in roads[key])
    return m


def rename(m, safehouse, names, colors):
    m["safehouse"]["name"] = safehouse
    for s in m["shelters"]:
        new = names.get(s["kind"])
        if new:
            s["name"] = new
            for o in s["openings"]:
                o["label"] = new.split()[-1] + " " + o["label"].split(" ", 1)[-1]
        if s["kind"] in colors:
            s["color"], s["sign_color"] = colors[s["kind"]]
    return m


def main():
    base = json.load(open(SRC, encoding="utf-8"))
    pt = mirror(base, "x")
    pt["_note"] = "평택 고속도로 휴게소. tools/maps/make_region_maps.py가 서울 맵을 좌우로 뒤집어 만든다. " + base["_note"]
    rename(pt, "휴게소 편의점",
           {"mart": "휴게소 식당가", "hospital": "고속도로 응급센터", "police": "고속도로 순찰대", "fire": "주유소 정비소"},
           {"mart": ("d8cfb8", "e07020"), "hospital": ("e0e4e6", "2a7ac0"), "police": ("c0c8d0", "203a6a"), "fire": ("d0c8b8", "d0a020")})
    for b, (n, c) in zip(pt["buildings"], [("화물 트럭", "8a8a90"), ("관광버스", "2a6ab0"), ("고속버스", "c8c8c0"), ("버려진 차", "506070"), ("버려진 차", "a08040")]):
        b["name"] = n
        b["color"] = c
        if b["kind"] == "apartment":
            b["kind"] = "apartment"
    pt["buildings"][0]["name"] = "물류 창고 A"
    pt["buildings"][1]["name"] = "물류 창고 B"
    pt["buildings"][0]["color"] = pt["buildings"][1]["color"] = "b8b0a0"
    bs = mirror(base, "z")
    bs["_note"] = "부산항 피난선 부두. tools/maps/make_region_maps.py가 서울 맵을 위아래로 뒤집어 만든다. " + base["_note"]
    rename(bs, "부두 관리소",
           {"mart": "수산시장", "hospital": "항만 의무실", "police": "해양경찰서", "fire": "부두 창고"},
           {"mart": ("c8d8d8", "1a8a9a"), "hospital": ("e8ecee", "c8323c"), "police": ("c8ccd4", "1e3c8a"), "fire": ("b8a898", "6a4a30")})
    bs["buildings"][0]["name"] = "컨테이너 더미"
    bs["buildings"][1]["name"] = "컨테이너 더미"
    bs["buildings"][0]["color"] = "b04a30"
    bs["buildings"][1]["color"] = "2a6a9a"
    bs["buildings"][2]["name"] = "지게차"
    bs["buildings"][2]["color"] = "e0b020"
    for path, m in (("assets/data/map_pyeongtaek.json", pt), ("assets/data/map_busan.json", bs)):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(m, f, ensure_ascii=False, indent=2)
            f.write("\n")


if __name__ == "__main__":
    main()
