import json, sys, os
SP = r"C:\Users\CPU\AppData\Local\Temp\claude\C--Projetos-Fe4r-mmorpg\e9f6b9e3-4aa4-4dae-b69c-679c13e61066\scratchpad"
sys.path.insert(0, SP)
from lib import *

PAL = {
    "K": "#1d1d1c", "N": "#222034", "I": "#3f3f74",
    "1": "#cbdbfc", "2": "#9badb7", "3": "#847e87", "4": "#595652", "W": "#ffffff",
    "a": "#e17676", "r": "#d95763", "R": "#ac3232", "D": "#663931", "P": "#45283c",
    "s": "#f4c5b2", "S": "#df9f8d", "T": "#b57f83",
    "w": "#d9a066", "B": "#8f563b",
    "y": "#fbf236", "g": "#fcc501", "G": "#8a6f30",
}
DARK = {"a": "D", "r": "D", "R": "D", "D": "P", "P": "K",
        "1": "I", "2": "I", "3": "I", "4": "N", "I": "N", "W": "I",
        "s": "B", "S": "B", "T": "D", "w": "D", "B": "D",
        "y": "G", "g": "G", "G": "D"}

# ---------------- side view (upper body drawn one row low; idle uses dy=-1) ----------------
PLUME = {
    1: "11:raa",
    2: "9:rraaaR",
    3: "7:rRRrraRR",
    4: "6:DDRRRrRD",
    5: "6:DP",
}
HEAD = {
    5: "12:1gG112",
    6: "11:11122223",
    7: "10:1112222233",
    8: "10:11222222334",
    9: "10:2W3333W33344",
    10: "10:12234 15:4 16:TTTTT",
    11: "10:12234 15:4 16:sNsSN",
    12: "10:12234 15:4 16:sSssS 21:T",
    13: "10:1223 14:I4 16:SBDDB",
    14: "17:TSS",
}
SHIELD = {
    15: "5:1223",
    16: "4:2wwBB3",
    17: "3:2wwBwBBB",
    18: "3:2wwygBDB",
    19: "3:2wBgGBDD",
    20: "3:3wBBBDDD",
    21: "4:3BBDD4",
    22: "5:3444",
}
TORSO = {
    14: "11:322233",
    15: "11:DrrrRR",
    16: "11:DrraRRR",
    17: "11:DrrRRRRR",
    18: "11:DrRRRRDD",
    19: "11:DRRRRRDP",
    20: "11:DBBBBBgGB",
    21: "11:raRRRRRRD",
    22: "10:DgggggggGG",
    23: "10:1232323234",
}
ARM = {
    14: "17:11223",
    15: "17:122334",
    16: "18:I334",
    17: "18:323 21:BB",
    18: "18:I32 21:BD",
}
SWORD = {
    4: "24:W",
    **{y: "24:13" for y in range(5, 16)},
    6: "24:W3",
    16: "21:GgggyggG",
    17: "23:sSST",
    18: "23:SSTT",
    19: "24:gG",
}
LEGS_IDLE = {
    23: "11:334 15:123",
    24: "11:334 15:123",
    25: "11:334 15:2W3",
    26: "11:I34 15:223",
    27: "10:BDD 15:wBD",
    28: "10:BDD 15:BBD",
    29: "10:BDDP 15:BBDDD",
    30: "10:PPPP 15:PPPPP",
}
LEGS_A = {  # contact: near leg forward, far leg back; body at its lowest
    24: "11:334 15:1223",
    25: "10:334 16:123",
    26: "9:I34 17:2W3",
    27: "8:BDD 17:wBD",
    28: "8:BDD 18:wBD",
    29: "7:BDDP 18:BBDDD",
    30: "7:PPPP 18:PPPPP",
}
LEGS_B = {  # passing: far leg straight, near knee lifted; body at its highest
    23: "12:334",
    24: "12:334",
    25: "12:334",
    26: "12:I34",
    27: "12:BDD",
    28: "12:BDD",
    29: "12:BDDP",
    30: "12:PPPP",
}
LEGS_B_NEAR = {
    23: "15:123",
    24: "15:1223",
    25: "16:12W3",
    26: "16:2233",
    27: "15:wBD",
    28: "15:wBBDD",
    29: "15:PPPPP",
}
# attack: horizontal cut that ends forward; smear arc fades back toward its start overhead
ATK_ARM = {
    14: "17:11223",
    15: "17:122334",
    16: "18:I33BB",
    17: "18:33BBD",
}
ATK_SWORD = {
    13: "25:G",
    14: "25:g",
    15: "25:y 26:WWW11W",
    16: "22:sSS 25:g 26:22223",
    17: "21:gSTT 25:G",
}
ARC = {     # stamped after the outline: an unoutlined smear that thickens toward the blade
    3: "17:I2",
    4: "19:I22",
    5: "21:I221",
    6: "23:I2211",
    7: "25:22111",
    8: "26:22111",
    9: "27:2211W",
    10: "28:211W",
    11: "28:2211W",
    12: "29:21",
}


def side(legs, dy=0, arm=ARM, sword=SWORD, arc=None):
    cv = blank()
    stamp(cv, SHIELD, dy=dy)
    for l in legs:
        stamp(cv, l)
    stamp(cv, TORSO, dy=dy)
    stamp(cv, HEAD, dy=dy)
    stamp(cv, PLUME, dy=dy)
    stamp(cv, arm, dy=dy)
    stamp(cv, sword, dy=dy)
    cv = selout(cv, DARK)
    if arc:
        tmp = blank()
        stamp(tmp, arc, dy=dy)
        for y in range(H):
            for x in range(W):
                if cv[y][x] == "." and tmp[y][x] != ".":
                    cv[y][x] = tmp[y][x]
    return rows(cv)


# ---------------- front view ----------------
FRONT = {
    0: "15:ra",
    1: "14:raaR",
    2: "13:rraaRR",
    3: "13:DRrrRD",
    4: "12:111yg222",
    5: "11:1111222223",
    6: "10:111122222233",
    7: "10:112222222334",
    8: "10:2W333333W334",
    9: "10:12 12:TTT 15:23 17:TTT 20:34",
    10: "10:12 12:sNs 15:23 17:sNS 20:34",
    11: "10:12 12:sSsSTSST 20:34",
    12: "10:12 12:SBDDDDBT 20:34",
    13: "10:122I 14:TSST 18:I334",
    14: "8:11222 13:233332 19:22334",
    15: "8:1223 12:rrrRRRRD 20:2334",
    16: "8:323 11:DrraRRRRRD",
    17: "8:323 11:DrrRRRRRRD",
    18: "8:I32 11:DrRRRRRRDD",
    19: "11:DRRRRRRRDP",
    20: "11:DBBBgGBBBD",
    21: "11:DaRRRRRRRD",
    22: "11:gggggggggG",
    23: "11:1232323234",
    24: "12:123 17:234",
    25: "12:2W3 17:234",
    26: "12:223 17:334",
    27: "12:wBD 17:BBD",
    28: "12:BBD 17:BDD",
    29: "11:BBDP 17:BDDP",
    30: "11:PPPP 17:PPPP",
}
F_SWORD = {
    3: "7:W",
    **{y: "7:13" for y in range(4, 18)},
    5: "7:W3",
    18: "4:GggyyggG",
    19: "6:sSST",
    20: "6:SSTT",
    21: "7:gG",
}
F_SHIELD = {
    15: "23:12223",
    16: "22:2wwwBB3",
    17: "21:2wwwwBBB3",
    18: "21:2wwwBBBD3",
    19: "21:2wwygBBD3",
    20: "21:2wBgGBDD3",
    21: "21:2BBBBDDD4",
    22: "22:3BBDDD4",
    23: "23:34444",
}

# ---------------- back view ----------------
BACK = {
    0: "15:ar",
    1: "14:aarR",
    2: "13:aarrRR",
    3: "13:rRRRRD",
    4: "12:11122222",
    5: "11:1112122223",
    6: "10:111221222233",
    7: "10:112221222334",
    8: "10:2W3333333W34",
    9: "10:122221222334",
    10: "10:122221222334",
    11: "10:122221223334",
    12: "10:112221233344",
    13: "11:I33333333I",
    14: "8:11222 13:DDDDDD 19:22334",
    15: "8:1223 12:rrrRRRRD 20:2334",
    16: "8:323 11:DrrrRRRRRD 21:323",
    17: "8:323 11:DrraRRRRRD 21:323",
    18: "8:I32 11:DrrRRRRRDD 21:I32",
    19: "11:DRRRRRRRDP",
    20: "11:DBBBBBBBBD",
    21: "11:DaRRRRRRRD",
    22: "11:gggggggggG",
    23: "11:1232323234",
    24: "12:123 17:234",
    25: "12:123 17:234",
    26: "12:223 17:334",
    27: "12:BBD 17:BDD",
    28: "12:BBD 17:BDD",
    29: "11:BBDP 17:BDDP",
    30: "11:PPPP 17:PPPP",
}
B_SHIELD = {   # back face of the shield: planks and a leather strap
    15: "4:12223",
    16: "3:2BBPBD3",
    17: "2:2BwBPBDD3",
    18: "2:2BBBPBDD3",
    19: "2:2BwBPBDD3",
    20: "2:2BBBPDDD3",
    21: "2:3BBBPDDD4",
    22: "3:3BBDDD4",
    23: "4:34444",
}
B_SWORD = {
    3: "24:W",
    **{y: "24:13" for y in range(4, 18)},
    18: "21:GggyyggG",
    19: "22:sSST",
    20: "22:SSTT",
    21: "24:gG",
}


def flat(*parts):
    cv = blank()
    for p in parts:
        stamp(cv, p)
    return rows(selout(cv, DARK))


frames = {
    "side_idle": side([LEGS_IDLE], dy=-1),
    "side_walk_a": side([LEGS_A], dy=0),
    "side_walk_b": side([LEGS_B, LEGS_B_NEAR], dy=-1),
    "side_attack": side([LEGS_A], dy=0, arm=ATK_ARM, sword=ATK_SWORD, arc=ARC),
    "front_idle": flat(FRONT, F_SWORD, F_SHIELD),
    "back_idle": flat(B_SHIELD, BACK, B_SWORD),
}
OUT = r"C:\Projetos\Fe4r mmorpg\docs\art_review\heroes\proposals\C_32_heroi"
if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pal = json.load(open(r"C:\Projetos\Fe4r mmorpg\art_src\palette.json"))["colors"]
    preview(os.path.join(SP, "w.png"), frames, PAL, pal)
    json.dump({"w": 32, "h": 32, "outline": "none",
               "notes": "Style C, 32x32 tall hero, hand-placed; sel-out outline (lit side = dark local colour, shadow side = near-black)",
               "palette": PAL, "frames": frames}, open(os.path.join(OUT, "warrior.json"), "w"), indent=1)
