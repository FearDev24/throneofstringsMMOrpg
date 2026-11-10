"""New models anchored on the owner's knight (2026-11-09, `sprite test/`): the knight's own body,
arms, legs and walk (every frame, every view, the same bob) carry new heads and new materials,
drawn to its rules: a black outline, 16x16, the head down to row 8 (side, back) or row 9 (front),
a dark base tone with a lit trim, warm accents.

  ranger   Patrulheira: a green hood over a visible face, leather and moss cloth
  mage     Mago: a tall pointed hat with a gold band, a white beard, a violet coat
  cleric   Clériga: a white veil with a gold circlet, pale steel and gold

  python tools/art/knight_family.py            # writes sprite test/familia_preview.png
  python tools/art/knight_family.py --sheets   # also writes the game sheets (art_src/characters)
"""
import json
import os
import sys

from PIL import Image, ImageDraw

SRC = "sprite test"
KEY = {(0, 0, 0): "K", (11, 11, 10): "k", (24, 23, 23): "d", (84, 78, 78): "A", (122, 34, 25): "r", (193, 193, 193): "s",
       (208, 168, 47): "G", (218, 88, 66): "R", (236, 235, 148): "c", (244, 243, 110): "Y", (248, 152, 80): "O"}


def load(name, n):
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    out = []
    for f in range(n):
        g = []
        for y in range(16):
            r = ""
            for x in range(16):
                p = im.getpixel((f * 16 + x, y))
                r += "." if p[3] == 0 else KEY[p[:3]]
            g.append(r)
        out.append(g)
    return out


def from_image(im):
    return ["".join("." if im.getpixel((x, y))[3] == 0 else KEY[im.getpixel((x, y))[:3]] for x in range(16)) for y in range(16)]


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from knight_side_steps import side_frames  # noqa: E402
_SF = side_frames()                                   # the subtler side steps (only the legs move)
KNIGHT = {"side_idle": load("idle de lado1.png", 2), "side": [from_image(im) for im in _SF["east"][1:]],
          "west": [from_image(im) for im in _SF["west"]], "north": load("cavaleiro walk north.png", 4),
          "south": load("cavaleiro_southwalk.png", 4)}
SPLIT = {"side_idle": 9, "side": 9, "west": 9, "north": 9, "south": 10}      # first body row (no bob)
VIEW_OF = {"side_idle": "side", "side": "side", "west": "west", "north": "north", "south": "south"}

# ---- the heads (rows 0 .. SPLIT-1 of a frame without bob); letters: K outline, H/h main and lit,
# S/s skin and shade, e eye, B beard, W/w veil, T trim (gold), t trim shade, P hat, p hat lit
HEADS = {
    "ranger": { "x": "#d9a066",
        "side": [
            "......KKKKK.....",
            "....KKHHHHHK....",
            "...KHHhhHHHHK...",
            "...KHhHHHKKKK...",
            "..KHHhHHKSSSK...",
            "..KHHHHKSSeSK...",
            "..KHHHHKSSSsK...",
            "...KHHHHKSSK....",
            "...KHHHHHKKK....",
        ],
        "north": [
            ".....KKKKKK.....",
            "....KHHHHHHK....",
            "...KHhhHHHHHK...",
            "...KHhHHHHHHK...",
            "...KHHHHHHHHK...",
            "...KHHHHHHHHK...",
            "...KHHHHHHHHK...",
            "...KKHHHHHHKK...",
            "...KHHHHHHHHK...",
        ],
        "south": [
            ".....KKKKKK.....",
            "....KHHHHHHK....",
            "...KHhhHHHHHK...",
            "...KHKKKKKKHK...",
            "...KKSSSSSSKK...",
            "...KSSeSSeSSK...",
            "...KSSSSSSSSK...",
            "...KHsSSSSsHK...",
            "...KHHKSSKHHK...",
            "...KKHHHHHHKK...",
        ],
    },
    "mage": { "x": "#d9a066",
        "side": [
            ".........KK.....",
            "......KKKPK.....",
            ".....KPPPPK.....",
            "...KKPpPPPPKK...",
            "..KTTTTTTTTTTK..",
            "...KKKKKSSSKK...",
            "....KSSKSSeSK...",
            "....KBBSSBBBK...",
            ".....KBBBBBK....",
        ],
        "north": [
            ".......KK.......",
            "......KPPK......",
            ".....KPpPPK.....",
            "....KPpPPPPK....",
            "...KPPPPPPPPK...",
            "..KTTTTTTTTTTK..",
            "...KKPPPPPPKK...",
            "....KPPPPPPK....",
            "...KKPPPPPPKK...",
        ],
        "south": [
            ".......KK.......",
            "......KPPK......",
            ".....KPpPPK.....",
            "....KPpPPPPK....",
            "..KTTTTTTTTTTK..",
            "...KKSSSSSSKK...",
            "...KSSeSSeSSK...",
            "...KSBBSSBBSK...",
            "...KBBBBBBBBK...",
            "....KKBBBBKK....",
        ],
    },
    "cleric": { "x": "#d9a066",
        "side": [
            ".....KKKKKK.....",
            "....KWWTTTWK....",
            "...KWwWWWWWWK...",
            "...KWwWvKKKKK...",
            "..KWWwvKSSSSK...",
            "..KWWvWKSSeSK...",
            "..KWvWWKSSSsK...",
            "...KvWWWKSSK....",
            "...KWvWWvKKK....",
        ],
        "north": [
            ".....KKKKKK.....",
            "....KTTTTTTK....",
            "...KwWtTTtWvK...",
            "...KwWWWWWWvK...",
            "...KWwWvWWwvK...",
            "...KWwWvWWwvK...",
            "...KWwWvWWWvK...",
            "...KKWWvWWvKK...",
            "...KWWWvWWWvK...",
        ],
        "south": [
            ".....KKKKKK.....",
            "....KWTTTTWK....",
            "...KWwWTTWWWK...",
            "...KWKKKKKKWK...",
            "...KKSSSSSSKK...",
            "...KSSeSSeSSK...",
            "...KSSSSSSSSK...",
            "...KWsSSSSsWK...",
            "...KWWKSSKWWK...",
            "...KKWWWWWWKK...",
        ],
    },
}
HEADS["royal"] = {
    # a closed great helm: polished steel lit top-left and shaded right (D), a dark visor slit,
    # breathing holes, a gold ridge over the crown and a gold gorget (the reference's etched helm)
    "side": [
        "......KKKKK.....",
        "....KKssGsKK....",
        "...KssSSGSSDK...",
        "...KsSSSSSSDK...",
        "...KsSSSKKKKK...",
        "...KsSSSSSDDK...",
        "...KsSSDKSKSK...",
        "...KSSSDDDDDK...",
        "....KKGGGGKK....",
    ],
    "north": [
        ".....KKKKKK.....",
        "....KsssGSDK....",
        "...KsSSSGSSDK...",
        "...KsSSSGSSDK...",
        "...KsSSSGSSDK...",
        "...KSSSSGSSDK...",
        "...KSSSSGSDDK...",
        "...KKSSSSDDKK...",
        "...KCCCCCCCCK...",
    ],
    "south": [
        ".....KKKKKK.....",
        "....KssGGSDK....",
        "...KsSSGGSSDK...",
        "...KsSSGGSSDK...",
        "...KKKKKKKKKK...",
        "...KsSKSKSKDK...",
        "...KsSKSKSKDK...",
        "...KSSSSSSDDK...",
        "...KKGGGGGGKK...",
        "..KbKSSSSDDKbK..",
    ],
}

HEADS["witch"] = {
    # the owner's reference (a sorceress): a wide-brimmed pointed hat curling at the tip with a gold
    # band, long silver hair, cyan eyes
    "side": [
        "........KKK.....",
        "......KKpPK.....",
        ".....KPpPPK.....",
        "....KPPTTTTK....",
        ".KKPPPPPPPPPPKK.",
        "...KHHKSSSSSK...",
        "..KHhHKSSSeSK...",
        "..KHhHHKSSSK....",
        "..KHHHHHKKK.....",
    ],
    "north": [
        ".......KK.......",
        "......KpPK......",
        ".....KpPPPK.....",
        "....KPPTTTPK....",
        ".KKPPPPPPPPPPKK.",
        "...KHhHHHHHHK...",
        "...KHhHHHHHHK...",
        "...KHhHHHHHhK...",
        "...KHHHHHHHHK...",
    ],
    "south": [
        ".......KK.......",
        "......KpPK......",
        ".....KpPPPK.....",
        "....KPTTTTPK....",
        ".KKPPPPPPPPPPKK.",
        "...KHSSSSSSHK...",
        "...KHSeSSeSHK...",
        "...KHSSSSSSHK...",
        "...KHHSSSSHHK...",
        "...KHHKKKKHHK...",
    ],
}

HEADS["archer"] = {
    # the owner's reference (a woodland archer): a slanted green felt cap with a gold band and a red
    # feather sweeping back, brown hair, the face showing
    "side": [
        "..RR............",
        "...RRKKKKK......",
        "....KCCCCCKK....",
        "...KCcCCCCCCK...",
        "...KCCTTTTTCCK..",
        "...KNNKSSSSSK...",
        "..KNNNKSSeSK....",
        "..KNNNKSSSSK....",
        "...KNNKKSSK.....",
    ],
    "north": [
        ".......RR.......",
        "....KKKKRK......",
        "...KCCCCCCK.....",
        "...KCcCCCCCK....",
        "...KCCTTTTCCK...",
        "...KCNnNNnNCK...",
        "...KNNnNNnNNK...",
        "...KCCNnnNCCK...",
        "...KCCCCCCCCK...",
    ],
    "south": [
        "...........RR...",
        ".....KKKKKRK....",
        "....KCCCCCCK....",
        "...KCcCCCCCCK...",
        "...KCTTTTTTCK...",
        "...KNSSSSSSNK...",
        "...KNSeSSeSNK...",
        "...KNSSSSSSNK...",
        "...KKSSnnSSKK...",
        "...KCKSSSSKCK...",
    ],
}

HEADS["druid"] = {
    # the owner's reference (a forest druid): a green hood with antler branches and leaves, the face
    # lost in its shadow, a cream fur mantle with a wooden medallion
    "side": [
        "..Lb......bL....",
        "...bb.KKKbb.....",
        "....KbCCCCK.....",
        "...KCCCcCCCK....",
        "...KCcCCKKKKK...",
        "..KCCCCKffffK...",
        "..KCCCCKfSSfK...",
        "..KCCCCCKffK....",
        "...KCCCCCKK.....",
    ],
    "north": [
        ".Lb.........bL..",
        "..bb.KKKKKK.bb..",
        "...bKCCCCCCKb...",
        "...KCCCcCCCCK...",
        "...KCcCCCcCCK...",
        "...KCCCCCCCCK...",
        "...KCCcCCCCCK...",
        "...KKCCCCCCKK...",
        "...KCCCCCCCCK...",
    ],
    "south": [
        ".Lb.........bL..",
        "..bb.KKKKKK.bb..",
        "....bKCCCCKb....",
        "...KCCCCCCCCK...",
        "...KCcKKKKCCK...",
        "...KCKffffKCK...",
        "...KCKfSSfKCK...",
        "...KCKffffKCK...",
        "...KCCKffKCCK...",
        "..KFFFFMMFFFFK..",
    ],
}
for _v, _rows in HEADS["druid"].items():
    assert all(len(r) == 16 for r in _rows), _v

HEADS["sylvan"] = {
    # the owner's second druid reference: no hood, long curly brown hair, a crown of leaves on a twig
    # band with a wooden medallion over the brow, green eyes (the body is the Grove Druid's)
    "side": [
        "...KLLKKKLLK....",
        "...KLbbbbMLK....",
        "..KNNnNNNNNK....",
        "..KNnNNKSSSSK...",
        "..KNNNNKSSeSK...",
        "..KNNnNKSSSSK...",
        "..KNNNNNKSSK....",
        "...KNNNNKKK.....",
        "....KNNNK.......",
    ],
    "north": [
        "...KLLKKKKLLK...",
        "...KLbbbbbbLK...",
        "..KNNnNNNnNNK...",
        "..KNnNNNnNNNK...",
        "..KNNNnNNNnNK...",
        "..KNnNNNNNnNK...",
        "..KNNNNnNNNNK...",
        "...KNNNNNNNK....",
        "...KNNNNNNNNK...",
    ],
    "south": [
        "...KLLKKKKLLK...",
        "...KLbbMMbbLK...",
        "..KNNnNNNNnNNK..",
        "..KNnNSSSSNnNK..",
        "..KNNSeSSeSNNK..",
        "..KNNSSSSSSNNK..",
        "..KNnSSSSSSnNK..",
        "..KNNNKSSKNNNK..",
        "...KNNKKKKNNK...",
        "..KFFFFMMFFFFK..",
    ],
}
for _v, _rows in HEADS["sylvan"].items():
    assert all(len(r) == 16 for r in _rows), (_v, [len(r) for r in _rows])


# ---- polished heads (owner, 2026-11-10: less round, less like a helmet) ----
HEADS.update({'ranger': {'side': ['.....KK.........', '.....KHKKK......', '....KHhHHHK.....', '....KHhHHKKK....', '....KHHHKSSK....', '...KHHHKSeSK....', '...KHHHKSSSSK...', '...KHHHHKSxK....', '....KHHHHKK.....'], 'north': ['......KK........', '.....KHHKK......', '....KHhHHHK.....', '....KHhHHHHK....', '....KHHHHHHK....', '....KHHhHHHK....', '....KHHHHHHK....', '...KHHHHHHHHK...', '...KHHHHHHHHK...'], 'south': ['......KK........', '.....KHHKK......', '....KHhHHHK.....', '....KHKKKKHK....', '....KKSSSSKK....', '....KSeSSeSK....', '....KSSSSSSK....', '...KHKxSSxKHK...', '...KHHKKKKHHK...', '...KKHHHHHHKK...']},
    'mage': {'side': ['........KK......', '.......KPK......', '......KPpK......', '.....KPpPPK.....', '...KKTTTTTTKK...', '....KBKSSeSK....', '....KBKSSSSK....', '....KBBBBSxK....', '.....KBBBBK.....'], 'north': ['.......KK.......', '......KPPK......', '......KPpK......', '.....KPpPPK.....', '...KKTTTTTTKK...', '....KBBBBBBK....', '....KBBBBBBK....', '.....KBBBBK.....', '......KKKK......'], 'south': ['.......KK.......', '......KPPK......', '......KPpK......', '.....KPpPPK.....', '...KKTTTTTTKK...', '....KSSSSSSK....', '....KSeSSeSK....', '....KBSSSSBK....', '....KBBBBBBK....', '.....KBBBBK.....']},
    'cleric': {'side': ['................', '.....KKKKK......', '....KWTTTWK.....', '....KWwWKKK.....', '...KWwWKSSK.....', '...KWWWKSeSK....', '...KWWWKSSSK....', '...KWWvWKxK.....', '...KWWvWWKK.....'], 'north': ['................', '.....KKKKKK.....', '....KTTTTTTK....', '....KwWWWWvK....', '....KwWWWWvK....', '....KWwWWvWK....', '...KWWwWWvWWK...', '...KWWwWWvWWK...', '...KWWWWWWWWK...'], 'south': ['................', '.....KKKKKK.....', '....KWTTTTWK....', '....KWKKKKWK....', '....KKSSSSKK....', '....KSeSSeSK....', '....KSSSSSSK....', '...KWKxSSxKWK...', '...KWWKSSKWWK...', '...KWWWKKWWWK...']},
    'royal': {'side': ['................', '.....KKKKKK.....', '....KssGSSDK....', '....KsSSSSDK....', '....KsSKKKKK....', '....KsSSSSDK....', '....KsSDKDKK....', '....KSSDDDDK....', '....KGGGGGGK....'], 'north': ['................', '.....KKKKKK.....', '....KssGSSDK....', '....KsSGSSDK....', '....KsSGSSDK....', '....KSSGSSDK....', '....KSSGSDDK....', '....KSSSSDDK....', '...KCCCCCCCCK...'], 'south': ['................', '.....KKKKKK.....', '....KsSGGSDK....', '....KsSGGSDK....', '....KKKKKKKK....', '....KsKSKSDK....', '....KsKSKSDK....', '....KSSSSSDK....', '....KGGGGGGK....', '..KbK.KKKK.KbK..']},
    'witch': {'side': ['........KK......', '.......KpK......', '......KPpK......', '.....KPPTTK.....', '..KKPPPPPPPPKK..', '....KHKSSSK.....', '...KHHKSSeSK....', '...KHhHKSSxK....', '...KHHHHKKK.....'], 'north': ['.......KK.......', '......KpPK......', '......KpPK......', '.....KPTTPK.....', '..KKPPPPPPPPKK..', '....KHhHHHHK....', '....KHhHHHHK....', '....KHhHHHhK....', '....KHHHHHHK....'], 'south': ['.......KK.......', '......KpPK......', '......KpPK......', '.....KPTTPK.....', '..KKPPPPPPPPKK..', '....KHSSSSHK....', '....KHeSSeHK....', '....KHSSSSHK....', '....KHHxxHHK....', '....KHHKKHHK....']},
    'archer': {'side': ['..RR............', '...RRKKKK.......', '....KCcCCKK.....', '....KCCTTTTK....', '....KNNKSSSK....', '....KNKSSeSK....', '....KNKSSSSSK...', '.....KKSSxK.....', '......KKKKK.....'], 'north': ['.........RR.....', '.....KKKKRK.....', '....KCcCCCCK....', '....KCTTTTCK....', '....KNNnNNNK....', '....KNnNNnNK....', '....KNNNNNNK....', '.....KNNNNK.....', '...KCCCCCCCCK...'], 'south': ['..........RR....', '.....KKKKKRK....', '....KCcCCCCK....', '....KCTTTTCK....', '....KNSSSSNK....', '....KSeSSeSK....', '....KSSSSSSK....', '....KxSnnSxK....', '.....KxSSxK.....', '...KCKKKKKKCK...']},
    'druid': {'side': ['.Lb.......bL....', '..bb..KKKbb.....', '.....KCCCK......', '....KCcCCCK.....', '....KCCKKKK.....', '...KCCKfffK.....', '...KCCKfSfK.....', '...KCCCKffK.....', '....KCCCKK......'], 'north': ['.Lb.........bL..', '..bb..KKKK..bb..', '....bKCCCCKb....', '....KCcCCCCK....', '....KCCCcCCK....', '....KCcCCCCK....', '...KCCCCCCCCK...', '...KCCCcCCCCK...', '...KCCCCCCCCK...'], 'south': ['.Lb.........bL..', '..bb..KKKK..bb..', '....bKCCCCKb....', '....KCCCCCCK....', '....KCKKKKCK....', '....KKffffKK....', '....KKfSSfKK....', '...KCKffffKCK...', '...KCCKffKCCK...', '..KFFFFMMFFFFK..']},
    'sylvan': {'side': ['....KLKKLK......', '...KLbbbMK......', '...KNnNNNNK.....', '..KNnNNKSSK.....', '..KNNNKSSeSK....', '..KNnNKSSSSK....', '..KNNNNKSxK.....', '...KNnNKKK......', '....KNNK........'], 'north': ['....KLKKKKLK....', '....KLbbbbLK....', '...KNNnNNnNNK...', '...KNnNNnNNNK...', '...KNNNnNNnNK...', '...KNnNNNNnNK...', '...KNNNnNNNNK...', '....KNNNNNNK....', '....KNnNNnNK....'], 'south': ['....KLKKKKLK....', '....KLbMMbLK....', '...KNnNNNNnNK...', '...KNSSSSSSNK...', '...KNSeSSeSNK...', '...KNSSSSSSNK...', '...KNxSSSSxNK...', '...KNNKSSKNNK...', '....KNNKKNNK....', '..KFFFFMMFFFFK..']}})
# ==== end polished heads ====

# body materials: the knight's letters recoloured (A armour, G trim, O boots/gloves/knees, s steel)
PALETTES = {
    "ranger": { "x": "#d9a066","A": "#4b692f", "G": "#8f563b", "O": "#d9a066", "s": "#8f974a",
               "H": "#4b692f", "h": "#6abe30", "S": "#eec39a", "e": "#222034"},
    "mage": { "x": "#d9a066","A": "#45283c", "G": "#fbf236", "O": "#8f563b", "s": "#d77bba",
             "P": "#76428a", "p": "#d77bba", "T": "#fbf236", "S": "#eec39a", "e": "#222034", "B": "#ffffff"},
    "sylvan": { "x": "#d9a066","A": "#4b692f", "G": "#d9c49a", "O": "#8f563b", "s": "#6abe30",
               "C": "#4b692f", "L": "#6abe30", "b": "#d9a066", "M": "#8a6f30", "N": "#663931", "n": "#8f563b",
               "S": "#eec39a", "e": "#4b692f", "F": "#eec39a", "W": "#eec39a", "P": "#663931", "B": "#8f563b",
               "g": "#323c39"},
    "druid": { "x": "#d9a066","A": "#4b692f", "G": "#d9c49a", "O": "#8f563b", "s": "#6abe30",
              "C": "#4b692f", "c": "#8f974a", "L": "#6abe30", "b": "#8f563b", "f": "#45283c", "S": "#d9a066",
              "F": "#eec39a", "M": "#8f563b", "W": "#eec39a", "P": "#663931", "B": "#8f563b", "g": "#323c39"},
    "archer": { "x": "#d9a066","A": "#4b692f", "G": "#d9a066", "O": "#8f563b", "s": "#eec39a",
               "C": "#4b692f", "c": "#6abe30", "T": "#d9a066", "R": "#ac3232", "N": "#663931", "n": "#8f563b",
               "S": "#eec39a", "e": "#222034", "L": "#663931", "B": "#8f563b", "b": "#45283c"},
    "witch": { "x": "#d9a066","A": "#6b3f9a", "G": "#fbd23a", "O": "#f2c8a8", "s": "#8e63c4",
              "P": "#6b3f9a", "p": "#8e63c4", "T": "#fbd23a", "H": "#e6ecf5", "h": "#aab4c8",
              "S": "#f2c8a8", "e": "#5fcde4", "R": "#6b3f9a", "r": "#45285e", "q": "#45285e",
              "F": "#3a2a40", "w": "#6a5444", "o": "#5fcde4", "Q": "#cbfbff"},
    "royal": { "x": "#d9a066","A": "#9badb7", "G": "#d9a066", "O": "#cbdbfc", "s": "#ffffff",
              "S": "#9badb7", "D": "#696a6a", "C": "#ac3232", "c": "#663931", "b": "#d9a066"},
    "cleric": { "x": "#d9a066","A": "#9badb7", "G": "#fbf236", "O": "#8a6f30", "s": "#ffffff",
               "W": "#cbdbfc", "w": "#ffffff", "v": "#9badb7", "T": "#fbf236", "t": "#8a6f30", "S": "#eec39a", "e": "#222034"},
}
BASE = {"K": "#000000", "k": "#0b0b0a", "d": "#181717"}


def bob_of(frame):
    for y, r in enumerate(frame):
        if r.strip("."):
            return y
    return 0


def mirror(rows):
    return [r[::-1] for r in rows]


def compose(model, view_key, frame):
    head_view = VIEW_OF[view_key]
    heads = HEADS[model]
    head = heads["side"] if head_view == "side" else mirror(heads["side"]) if head_view == "west" else heads[head_view]
    b = bob_of(frame)
    split = SPLIT[view_key] + b
    g = [list(r) for r in frame]
    for y in range(min(split, 16)):
        g[y] = ["."] * 16                                   # the knight's helmet goes
    for i, r in enumerate(head):
        y = i + b
        if 0 <= y < 16:
            for x, c in enumerate(r):
                if c != ".":
                    g[y][x] = c
    if model == "royal":
        _cape(g, head_view, b)
    if model == "witch":
        _robe(g, head_view, b)
        _staff(g, head_view, b)
    if model == "archer":
        _archer_body(g, head_view, b)
    if model in ("druid", "sylvan"):
        _druid_body(g, head_view, b)
    return ["".join(r) for r in g]


def _druid_body(g, view, b):
    """The forest druid (the reference): a cream fur mantle with spiky edges and a wooden medallion
    over the shoulders, a cream tabard down the front, brown trousers and boots, and a ragged green
    cape behind (over the back, behind the body on the sides, at both edges from the front)."""
    split = (9 if view != "south" else 10) + b
    if split <= 15:                                               # the fur mantle
        row = g[split]
        body = [x for x in range(16) if row[x] != "."]
        if body:
            x0, x1 = min(body), max(body)
            for x in range(x0, x1 + 1):
                if row[x] != "K":
                    row[x] = "F"
            if view == "south":
                row[7] = row[8] = "M"
            if split - 1 >= 0:                                    # spikes of fur over the edge
                for x in range(x0, x1 + 1, 2):
                    if g[split - 1][x] == ".":
                        g[split - 1][x] = "F"
    if view == "south":                                           # the tabard
        for y in range(split + 1, min(16, 14 + b)):
            for x in (7, 8):
                if g[y][x] not in ".K":
                    g[y][x] = "W" if (y + x) % 3 else "s"
    for y in range(13 + b, 16):                                   # trousers and boots
        for x in range(16):
            c = g[y][x]
            if c == "A":
                g[y][x] = "P"
            elif c == "G":
                g[y][x] = "B"
    def behind(x, y, c):
        if 0 <= x < 16 and 0 <= y < 16 and g[y][x] == ".":
            g[y][x] = c
    if view == "north":                                           # the ragged cape over the back
        for y in range(split + 1, 16):
            for x in range(3, 13):
                ragged = y == 15 and x % 2 == 0
                if ragged:
                    continue
                g[y][x] = "K" if x in (3, 12) else ("g" if x in (5, 9) else "C")
    elif view in ("side", "west"):
        back = 1 if view == "side" else -1
        for y in range(split, 16):
            body = [x for x in range(16) if g[y][x] != "."]
            if not body:
                continue
            x0 = min(body) if view == "side" else max(body)
            depth = 2 if y < 14 else (3 if y % 2 else 2)
            for k in range(1, depth + 1):
                behind(x0 - back * k, y, "C" if k < depth else "K")
    elif view == "south":
        for y in range(split, 16):
            for x, edge in ((2, False), (1, True), (13, False), (14, True)):
                if y == 15 and x in (1, 14):
                    continue
                behind(x, y, "K" if edge else "C")


def _archer_body(g, view, b):
    """The woodland archer (the reference): a green capelet with a gold-embroidered edge over the
    shoulders, brown trousers and tall brown boots below the tunic."""
    split = (9 if view != "south" else 10) + b
    for y in (split, split + 1):                                  # the capelet
        if y > 15:
            continue
        row = g[y]
        body = [x for x in range(16) if row[x] != "."]
        if not body:
            continue
        x0, x1 = min(body), max(body)
        for x in range(x0, x1 + 1):
            if row[x] in "K":
                continue
            row[x] = ("T" if x % 2 == 0 else "C") if y == split + 1 else "C"
    for y in range(13 + b, 16):                                   # trousers and boots
        for x in range(16):
            c = g[y][x]
            if c == "A":
                g[y][x] = "L"
            elif c == "O":
                g[y][x] = "B"
            elif c == "G":
                g[y][x] = "b"


def _robe(g, view, b):
    """The sorceress's long robe (the reference): it falls over the legs to the ground, wider at the
    hem, a gold trim along it; only the feet show under it, stepping with the knight's walk."""
    top = 12 + b if view in ("side", "west") else 13 + b
    for y in range(top, 15):
        row = g[y]
        body = [x for x in range(16) if row[x] != "."]
        if not body:
            continue
        x0, x1 = min(body), max(body)
        if view in ("north", "south"):
            x0, x1 = min(x0, 3), max(x1, 12)
        widen = y - top
        x0, x1 = max(1, x0 - (1 if widen >= 1 else 0)), min(14, x1 + (1 if widen >= 1 else 0))
        for x in range(x0, x1 + 1):
            edge = x in (x0, x1)
            row[x] = "K" if edge else ("T" if y == 14 else ("q" if x in (x0 + 1, x1 - 1) else "A"))
    for x in range(16):                                          # the feet under the hem
        if g[15][x] not in ".":
            g[15][x] = "K" if g[15][x] == "K" else "F"


def _staff(g, view, b):
    """A dark wooden staff with a forked top holding a cyan stone, in the hand in front."""
    if view == "north":
        return                                                   # held in front: hidden by the body
    x = {"side": 13, "west": 2, "south": 14}[view]
    for y in range(3 + b, 16):
        if g[y][x] == "." or y >= 10 + b:
            g[y][x] = "w"
    for dx in (-1, 1):                                           # the fork
        g[3 + b][x + dx] = "w"
        g[2 + b][x + dx] = "K"
    g[2 + b][x] = "Q"                                            # the stone, glowing
    g[3 + b][x] = "o"
    if 1 + b >= 0:
        g[1 + b][x] = "o"


def _cape(g, view, b):
    """The Royal Knight's red velvet cape with a gold border (the reference image): over the whole
    back seen from behind, behind the body on the sides (the far side of the walk), and showing on
    both sides behind the arms from the front. Outlined black where it meets the air."""
    def put_behind(x, y, c):
        if 0 <= x < 16 and 0 <= y < 16 and g[y][x] == ".":
            g[y][x] = c
    if view == "north":
        for y in range(9 + b, 15):
            for x in range(3, 13):
                edge = x in (3, 12)
                c = "K" if edge else ("b" if y == 14 else ("c" if x in (4, 7, 11) else "C"))   # vertical folds
                g[y][x] = c
        g[9 + b][3] = g[9 + b][12] = "b"                       # the gold clasps at the shoulders
    elif view in ("side", "west"):
        # behind the body: the far side of the walk (left of a figure facing right)
        back = 1 if view == "side" else -1
        for y in range(9 + b, 16):
            row = g[y]
            body = [x for x in range(16) if row[x] not in "."]
            if not body:
                continue
            x0 = min(body) if view == "side" else max(body)
            for k in range(1, 3):
                put_behind(x0 - back * k, y, "b" if y == 15 else ("C" if k == 1 else "c"))
            put_behind(x0 - back * 3, y, "K")
    elif view == "south":
        # draped from the shoulders, wider toward the hem, showing on both sides behind the arms
        for y in range(9 + b, 16):
            spread = 0 if y < 11 + b else 1
            for side, xs in ((-1, (2, 1, 0)), (1, (13, 14, 15))):
                for k, x in enumerate(xs[:2 + spread]):
                    last = k == 1 + spread
                    put_behind(x, y, "K" if last else ("b" if y == 15 else ("c" if k == 1 else "C")))


def render(rows, pal):
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    full = dict(BASE, **pal)
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c == ".":
                continue
            hx = full.get(c)
            if hx is None:
                hx = {"R": "#da5842", "r": "#7a2219", "c": "#ecebb4", "Y": "#f4f36e"}.get(c, "#ff00ff")
            im.putpixel((x, y), tuple(int(hx[i:i + 2], 16) for i in (1, 3, 5)) + (255,))
    return im


ORDER = [("side_idle", 0), ("side", 0), ("side", 1), ("west", 1), ("west", 2), ("north", 0), ("north", 1), ("north", 2),
         ("north", 3), ("south", 0), ("south", 1), ("south", 2), ("south", 3)]


def preview():
    sc, pad = 5, 6
    names = [("Cavaleiro (ancora)", None)] + [(n, n) for n in ("ranger", "mage", "cleric", "royal", "witch", "archer", "druid", "sylvan")]
    W = len(ORDER) * (16 * sc + pad) + 150
    H = len(names) * (16 * sc + pad) + pad
    out = Image.new("RGBA", (W, H), (58, 63, 74, 255))
    d = ImageDraw.Draw(out)
    knight_pal = {"A": "#544e4e", "G": "#d0a82f", "O": "#f89850", "s": "#c1c1c1"}
    for i, (label, model) in enumerate(names):
        y = pad + i * (16 * sc + pad)
        d.text((6, y + 34), label, fill=(255, 235, 160, 255))
        for j, (vk, f) in enumerate(ORDER):
            fr = KNIGHT[vk][f]
            rows = fr if model is None else compose(model, vk, fr)
            im = render(rows, knight_pal if model is None else PALETTES[model])
            out.alpha_composite(im.resize((16 * sc, 16 * sc), Image.NEAREST), (150 + j * (16 * sc + pad), y))
    out.save(os.path.join(SRC, "familia_preview.png"))
    print("sprite test/familia_preview.png")


if __name__ == "__main__":
    preview()


# ---- the game sheets (--sheets): the knight's layout and walk (tools/art/knight_outfit.py) ---------
LAYOUT = {
    "": [("side_idle", 0), ("side", 0), ("side", 1), ("side_idle", 1), ("side", 0), ("side_idle", 0), ("side_idle", 1), ("side_idle", 0)],
    "_w": [("west", 0), ("west", 1), ("west", 2), ("west", 0), ("west", 1), ("west", 0), ("west", 0), ("west", 0)],
    "_n": [("north", 0), ("north", 1), ("north", 2), ("north", 3), ("north", 1), ("north", 0), ("north", 2), ("north", 0)],
    "_s": [("south", 0), ("south", 1), ("south", 2), ("south", 3), ("south", 1), ("south", 0), ("south", 2), ("south", 0)],
}
NAMES = {"ranger": "Patrol Ranger", "mage": "Thread Mage", "cleric": "Veiled Cleric", "royal": "Royal Knight",
         "witch": "Starweave Sorceress", "archer": "Greenwood Archer", "druid": "Grove Druid", "sylvan": "Wildgrove Druid"}


def sheets():
    written = []
    for model in ("ranger", "mage", "cleric", "royal", "witch", "archer", "druid", "sylvan"):
        full = dict(BASE, **PALETTES[model])
        for suf, frames in LAYOUT.items():
            rows = [compose(model, vk, KNIGHT[vk][f]) for (vk, f) in frames]
            used = sorted({c for fr in rows for r in fr for c in r} - {"."})
            missing = [c for c in used if c not in full]
            assert not missing, (model, suf, missing)
            sid = "outfit_k%s%s" % (model, suf)
            d = {"id": sid, "category": "characters", "size": 16, "outline": "none",
                 "notes": "%s: a new model on the owner's knight (body, walk and outline), its own head and materials. "
                          "(tools/art/knight_family.py)" % NAMES[model],
                 "palette": dict({".": "transparent"}, **{c: full[c] for c in used}), "frames": rows}
            path = "art_src/characters/%s.sprite.json" % sid
            with open(path, "w", encoding="utf-8", newline="\n") as fh:
                json.dump(d, fh, indent=2)
                fh.write("\n")
            written.append(path)
    print(" ".join(written))


if "--sheets" in sys.argv:
    sheets()
