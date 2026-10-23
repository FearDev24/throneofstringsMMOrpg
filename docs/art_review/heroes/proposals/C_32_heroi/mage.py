import json, sys, os
SP = r"C:\Users\CPU\AppData\Local\Temp\claude\C--Projetos-Fe4r-mmorpg\e9f6b9e3-4aa4-4dae-b69c-679c13e61066\scratchpad"
sys.path.insert(0, SP)
from lib import *

PAL = {
    "K": "#1d1d1c", "N": "#222034", "I": "#3f3f74",
    "1": "#cbdbfc", "2": "#9badb7", "3": "#847e87", "W": "#ffffff",
    "a": "#e17676", "r": "#d95763", "R": "#ac3232", "D": "#663931", "P": "#45283c",
    "s": "#f4c5b2", "S": "#df9f8d", "T": "#b57f83",
    "w": "#d9a066", "B": "#8f563b",
    "y": "#fbf236", "g": "#fcc501", "G": "#8a6f30",
    "c": "#5fcde4",
}
DARK = {"a": "D", "r": "D", "R": "D", "D": "P", "P": "K",
        "1": "I", "2": "I", "3": "I", "I": "N", "W": "I",
        "s": "B", "S": "B", "T": "D", "w": "D", "B": "D",
        "y": "G", "g": "G", "G": "D", "c": "I"}

# ---------------- side ----------------
HAT = {
    2: "5:DrR",
    3: "6:raaR",
    4: "8:raaRD",
    5: "10:raRRRD",
    6: "11:raRRRD",
    7: "10:rraaRRRD",
    8: "10:raaRRRRDD",
    9: "9:DDDDDgGDDP",
    10: "5:raaaarrRRRRRRRRRD",
    11: "6:PDDDDDDDDDDDDDDP",
}
FACE = {
    12: "9:112 12:3 13:TTTTTT",
    13: "9:112 12:3 13:sNssNS",
    14: "9:112 12:3 13:sSsSSS 19:T",
    15: "10:12 12:3 13:1WWWWW1",
    16: "13:1WWWWW12",
    17: "13:21WWWW12",
    18: "14:1WWW12",
    19: "14:21WW1",
    20: "15:1W12",
    21: "15:21W",
    22: "16:2",
}
ROBE = {
    16: "9:DrrrRRRR",
    17: "9:DrraRRRRD",
    18: "9:DrraRRRRRD",
    19: "8:DrraRRRRRRD",
    20: "8:DrraRRRRRRDD",
    21: "8:DrrRRRRRRRDD",
    22: "8:GgggggyggggG",
    23: "8:DrrRRRDRRRDD",
    24: "7:DrrrRRRDRRRDD",
    25: "7:DrraRRRDRRRRD",
    26: "7:DrraRRRDRRRRDD",
    27: "7:DrrRRRRDRRRRDD",
}
SLEEVE = {
    16: "17:rRRD",
    17: "17:raRRD",
    18: "17:rRRRDD",
    19: "18:RRRRDP",
    20: "19:DDDP",
}
HEM_IDLE = {
    28: "6:DrrRRRRDRRRRRDD",
    29: "6:PDDDDDDPDDDDDDP",
    30: "9:BBD 16:wBBD",
}
HEM_A = {   # stride: front foot out, robe swings forward; body lowest
    27: "7:DrrRRRRDRRRRRDD",
    28: "6:DrrRRRRRDRRRRRDD",
    29: "7:PDDDDDDPDDDDDDDP",
    30: "5:BDP 19:wBBDD",
}
HEM_B = {   # passing: feet together, one heel lifted; body highest
    28: "7:DrrRRRRDRRRRD",
    29: "7:PDDDDDDPDDDDP",
    30: "11:BBDP",
    29.5: "",
}
del HEM_B[29.5]
STAFF = {
    1: "23:yg",
    2: "22:yWgG",
    3: "22:ygGG",
    4: "23:gG",
    5: "23:GG",
    **{y: "23:wB" for y in range(6, 31)},
    17: "22:sSST",
    18: "22:SSTT",
}
# attack: staff thrust forward, orb flares
ATK_SLEEVE = {
    16: "17:rRRD",
    17: "17:raRRRD",
    18: "17:rRRRRDD",
    19: "18:DDDDP",
}
ATK_STAFF = {
    23: "13:wB",
    22: "14:wB",
    21: "15:wB",
    20: "16:wB",
    19: "17:wB",
    18: "18:wB",
    17: "19:wB 22:sSST",
    16: "21:wB",
    15: "22:wB",
    14: "23:wB",
    13: "24:wB",
    12: "25:GG",
    11: "25:ygG",
    10: "25:yWgG",
    9: "26:yg",
}
ATK_FX = {   # stamped after outline: burst of light at the orb, streak behind it
    5: "29:W",
    6: "29:c",
    7: "24:c 31:c",
    8: "30:W",
    9: "23:c 29:1W",
    10: "30:1W1",
    11: "29:c 31:c",
    12: "28:1",
    13: "30:W",
    14: "21:c",
    15: "20:1",
}


def side(hem, dy=0, sleeve=SLEEVE, staff=STAFF, fx=None):
    cv = blank()
    stamp(cv, hem)
    stamp(cv, ROBE, dy=dy)
    stamp(cv, FACE, dy=dy)
    stamp(cv, HAT, dy=dy)
    stamp(cv, sleeve, dy=dy)
    stamp(cv, staff, dy=dy if staff is not STAFF else 0)
    if staff is STAFF and dy:
        # the hand moves with the body; the staff stays planted
        stamp(cv, {17 + dy: "22:sSST", 18 + dy: "22:SSTT"})
    cv = selout(cv, DARK)
    if fx:
        tmp = blank()
        stamp(tmp, fx, dy=dy)
        for y in range(H):
            for x in range(W):
                if cv[y][x] == "." and tmp[y][x] != ".":
                    cv[y][x] = tmp[y][x]
    return rows(cv)


# ---------------- front ----------------
FRONT = {
    1: "16:ra",
    2: "15:raR",
    3: "15:raRR",
    4: "14:raaRD",
    5: "13:rraRRD",
    6: "13:raaRRRD",
    7: "12:rraaRRRD",
    8: "12:raaaRRRDD",
    9: "11:DDDDgGDDDP",
    10: "7:rraaarrRRRRRRRRDDD",
    11: "8:PDDDDDDDDDDDDDDP",
    12: "10:11 12:TTTTTTTT 20:12",
    13: "10:11 12:ssNssNsS 20:12",
    14: "10:11 12:sSsTTSST 20:12",
    15: "10:1W 12:1WWW1WWW 20:W2",
    16: "8:Drr 11:1WWWWWWWW2 21:RRD",
    17: "7:Drra 11:21WWWWWW12 21:RRRD",
    18: "7:Drra 12:1WWWWWW2 20:RRRRD",
    19: "7:DrrR 12:21WWWW12 20:RRRDD",
    20: "8:DrR 13:1WWW12 19:R 20:RRDD",
    21: "9:rr 11:RR 14:1W12 18:RR 20:RDD",
    22: "9:GggggyggggggG",
    23: "9:DrraRRRDRRRD",
    24: "8:DrraRRRRDRRRDD",
    25: "8:DrraRRRRDRRRDD",
    26: "8:DrrRRRRRDRRRDD",
    27: "7:DrrRRRRRRDRRRRDD",
    28: "7:DrrRRRRRRDRRRRDD",
    29: "7:PDDDDDDPPDDDDDDP",
    30: "11:BBD 17:BBD",
}
FRONT_FIX = {   # robe body between the sleeves, under the beard
    16: "11:R 20:R",
    17: "11:r 20:R",
    18: "11:rr 19:R",
    19: "11:r 19:R",
    20: "11:rr 17:RR",
    21: "13:R 17:R",
}
F_STAFF = {
    1: "5:yg",
    2: "4:yWgG",
    3: "4:ygGG",
    4: "5:gG",
    5: "5:GG",
    **{y: "5:wB" for y in range(6, 31)},
    18: "4:sSST",
    19: "4:SSTT",
}
F_ARMS = {
    17: "8:R",
    18: "7:R",
    19: "7:DD",
    20: "22:sS",
    21: "22:ST",
}
BACK = {
    1: "15:ar",
    2: "14:Rar",
    3: "14:RRar",
    4: "13:DRRar",
    5: "13:DRRRar",
    6: "12:DRRRRar",
    7: "12:DRRRRRar",
    8: "11:DDRRRRRRa",
    9: "11:PDDDDDDDDD",
    10: "7:rraaarrRRRRRRRRDDD",
    11: "8:PDDDDDDDDDDDDDDP",
    12: "10:1WWW1WWW12",
    13: "10:1WW12WW123",
    14: "10:21W121W123",
    15: "9:D 10:21W121W123 20:D",
    16: "11:2 15:2 18:3",
    16: "8:DrraRRRRRRRRRD",
    17: "7:DrraRRRRRRRRRRD",
    18: "7:DrraRRRRRRRRRRD",
    19: "7:DrrRRRRRRRRRRDD",
    20: "8:DrRRRRRRRRRRDD",
    21: "8:DrRRRRRRRRRRDD",
    22: "9:GgggggggggggG",
    23: "9:DrraRRRDRRRD",
    24: "8:DrraRRRRDRRRDD",
    25: "8:DrraRRRRDRRRDD",
    26: "8:DrrRRRRRDRRRDD",
    27: "7:DrrRRRRRRDRRRRDD",
    28: "7:DrrRRRRRRDRRRRDD",
    29: "7:PDDDDDDPPDDDDDDP",
    30: "11:DDP 17:DDP",
}
B_STAFF = {
    1: "26:yg",
    2: "25:yWgG",
    3: "25:ygGG",
    4: "26:gG",
    5: "26:GG",
    **{y: "26:wB" for y in range(6, 31)},
    18: "25:sSST",
    19: "25:SSTT",
}
B_ARMS = {
    17: "22:RD",
    18: "22:RRD",
    19: "23:RD",
}


def flat(*parts):
    cv = blank()
    for p in parts:
        stamp(cv, p)
    return rows(selout(cv, DARK))


frames = {
    "side_idle": side(HEM_IDLE),
    "side_walk_a": side(HEM_A, dy=1),
    "side_walk_b": side(HEM_B),
    "side_attack": side(HEM_A, dy=1, sleeve=ATK_SLEEVE, staff=ATK_STAFF, fx=ATK_FX),
    "front_idle": flat(FRONT, FRONT_FIX, F_ARMS, F_STAFF),
    "back_idle": flat(BACK, B_ARMS, B_STAFF),
}
OUT = r"C:\Projetos\Fe4r mmorpg\docs\art_review\heroes\proposals\C_32_heroi"
if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pal = json.load(open(r"C:\Projetos\Fe4r mmorpg\art_src\palette.json"))["colors"]
    preview(os.path.join(SP, "m.png"), frames, PAL, pal)
    json.dump({"w": 32, "h": 32, "outline": "none",
               "notes": "Style C, 32x32 tall hero, hand-placed; sel-out outline (lit side = dark local colour, shadow side = near-black)",
               "palette": PAL, "frames": frames}, open(os.path.join(OUT, "mage.json"), "w"), indent=1)
