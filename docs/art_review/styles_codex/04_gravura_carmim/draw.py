from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import sys
STYLE=int(Path(__file__).parent.name[:2])-1
REV=int(sys.argv[1]) if len(sys.argv)>1 else 2
OUT=Path(__file__).parent
NAMES=['01 / ATLAS DE FIOS','02 / TEATRO DO VEU','03 / JARDIM BORDADO','04 / GRAVURA CARMIM']
PALETTES=[['#202f3d','#344a4c','#597263','#84977a','#bdc49b','#dacba4','#816857','#594954','#963c4b','#e06859','#7d929c','#c6d5cd','#f1e4bd','#d9ae58','#62c8c0','#3e7f80'],['#252c42','#41445c','#646179','#9290a0','#bfc1b0','#dfcfac','#8f705e','#5e4c5c','#8c374d','#d96362','#8095ae','#c7d6d9','#f7e4bc','#e7b45b','#73c3bd','#407e87'],['#243e46','#38564e','#5d795b','#8b9e6a','#b9b98b','#d6c8a1','#967050','#624d49','#a7464c','#e07560','#829c9b','#c5d1bf','#f4e5bc','#d4b15e','#74c8bc','#427e7d'],['#292c3b','#292c3b','#69735c','#69735c','#c4b990','#e7d8ad','#957a60','#957a60','#a7494f','#a7494f','#778e99','#c4b990','#e7d8ad','#c4b990','#778e99','#69735c']]
P=PALETTES[STYLE]
im=Image.new('RGB',(640,360),P[1]); d=ImageDraw.Draw(im); d.fontmode='1'
font=ImageFont.load_default(size=10)
def rect(b,c): d.rectangle(b,fill=P[c])
def poly(p,c): d.polygon(p,fill=P[c])
def line(p,c,w=1): d.line(p,fill=P[c],width=w)
def text(x,y,s,c=12): d.text((x,y),s,font=font,fill=P[c],stroke_width=0)
def diamond(x,y,w,h,c): poly([(x,y-h),(x+w,y),(x,y+h),(x-w,y)],c)
def tree(x,y,s=1):
    poly([(x-24,y+3),(x+17,y-4),(x+40,y+7),(x+4,y+15)],1)
    poly([(x-32,y-35),(x-31,y-61),(x-12,y-86),(x+8,y-92),(x+30,y-65),(x+37,y-34),(x+11,y-17),(x-17,y-20)],1)
    rect((x-5,y-50,x+5,y),6); rect((x+2,y-49,x+6,y),7)
    if STYLE==1:
        poly([(x-29,y-37),(x-23,y-67),(x-13,y-72),(x-8,y-96),(x+8,y-101),(x+26,y-77),(x+34,y-41),(x+13,y-26)],3)
        poly([(x-29,y-44),(x-23,y-67),(x-13,y-72),(x-8,y-96),(x+3,y-98),(x+8,y-73),(x-3,y-53)],4)
    else:
        for dx,dy in [(0,-64),(-18,-48),(19,-43),(0,-31)]:
            poly([(x+dx-22,y+dy),(x+dx-15,y+dy-15),(x+dx,y+dy-24),(x+dx+17,y+dy-12),(x+dx+23,y+dy+6),(x+dx+8,y+dy+15),(x+dx-14,y+dy+12)],3)
            poly([(x+dx-20,y+dy-2),(x+dx-13,y+dy-14),(x+dx,y+dy-21),(x+dx+8,y+dy-12),(x+dx-2,y+dy-4)],4)
            line([(x+dx-12,y+dy-12),(x+dx-4,y+dy-16)],4)
    if STYLE==2:
        for yy in range(y-75,y-30,9):
            for xx in range(x-12,x+16,9): line([(xx,yy),(xx+3,yy+3)],4)
    if STYLE==3:
        for yy in range(y-65,y-25,5): line([(x+10,yy),(x+19,yy-4)],0)
def portal(x,y):
    if STYLE==0: diamond(x,y+7,66,33,10); diamond(x,y+3,60,30,11)
    else: rect((x-61,y-9,x+64,y+7),10); rect((x-65,y+4,x+68,y+10),7)
    poly([(x-41,y),(x-41,y-91),(x-28,y-111),(x+28,y-111),(x+41,y-91),(x+41,y),(x+27,y),(x+27,y-85),(x+18,y-96),(x-18,y-96),(x-27,y-85),(x-27,y)],10)
    line([(x-41,y),(x-41,y-91),(x-28,y-111),(x+28,y-111)],11,3)
    rect((x+35,y-89,x+41,y),7)
    for dx in [-34,33]:
        for yy in range(y-82,y-9,17): line([(x+dx-2,yy+5),(x+dx-2,yy),(x+dx+3,yy),(x+dx+3,yy-4)],13)
    poly([(x-10,y-103),(x,y-109),(x+10,y-103),(x,y-98)],12); rect((x-1,y-107,x+1,y-101),0)
    for dx in [-17,-5,8,20]: line([(x+dx,y-7),(x+dx-4,y-30),(x+dx+2,y-56),(x+dx,y-80)],14)
    line([(x-23,y-3),(x+23,y-3)],13)
def sprite(kind='warrior',pose=0):
    a=Image.new('RGBA',(40,48)); q=ImageDraw.Draw(a)
    def r(b,c):q.rectangle(b,fill=P[c])
    def p(b,c):q.polygon(b,fill=P[c])
    def l(b,c,w=1):q.line(b,fill=P[c],width=w)
    tall=STYLE==1
    # Tall side-on actors, diagonal atlas actors, flat embroidered silhouettes.
    oy=0 if tall else 6
    back=pose==5; front=pose==4
    if kind=='rat':
        p([(7,39),(11,33),(22,32),(29,37),(33,40),(28,43),(12,43)],7)
        p([(10,36),(14,33),(22,33),(25,36)],6);r((23,33,26,36),6);r((29,38,30,39),12)
        l([(8,40),(3,39),(2,35)],8);r((13,43,16,44),0);r((25,43,28,44),0)
        return a
    if kind=='orc':
        p([(10,24),(7,29),(8,39),(13,40),(14,44),(26,44),(27,38),(31,37),(30,26),(24,23)],0)
        r((12,23,27,36),2);r((11,24,16,34),3);r((14,35,26,40),7)
        r((13,40,17,45),0);r((23,40,27,45),0)
        p([(11,15),(16,12),(25,13),(29,18),(27,26),(15,27),(11,22)],2)
        r((14,15,23,19),3);r((17,20,19,21),0);r((24,20,26,21),0)
        r((17,24,18,27),12);r((25,24,26,27),12)
        l([(33,42),(33,20)],6,3);p([(29,16),(38,18),(39,25),(32,24)],10)
        return a
    boot1=1 if pose==1 else -1 if pose==2 else 0
    r((14-boot1,39,17-boot1,45 if pose!=2 else 43),0);r((23+boot1,39,26+boot1,43 if pose==1 else 45),0)
    if kind=='mage':
        p([(15,23),(25,23),(29,42),(10,42)],8);l([(14,27),(12,39),(18,39)],9,2)
        r((15,15+oy,25,24+oy),6)
        p([(9,17+oy),(15,12+oy),(19,1+oy),(23,6+oy),(27,16+oy),(30,19+oy),(9,19+oy)],8)
        l([(12,16+oy),(17,12+oy),(19,4+oy)],9,2)
        p([(15,23),(24,23),(23,30),(19,34),(16,29)],12)
        l([(33,43),(33,12)],6,2);r((30,10,36,12),13);r((32,7,34,15),13);r((32,8,33,10),12)
    else:
        p([(13,23+oy//2),(25,23+oy//2),(28,39),(11,39)],8)
        r((13,26+oy//2,17,36),9);r((12,36,27,38),7);r((20,36,22,38),13)
        r((13,16+oy,26,24+oy),6)
        if not back:r((14,18+oy,23,22+oy),5);r((22,18+oy,24,19+oy),0)
        p([(11,16+oy),(12,10+oy),(16,7+oy),(24,7+oy),(28,12+oy),(28,18+oy),(11,18+oy)],10)
        p([(12,14+oy),(14,10+oy),(17,8+oy),(23,8+oy),(23,11+oy),(17,11+oy),(17,14+oy)],11)
        r((25,13+oy,27,22+oy),0 if STYLE==3 else 10)
        p([(18,7+oy),(18,3+oy),(22,1+oy),(27,2+oy),(26,5+oy),(22,5+oy),(22,7+oy)],8);r((19,3+oy,23,4+oy),9)
        if back:r((13,18+oy,26,22+oy),10)
        # Blade kept separate from tunic; shield has a wood face and metal boss.
        if pose==3:
            p([(29,28),(36,17),(39,15),(38,20),(31,31)],11);l([(28,27),(34,31)],13,2)
        else:
            r((32,19,33,35),10);r((32,17,32,32),12);r((30,34,35,35),13);r((32,36,33,39),6)
        p([(6,28),(12,26),(16,29),(15,37),(11,40),(6,36)],7)
        p([(7,29),(12,28),(14,30),(13,36),(10,38),(7,35)],6)
        l([(9,30),(9,35)],5);r((11,32,12,33),11)
        if front:r((16,19+oy,17,20+oy),0)
        if STYLE==2:
            for xx,yy in [(16,30),(20,32),(23,30)]:l([(xx,yy),(xx+2,yy+2)],13)
    if REV>=1:
        # One-pixel separation only on crowded lower silhouettes.
        r((14-boot1,40,17-boot1,45 if pose!=2 else 43),7);r((23+boot1,40,26+boot1,43 if pose==1 else 45),7)
        if front and kind=='warrior':
            r((14,18+oy,24,22+oy),5);r((16,19+oy,17,20+oy),0);r((22,19+oy,23,20+oy),0);r((19,17+oy,20,21+oy),11)
        if back and kind=='warrior':
            r((14,25+oy//2,25,35),8);l([(15,27+oy//2),(23,34)],7)
    return a

def actor(x,y,kind='warrior',pose=0,label=None):
    diamond(x,y+1,17,5,1)
    a=sprite(kind,pose);im.paste(a,(x-20,y-45),a)
    if label:
        w=int(d.textlength(label,font=font));rect((x-w//2-3,y-61,x+w//2+3,y-49),0);text(x-w//2,y-61,label)

# Hand-placed geometry. No stochastic or noise texture generation.
if STYLE==0:
    rect((0,30,639,325),1)
    for row in range(-3,12):
        for col in range(-4,13):
            x=320+(col-row)*32;y=52+(col+row)*16
            if 30<y<328:diamond(x,y,32,16,2 if (col+row)%3 else 2)
    poly([(0,205),(42,184),(300,313),(555,185),(640,227),(390,352),(309,352)],5)
    for x,y in [(80,223),(144,255),(208,287),(433,277),(497,245)]:line([(x-18,y),(x,y+9),(x+16,y+1)],6)
    portal(328,159);tree(127,159);tree(493,151)
    # House with two unequal lit faces and diamond-grid footprint.
    poly([(16,87),(79,55),(141,86),(78,118)],8)
    poly([(20,89),(78,118),(78,185),(20,156)],5);poly([(78,118),(137,89),(137,157),(78,185)],6)
    poly([(12,86),(74,36),(145,83),(78,117)],8);poly([(12,86),(74,36),(78,63),(43,100)],9)
    poly([(44,120),(62,129),(62,161),(44,152)],7);poly([(94,128),(115,117),(115,137),(94,148)],0)
    actors=[(316,247,'warrior',0,'Bram'),(372,270,'mage',0,'Lyra'),(445,224,'orc',0,None),(227,256,'rat',0,None)]
elif STYLE==1:
    rect((0,30,639,325),1)
    poly([(0,121),(45,86),(101,111),(156,76),(219,124),(288,84),(360,122),(432,91),(520,123),(580,87),(639,118),(639,280),(0,280)],2)
    rect((0,216,639,324),6);rect((0,216,639,227),4)
    for x in range(0,640,32):line([(x,239),(x+16,239),(x+16,255)],7)
    rect((0,278,639,321),5);line([(0,278),(639,278)],12)
    tree(102,219);tree(541,221);portal(418,216)
    rect((0,131,64,215),5);rect((49,135,65,215),6)
    poly([(0,130),(26,85),(80,130)],8);line([(0,126),(26,85),(56,110)],9,3)
    rect((17,170,37,215),7);rect((12,146,25,159),0)
    actors=[(264,278,'warrior',0,'Bram'),(196,278,'mage',0,'Lyra'),(492,278,'orc',0,None),(347,278,'rat',0,None)]
elif STYLE==2:
    rect((0,30,639,325),2)
    poly([(0,236),(104,236),(104,192),(232,192),(232,166),(405,166),(405,197),(640,197),(640,246),(369,246),(369,220),(266,220),(266,244),(146,244),(146,281),(0,281)],5)
    for x,y in [(40,80),(160,112),(450,85),(546,151),(79,308),(380,294),(575,290)]:
        for dx,dy in [(-6,0),(0,-4),(6,0)]:line([(x+dx,y+dy),(x+dx+3,y+dy-3)],3)
    portal(324,155);tree(113,155);tree(506,170)
    rect((12,76,67,158),5);rect((61,76,67,158),6)
    poly([(5,79),(39,48),(74,79)],8)
    for y in range(62,78,5):line([(28,y),(48,y)],9)
    rect((30,125,49,158),7)
    for x in range(16,64,8):line([(x,87),(x+3,90)],6)
    actors=[(296,232,'warrior',0,'Bram'),(350,240,'mage',0,'Lyra'),(444,231,'orc',0,None),(211,226,'rat',0,None)]
else:
    rect((0,30,639,325),5)
    poly([(0,201),(115,173),(241,187),(329,162),(436,183),(640,150),(640,211),(436,234),(330,213),(246,239),(117,223),(0,252)],6)
    line([(0,201),(115,173),(241,187),(329,162),(436,183),(640,150)],0)
    portal(330,155);tree(134,166);tree(520,160)
    rect((7,87,76,167),4);rect((65,87,76,167),6)
    poly([(0,89),(40,45),(87,89)],0);poly([(4,85),(40,49),(61,85)],8)
    for x in range(9,63,7):line([(x,100),(x,156)],5)
    rect((30,131,48,167),0)
    for x,y in [(48,290),(151,280),(397,291),(579,272)]:
        line([(x,y),(x+17,y-4)],6);line([(x+4,y+4),(x+21,y)],6)
    actors=[(292,230,'warrior',0,'Bram'),(354,231,'mage',0,'Lyra'),(449,226,'orc',0,None),(210,217,'rat',0,None)]
# Deliberate stitch paths and masonry marks, restricted away from combat silhouettes.
if REV>=2:
    if STYLE==2:
        for xx in range(10,102,8):
            line([(xx,239),(xx+3,242)],6);line([(xx,274),(xx+3,277)],6)
        for xx in range(414,635,8):
            line([(xx,200),(xx+3,203)],6);line([(xx,239),(xx+3,242)],6)
    if STYLE==0:
        for xx,yy in [(102,234),(166,266),(230,298),(411,290),(475,258)]:
            line([(xx-9,yy),(xx+3,yy+6),(xx+15,yy)],6)
    if STYLE==1:
        for xx in [123,151,384,552]:
            line([(xx,217),(xx+3,211),(xx+5,217),(xx+9,213)],3)
    if STYLE==3:
        for xx,yy in [(102,156),(487,150)]:
            for offset in range(0,17,4):line([(xx+offset,yy),(xx+offset+10,yy-5)],0)
# A deliberate, straight incision with severed threads; not a lightning bolt.
sx,sy=(559,235) if STYLE!=1 else (589,249)
line([(sx,sy-45),(sx,sy+18)],0,5);line([(sx-1,sy-45),(sx-1,sy+18)],14)
for yy in range(sy-40,sy+18,9):line([(sx-11,yy-3),(sx-4,yy),(sx+4,yy),(sx+11,yy+3)],13)
for args in actors:actor(*args)
if REV>=1:
    # Selection corners do not compete with the seam colour.
    x,y=actors[0][:2]
    for side in [-1,1]:line([(x+side*15,y-3),(x+side*18,y),(x+side*15,y+3)],12)
if REV>=2:
    # Simplify terrain near the feet and add lit stone top planes.
    for x,y in [(182,145),(471,294)]:
        poly([(x-6,y),(x-3,y-7),(x+5,y-7),(x+9,y),(x+5,y+4),(x-5,y+4)],10)
        line([(x-5,y-1),(x-2,y-6),(x+4,y-6)],11)
        line([(x,y-4),(x,y+1),(x+3,y+1)],13)
# Minimal gameplay chrome; bitmap mask makes all text strictly aliased.
rect((0,0,639,29),0);text(12,5,'STRINGS  /  '+NAMES[STYLE]);text(416,5,'HOLLOWMERE / EAST' )
rect((0,326,639,359),0);text(12,331,'Bram  240 / 240');rect((12,346,131,349),8);rect((12,346,119,349),9)
for i,label in enumerate(['1  CUT','2  GUARD','3  THREAD','4  HEAL']):
    x=170+i*86;d.rectangle((x,332,x+79,353),outline=P[6]);text(x+5,336,label)
text(534,336,'12 nearby',11)
im.save(OUT/'scene.png');im.resize((1920,1080),Image.Resampling.NEAREST).save(OUT/'scene_3x.png')
# All six cells: native strip above the exact 6x nearest-neighbour strip.
sheet=Image.new('RGB',(6*240,370),P[0]); sd=ImageDraw.Draw(sheet); sd.fontmode='1'
for i,label in enumerate(['IDLE','WALK A','WALK B','ATTACK','FRONT','BACK']):
    a=sprite('warrior',i);sheet.paste(a,(i*240+100,23),a)
    big=a.resize((240,288),Image.Resampling.NEAREST);sheet.paste(big,(i*240,80),big)
    sd.text((i*240+8,4),label,font=font,fill=P[12])
sheet.save(OUT/'hero_sheet.png')
print(OUT.name,REV,len(im.getcolors(100000)))
