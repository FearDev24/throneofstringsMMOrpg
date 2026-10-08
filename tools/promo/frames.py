"""Promo videos (docs/PROMO.md): contact sheet of a clip: frames at the given seconds, 2 columns. python frames.py clip.avi 9 11 13 15"""
import subprocess, sys, os, imageio_ffmpeg
from PIL import Image
FF = imageio_ffmpeg.get_ffmpeg_exe()
clip, times = sys.argv[1], [float(t) for t in sys.argv[2:]]
d = os.path.dirname(clip)
ims = []
for t in times:
    p = os.path.join(d, "_f%.1f.png" % t)
    subprocess.run([FF, "-hide_banner", "-loglevel", "error", "-y", "-ss", str(t), "-i", clip, "-frames:v", "1", "-vf", "scale=960:-1", p], check=True)
    ims.append(Image.open(p).convert("RGB"))
W, H = ims[0].size
cols = 2
rows = (len(ims) + 1) // 2
sheet = Image.new("RGB", (W * cols, H * rows))
for i, im in enumerate(ims):
    sheet.paste(im, ((i % cols) * W, (i // cols) * H))
out = os.path.splitext(clip)[0] + "_sheet.png"
sheet.save(out)
print(out)
