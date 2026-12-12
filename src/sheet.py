
import os, glob
from PIL import Image
OUT = r"./out"
files = ["rime_dusk.ico","rime_dusk_ascii.ico","rime_dusk_full.ico","rime_dusk_half.ico"]
tiles=[]
for f in files:
    p=os.path.join(OUT,f)
    im=Image.open(p); im.size=(256,256)
    im=im.convert("RGBA").resize((256,256), Image.LANCZOS)
    tiles.append(im)
# 拼一张，白底+深底各一行
sheet=Image.new("RGBA",(256*4, 256*2+40),(250,248,255,255))
for i,t in enumerate(tiles):
    sheet.alpha_composite(t,(256*i,20))
dark=Image.new("RGBA",(256*4, 256),(32,30,40,255))
for i,t in enumerate(tiles):
    dark.alpha_composite(t,(256*i,0))
sheet.alpha_composite(dark,(0,256+20)) if False else None
out=Image.new("RGBA",(256*4, 256*2+40),(250,248,255,255))
for i,t in enumerate(tiles): out.alpha_composite(t,(256*i,10))
d=Image.new("RGBA",(256*4,256),(32,30,40,255))
for i,t in enumerate(tiles): d.alpha_composite(t,(256*i,0))
out.alpha_composite(d,(0,256+20))
# 小尺寸检查行
sm=Image.new("RGBA",(256*4,40),(255,255,255,255))
x=0
for f in files:
    im=Image.open(os.path.join(OUT,f)); im.size=(16,16)
    im=im.convert("RGBA").resize((16,16), Image.LANCZOS)
    sm.alpha_composite(im,(x,12)); x+=40
    im2=Image.open(os.path.join(OUT,f)); im2.size=(32,32)
    im2=im2.convert("RGBA").resize((32,32), Image.LANCZOS)
    sm.alpha_composite(im2,(x,4)); x+=48
out=Image.new("RGBA",(256*4, 256*2+70),(250,248,255,255))
for i,t in enumerate(tiles): out.alpha_composite(t,(256*i,10))
d=Image.new("RGBA",(256*4,256),(32,30,40,255))
for i,t in enumerate(tiles): d.alpha_composite(t,(256*i,0))
out.alpha_composite(d,(0,256+20))
out.alpha_composite(sm,(0,256*2+30))
out.convert("RGB").save(os.path.join(OUT,"mascot_sheet.png"))
print("ok", os.path.getsize(os.path.join(OUT,"mascot_sheet.png")))
