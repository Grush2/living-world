"""Контактные листы из кадров сцены и графики по CSV."""
from pathlib import Path
import csv
import subprocess
import sys
from PIL import Image, ImageDraw, ImageFont

r = Path(sys.argv[1])
ff = sys.argv[2]
f = r/"frames"
out = r/"review"
ink = "#14273b"
white = "#f4f8fc"
accent = "#71e5cf"
def label(img,x,y,s,size=22,color=white):
    ImageDraw.Draw(img).text((x,y),s,font=ImageFont.truetype("C:/Windows/Fonts/arial.ttf",size),fill=color)
def board(w,h,title):
    img = Image.new("RGB",(w,h),ink)
    label(img,24,16,title,28,accent)
    return img
def get(name):
    return Image.open(f/(name+".png")).convert("RGB")
def save(img,key):
    img.save(out/(key+".png"))

names = ["A   Скелет","B   Матрицы GPU","C   Спрайт","D   Гибрид"]
for key,title,files in [
    ("01_architectures","Сравнение   /   B • приталенный комплект • 45°/35°",["anim0005","anim0078","anim0110"]),
    ("04_equipment","Предметы   /   одна рука • две руки • подбор",["item0015","item0042","item0074"])]:
    img = board(1280,1060,title)
    for i,name in enumerate(names):label(img,40+320*i,62,name)
    for i,file in enumerate(files):img.paste(get(file),(0,100+i*320))
    save(img,key)
source = get("anim0005")
bg = Image.new("RGB",source.size,source.getpixel((0,0)))
from PIL import ImageChops
box = ImageChops.difference(source,bg).crop((0,0,320,320)).getbbox()
height = box[3]-box[1]
print("height",height)
img = board(1680,902,"Масштаб по высоте A в стойке   /   один кадр • одинаковая проекция")
for i,name in enumerate(names):label(img,196+i*378,68,name)
y=104
for size in [64,128,256]:
    tile=round(size*320/height)
    label(img,26,y+tile//2-10,str(size)+" px")
    for j in range(4):
        img.paste(source.crop((320*j,0,320*(j+1),320)).resize((tile,tile),Image.Resampling.LANCZOS),(320+j*378-tile//2,y))
    y+=tile+10
save(img,"02_scale")
img=board(1280,1020,"Пакетная 3D-модель   /   три телосложения и варианты одежды")
img.paste(get("profiles").crop((0,195,1280,1085)),(0,90))
for j,t in enumerate(["B • приталенная","A • приталенная","C • приталенная","B • туника","A • юбка","C • плащ"]):
    label(img,105+(j%3)*426,55 if j<3 else 978,t)
save(img,"03_diversity")
for key,file in zip(["05_crowd_100","06_crowd_1000","07_crowd_large"],["crowd0000","grid1000","grid10000"]):
    save(get(file),key)
img=board(1440,596,"Гибрид   /   приближение, переход и дальний план")
for i,(frame,title) in enumerate([(0,"GPU"),(12,"Смешивание"),(24,"Спрайты")]):
    img.paste(get("lod%04d"%frame).resize((480,480)),(480*i,64))
    label(img,480*i+26,554,title)
save(img,"08_lod")
save(get("overlap"),"15_overlap")

rows=list(csv.DictReader((r/"performance.csv").open(encoding="utf-8-sig")))
for field,key,title in [("fps","09_performance","Средний FPS   /   ходьба, один комплект • 1280 × 1280"),
                        ("vram","10_memory","Видеопамять Godot, МиБ   /   один комплект • логарифмические полосы")]:
    img=board(1440,860,title)
    for col,name in enumerate(names):
        x=126+col*325
        label(img,x,84,name)
        for j,n in enumerate([1,10,100,500,1000,2000,5000,10000]):
            y=146+j*78
            if col==0:label(img,24,y,str(n))
            match=[v for v in rows if v["series"] in [["A","limitA"],["finalB","limitB"],["C"],["finalD"]][col] and v["mode"]=="phase" and int(v["n"])==n]
            if not match:
                label(img,x,y,"нет замера")
                continue
            v=float(match[0][field])
            if field=="vram":v/=2**20
            import math
            length=math.log1p(v)/math.log(15001) if field=="vram" else v/125
            ImageDraw.Draw(img).rectangle((x,y+34,x+max(1,270*length),y+46),fill=["#e79077","#72beff",accent,"#ffcf74"][col])
            label(img,x,y,f"{v:.1f}")
    label(img,24,795,"6 вариантов • GLB и VAT отдельно от кадров • 25 листов PNG ≈ 45 МиБ" if field=="vram" else "3 прогона   /   наблюдаемый потолок около 120 FPS   /   без симуляции")
    save(img,key)
for stem,key,n in [("anim","11_animation",188),("crowd","12_crowd",72),("lod","13_lod",96),("item","14_equipment",105)]:
    files=sorted(f.glob(stem+"????.png"))
    assert [p.stem for p in files]==[stem+("%04d"%i) for i in range(n)],(stem,len(files))
    path=out/(key+".mp4")
    cmd=[ff,"-v","error","-xerror","-y"]
    subprocess.run(cmd+["-framerate","24","-i",str(f/(stem+"%04d.png")),"-c:v","libx264","-crf","15","-pix_fmt","yuv420p","-movflags","+faststart",str(path)],check=True)
    raw=subprocess.check_output(cmd+["-i",str(path),"-f","framemd5","-"])
    hashes=[line.split(b",")[-1] for line in raw.splitlines() if not line.startswith(b"#")]
    print(key,len(hashes),len(set(hashes)))
    assert len(hashes)==n and len(set(hashes))>n/2
