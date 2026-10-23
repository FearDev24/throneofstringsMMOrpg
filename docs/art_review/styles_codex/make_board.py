from PIL import Image
from pathlib import Path
p=Path(__file__).parent
b=Image.new('RGB',(1280,720))
for i,q in enumerate(sorted(p.glob('0[1-4]_*'))):
 a=Image.open(q/'scene.png'); assert a.size==(640,360)
 b.paste(a,((i%2)*640,(i//2)*360))
 assert Image.open(q/'scene_3x.png').size==(1920,1080)
b.save(p/'00_board.png')
