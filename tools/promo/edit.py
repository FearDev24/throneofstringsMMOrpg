"""Promo videos (docs/PROMO.md), step 2: edits the videos from the recorded clips (record.ps1):
   youtube: 1920x1080   reels: 1080x1920 (each scene cropped around the hero, 2x, crisp pixels)
Intro (key art + logo), five captioned gameplay scenes, end card; the game's own boss music.
    python tools/promo/edit.py [youtube|reels]  -> build/promo/strings_promo_*.mp4
"""
import os, subprocess, sys
import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORK = os.environ.get("PROMO_WORK") or os.path.join(ROOT, "build", "promo")
CLIPS = os.path.join(WORK, "clips")
OUT = WORK
TMP = os.path.join(WORK, "tmp")
os.makedirs(OUT, exist_ok=True); os.makedirs(TMP, exist_ok=True)
FF = imageio_ffmpeg.get_ffmpeg_exe()
FONT_B = r"C:\Windows\Fonts\segoeuib.ttf"
FONT_R = r"C:\Windows\Fonts\segoeui.ttf"
LOGO = os.path.join(ROOT, "assets", "ui", "logo.png")
KEYART = os.path.join(ROOT, "site", "img", "key_art.jpg")
MUSIC = os.path.join(ROOT, "assets", "audio", "music", "boss.ogg")
FPS = 30
GOLD = (242, 193, 76)
STEEL = (221, 230, 245)

# (clip, start s, length s, caption title, caption line)
SCENES = [
    ("town", 9.0, 5.5, "Explore Hollowmere", "e um mundo costurado por fios"),
    ("hunt", 16.0, 5.0, "Cace em grupo", "Warrior, Archer, Mage e Cleric"),
    ("frost", 13.0, 4.5, "Biomas e criaturas únicas", "da floresta à neve eterna"),
    ("boss", 15.5, 6.5, "Derrube chefes lendários", "e conquiste o espólio"),
    ("pc", 12.0, 3.5, "Celular e PC", "a mesma conta, o mesmo mundo"),
]
INTRO, END, XF = 3.5, 4.5, 0.35

def run(args):
    r = subprocess.run([FF, "-hide_banner", "-loglevel", "error", "-y"] + args)
    if r.returncode:
        sys.exit("ffmpeg failed: %s" % " ".join(args[-3:]))

def logo_img(scale):
    im = Image.open(LOGO).convert("RGBA")
    return im.resize((im.width * scale, im.height * scale), Image.NEAREST)

def caption_png(path, title, line, W, H, vertical):
    """A caption plate: gold bar, title, sub-line; lower third (horizontal) or top (vertical)."""
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    ts, ls = (74, 44) if vertical else (62, 36)
    ft, fl = ImageFont.truetype(FONT_B, ts), ImageFont.truetype(FONT_R, ls)
    tw = d.textlength(title, font=ft); lw = d.textlength(line, font=fl)
    bw = int(max(tw, lw) + 80)
    bh = ts + ls + 54
    x = (W - bw) // 2 if vertical else 90
    y = 150 if vertical else H - bh - 90
    plate = Image.new("RGBA", (bw, bh), (8, 6, 14, 200))
    im.alpha_composite(plate, (x, y))
    d.rectangle((x, y, x + 8, y + bh), fill=GOLD + (255,)) if not vertical else d.rectangle((x, y + bh - 6, x + bw, y + bh), fill=GOLD + (255,))
    tx = x + (bw - tw) / 2 if vertical else x + 40
    lx = x + (bw - lw) / 2 if vertical else x + 40
    for dx, dy in ((3, 3),):
        d.text((tx + dx, y + 16 + dy), title, font=ft, fill=(0, 0, 0, 200))
    d.text((tx, y + 16), title, font=ft, fill=STEEL + (255,))
    d.text((lx, y + 24 + ts), line, font=fl, fill=GOLD + (255,))
    im.save(path)

def card_png(path, W, H, vertical, end):
    """Intro / end overlay: the logo (pixel scale), a tagline, and on the end card the call to action."""
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    lg = logo_img(8 if not vertical else 9)
    ly = (H - lg.height) // 2 - (60 if end else 0) - (120 if vertical else 0)
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    glow.alpha_composite(lg, ((W - lg.width) // 2, ly))
    glow = glow.filter(ImageFilter.GaussianBlur(18))
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0)); shade.putalpha(glow.getchannel("A").point(lambda v: min(255, v * 2)))
    im.alpha_composite(shade)
    im.alpha_composite(lg, ((W - lg.width) // 2, ly))
    f1 = ImageFont.truetype(FONT_B, 54 if not vertical else 60)
    f2 = ImageFont.truetype(FONT_R, 40 if not vertical else 46)
    lines = [("MMORPG 2D em pixel art", f1, STEEL)]
    if end:
        lines = [("Beta aberto · Grátis · Android e PC", f1, STEEL), ("stringsmmo.duckdns.org", f2, GOLD)]
    y = ly + lg.height + 40
    for text, f, col in lines:
        if vertical and d.textlength(text, font=f) > W - 80:
            f = ImageFont.truetype(f.path, int(f.size * (W - 80) / d.textlength(text, font=f)))
        tw = d.textlength(text, font=f)
        d.text(((W - tw) / 2 + 3, y + 3), text, font=f, fill=(0, 0, 0, 220))
        d.text(((W - tw) / 2, y), text, font=f, fill=col + (255,))
        y += f.size + 26
    im.save(path)

def build(kind):
    vertical = kind == "reels"
    W, H = (1080, 1920) if vertical else (1920, 1080)
    parts = []
    # ---- intro: key art (horizontal: slow zoom; vertical: pan from the heroes to the boss) ----
    intro_bg = os.path.join(TMP, "%s_intro_bg.mp4" % kind)
    n = int(INTRO * FPS)
    if vertical:
        # key art scaled to 1920 tall (3413 wide); the 1080 window pans left -> right
        vf = "scale=3413:1920:flags=neighbor,crop=1080:1920:'(iw-1080)*t/%.2f':0,fps=%d" % (INTRO, FPS)
    else:
        vf = "scale=3840:2160:flags=neighbor,zoompan=z='1+0.06*on/%d':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=%d:s=1920x1080:fps=%d" % (n, n, FPS)
    run(["-loop", "1", "-t", str(INTRO), "-i", KEYART, "-vf", vf, "-t", str(INTRO), "-pix_fmt", "yuv420p", intro_bg])
    intro_card = os.path.join(TMP, "%s_intro_card.png" % kind); card_png(intro_card, W, H, vertical, False)
    intro = os.path.join(TMP, "%s_0_intro.mp4" % kind)
    run(["-i", intro_bg, "-loop", "1", "-i", intro_card, "-filter_complex",
         "[1:v]format=rgba,fade=in:st=0.5:d=0.8:alpha=1[c];[0:v][c]overlay=0:0:shortest=1,fade=in:st=0:d=0.4,format=yuv420p",
         "-t", str(INTRO), "-r", str(FPS), intro])
    parts.append((intro, INTRO))
    # ---- gameplay scenes ----
    for i, (clip, start, length, title, line) in enumerate(SCENES, 1):
        cap = os.path.join(TMP, "%s_cap%d.png" % (kind, i)); caption_png(cap, title, line, W, H, vertical)
        src = os.path.join(CLIPS, clip + ".avi")
        out = os.path.join(TMP, "%s_%d_%s.mp4" % (kind, i, clip))
        base = "crop=540:960:690:60,scale=1080:1920:flags=neighbor" if vertical else "null"
        if clip == "pc" and vertical:
            # the whole PC screen in the middle, over a blurred, darkened copy that fills the frame
            base = "split[a][b];[a]crop=608:1080:656:0,scale=1080:1920,boxblur=24:2,eq=brightness=-0.25[bg];[b]scale=1080:608:flags=lanczos[fg];[bg][fg]overlay=0:(H-h)/2+120"
        run(["-ss", str(start), "-t", str(length), "-i", src, "-loop", "1", "-i", cap, "-filter_complex",
             "[0:v]%s,setsar=1[v];[1:v]format=rgba,fade=in:st=0.25:d=0.35:alpha=1,fade=out:st=%.2f:d=0.35:alpha=1[c];[v][c]overlay=0:0:shortest=1,format=yuv420p" % (base, length - 0.6),
             "-an", "-t", str(length), "-r", str(FPS), out])
        parts.append((out, length))
    # ---- end card: key art darkened + logo + call to action ----
    end_bg = os.path.join(TMP, "%s_end_bg.mp4" % kind)
    if vertical:
        vf = "scale=3413:1920:flags=neighbor,crop=1080:1920:1166:0,eq=brightness=-0.18,fps=%d" % FPS
    else:
        vf = "scale=1920:1080:flags=neighbor,eq=brightness=-0.18,fps=%d" % FPS
    run(["-loop", "1", "-t", str(END), "-i", KEYART, "-vf", vf, "-t", str(END), "-pix_fmt", "yuv420p", end_bg])
    end_card = os.path.join(TMP, "%s_end_card.png" % kind); card_png(end_card, W, H, vertical, True)
    end = os.path.join(TMP, "%s_9_end.mp4" % kind)
    run(["-i", end_bg, "-loop", "1", "-i", end_card, "-filter_complex",
         "[1:v]format=rgba,fade=in:st=0.2:d=0.6:alpha=1[c];[0:v][c]overlay=0:0:shortest=1,fade=out:st=%.2f:d=0.6,format=yuv420p" % (END - 0.6),
         "-t", str(END), "-r", str(FPS), end])
    parts.append((end, END))
    # ---- join with short crossfades, add the music (looped, faded out) ----
    args, fc, last, t = [], [], "0:v", 0.0
    for p, _ in parts:
        args += ["-i", p]
    t = parts[0][1]
    for k in range(1, len(parts)):
        off = t - XF
        fc.append("[%s][%d:v]xfade=transition=fade:duration=%.2f:offset=%.2f[x%d]" % (last, k, XF, off, k))
        last = "x%d" % k
        t = off + parts[k][1]
    total = t
    args += ["-stream_loop", "2", "-i", MUSIC]
    mi = len(parts)
    fc.append("[%d:a]atrim=0:%.2f,afade=in:st=0:d=0.8,afade=out:st=%.2f:d=1.6,volume=0.9[a]" % (mi, total, total - 1.6))
    final = os.path.join(OUT, "strings_promo_%s.mp4" % kind)
    run(args + ["-filter_complex", ";".join(fc), "-map", "[%s]" % last, "-map", "[a]",
                "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p", "-r", str(FPS),
                "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", final])
    print("%s: %.1f s -> %s" % (kind, total, final))

for k in (sys.argv[1:] or ["youtube", "reels"]):
    build(k)
