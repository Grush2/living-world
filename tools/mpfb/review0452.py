"""Сводка и материалы из изолированных прогонов 004.5.2."""
from pathlib import Path
import csv
import json
import math
from statistics import median, mean
import subprocess
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFont

root = Path(sys.argv[1]).resolve()
ffmpeg = sys.argv[2]
frames = root/"frames"
equipment = root/"gear"/"frames"
ink = "#172839"
accent = "#82ebcc"
cols = ["Скелет · эталон", "BAT без форм", "BAT с формами"]

def load(name):
    return json.loads((root/(name+".json")).read_text())

def dump(name, data):
    (root/(name+".json")).write_text(json.dumps(data, indent=2))

def save_csv(name, data):
    with (root/name).open("w",encoding="utf-8-sig",newline="") as out:
        writer=csv.DictWriter(out,fieldnames=list(data[0]))
        writer.writeheader()
        writer.writerows(data)

def title(img,x,y,text,size=24,color="white"):
    ImageDraw.Draw(img).text((x,y),text,fill=color,font=ImageFont.truetype("C:/Windows/Fonts/arial.ttf",size))

def get(key,path=frames):
    with Image.open(path/(key+".png")) as img:
        return img.convert("RGB")

meta=load("geometry")
rows=load("geometry_rows")
assert len(meta["groups"])==15
assert not load("gear/equipment_checks")["failures"]
assert len(rows)==len(meta["tests"])*sum(map(len,meta["groups"].values()))
silhouettes=[]
for model in meta["groups"]:
    for key in meta["tests"]:
        picture=get(model+"_"+key)
        masks=[]
        for i in range(3):
            block=picture.crop((480*i,0,480*(i+1),480))
            mask=ImageChops.difference(block,Image.new("RGB",block.size,block.getpixel((0,0)))).convert("L").point(lambda x:255 if x>8 else 0)
            assert mask.getbbox()
            masks.append(mask)
        record=dict(model=model,pose=key)
        for tag,mask in zip(["off","on"],masks[1:]):
            record[tag]=ImageChops.darker(masks[0],mask).histogram()[255]/ImageChops.lighter(masks[0],mask).histogram()[255]
        silhouettes.append(record)
save_csv("silhouette.csv",silhouettes)
print("IoU",[(k,min(r[k] for r in silhouettes),median(r[k] for r in silhouettes)) for k in ("off","on")])
print("stretch",[(sum(r["stretch"][i][1] for r in rows),max(r["stretch"][i][0] for r in rows)) for i in range(3)])
print("contacts",[sum(r["pairs"][i] for r in rows) for i in range(3)])
print("new",[(sum(r["new_pairs"][i] for r in rows),sum(r["new_edges"][i] for r in rows)) for i in range(2)])
print("bytes",sum(meta["sizes"].values()))
measure=[]
for tag in ["off452","on452"]:
    series=load("../bench_"+tag)
    peak=int((root/(tag+".ram")).read_text().split()[1])
    textures,groups,hashes=load(tag)
    assert all(meta["hash"][k]==v for k,v in hashes.items())
    print(tag,peak,sum(textures.values()))
    for scenario in ["phase","crowd"]:
        for n in [1,100,500,1000]:
            trials=[series[scenario+str(n)+"_"+str(i)] for i in range(3)]
            dt,submit,cpu,gpu=zip(*(f for t in trials for f in t["frames"]))
            assert len(dt)==108 and min(dt)>0
            values=dict(tag=tag,mode=scenario,n=n,fps=1000/mean(dt),duration_s=sum(dt)/1000,
                        submit_ms=median(submit),cpu_ms=median(cpu),gpu_ms=median(gpu),process_peak=peak,
                        correction_bytes=sum(textures.values()),load_ms=trials[0]["load_ms"],
                        first_prep_ms=trials[0]["prep_ms"])
            for p in (50,95,99):
                values["p"+str(p)]=sorted(dt)[math.ceil(len(dt)*p/100)-1]
            for k in ["static","vram","prep_ms","draws","primitives","nodes"]:
                values[k]=median(t[k] for t in trials)
            values["groups"]=values["materials"]=8 if scenario=="phase" else groups[str(n)][0]
            measure.append({k:round(v,5) if isinstance(v,float) else v for k,v in values.items()})
            print(scenario,n,*[round(values[k],2) for k in ["fps","p95","gpu_ms"]],round(values["vram"]/2**20))
save_csv("performance.csv",measure)

def sheet(file,shots,height=396):
    img=Image.new("RGB",(1440,60+(height+48)*len(shots)),ink)
    for j,c in enumerate(cols):
        title(img,480*j+90,14,c,27,accent)
    for i,(key,label,box) in enumerate(shots):
        source=get(key)
        y=60+i*(height+48)
        title(img,24,y,label,23)
        for j in range(3):
            tile=source.crop((480*j,0,480*j+480,480))
            if box:tile=tile.crop(box)
            if not box:tile.thumbnail((480,height))
            if box:tile=tile.resize((480,height),Image.Resampling.LANCZOS)
            img.paste(tile,(480*j+(480-tile.width)//2,y+42))
    img.save(root/file)

sheet("01_body_corrections.png",[
    ("Cfitted_armsR12","C  /  подъём руки",None),("Bfitted_bar_12","B  /  поза двуручного хвата",None),
    ("Afitted_crouch_24","A  /  глубокий присед",None)])
sheet("02_joints.png",[
    ("Cfitted_armsR12","Плечо и подмышка  /  C",(130,73,310,193)),
    ("Bfitted_elbow","Локоть и запястье  /  B",(209,127,339,214)),
    ("Afitted_rise06","Колени и голеностоп  /  A",(108,218,318,358)),
    ("Bfitted_bar_12","Кисти  /  B",(113,153,293,273))],320)
sheet("03_profiles.png",[(p+"fitted_walk_6",p+"  /  ходьба, ключ 6",None) for p in "ABC"])
sheet("04_fitted_clothing.png",[
    ("Bfitted_pickup_16","Жилет и повязка  /  подбор",None),
    ("Bloose_down_12","Повязка без жилета  /  приседание",None),
    ("Cloose_walk_6","Свободный край повязки  /  шаг",(127,154,337,294))],320)
sheet("05_loose_clothing.png",[(k+"_crouch_24",label+"  /  середина приседа, VAT включён во всех колонках",None)
     for k,label in [("Atunic","A · туника"),("Bskirt","B · юбка"),("Ccloak","C · плащ")]]+
      [("Atunic_pickup_16","A · туника  /  подбор, ключ 16  /  две дополнительные пары треугольников",None)])
img=Image.new("RGB",(1440,890),ink)
source=get("Bfitted_idle_0")
original=source.crop((0,0,480,480))
bbox=ImageChops.difference(original,Image.new("RGB",original.size,original.getpixel((0,0)))).getbbox()
y=70
for i,c in enumerate(cols):title(img,80+480*i,20,c,26,accent)
for n in [64,128,256]:
    width=round(480*n/(bbox[3]-bbox[1]))
    title(img,12,y,str(n)+" px",20)
    for j in range(3):
        tile=source.crop((480*j,0,480*j+480,480)).resize((width,width),Image.Resampling.LANCZOS)
        img.paste(tile,(240+480*j-width//2,y))
    y+=width+24
img.crop((0,0,1440,min(y,890))).save(root/"06_game_scale.png")
img=Image.new("RGB",(1440,1344),ink)
for i,(k,label) in enumerate([("switch_012","Две руки"),("switch_080","Снятие предметов"),("two_020","Двуручный хват"),("independent_060","Разные владельцы"),("compare_1","Скелет слева, GPU справа"),("switch_036","Смена предметов")]):
    x,y=i%2*720,i//2*448
    title(img,x+14,y+5,label)
    img.paste(get(k,equipment).resize((720,405)),(x,y+40))
img.save(root/"07_equipment_regression.png")
img=Image.new("RGB",(1440,1090),ink)
title(img,24,20,"Смешанная толпа  /  1280 × 1280  /  RTX 4090  /  три прогона",30,accent)
for col,(field,label) in enumerate([("fps","Средний FPS"),("p95","P95, мс"),("vram","VRAM, МиБ")]):
    x=115+col*440
    title(img,x,95,label,25)
    items=[v for v in measure if v["mode"]=="crowd"]
    for i,v in enumerate(items):
        y=165+i%4*148+56*(i//4)
        if col==0 and i<4:title(img,16,y,str(v["n"]))
        value=v[field]/(2**20 if field=="vram" else 1)
        color=accent if i>=4 else "#fac48d"
        ImageDraw.Draw(img).rectangle((x,y,x+275*v[field]/max(z[field] for z in items),y+28),fill=color)
        title(img,x+295,y,f"{value:.2f}",21)
title(img,22,775,"Оранжевый — без форм     /     Бирюзовый — с формами",25)
title(img,22,825,"Пик RAM всего процесса, МиБ     "+"   /   ".join(f"{measure[i]['process_peak']/2**20:.1f}" for i in [0,8]),24)
title(img,22,895,"Повторные парные замеры  /  без форм → с формами  /  P95, мс",25,accent)
paired=list(csv.DictReader((root/"paired.csv").open()))
for i,n in enumerate([100,500,1000]):
    pair=[float(x["p95"]) for x in paired if int(x["count"])==n]
    title(img,22+i*460,970,f"{n} NPC     {pair[0]:.2f} → {pair[1]:.2f}",26)
img.save(root/"08_performance.png")

video_log={}
def encode(name,sequence,width=1440,height=480):
    path=root/name
    command=[str(ffmpeg),"-v","error","-xerror","-y","-f","rawvideo","-pix_fmt","rgb24","-s",f"{width}x{height+64}","-r","24","-i","-","-c:v","libx264","-crf","15","-pix_fmt","yuv420p","-movflags","+faststart",str(path)]
    with subprocess.Popen(command,stdin=subprocess.PIPE) as proc:
        for key,labels,base in sequence:
            frame=Image.new("RGB",(width,height+64),ink)
            for i,label in enumerate(labels):
                title(frame,20+width*i//len(labels),16,label,24,accent)
            picture=get(key,base)
            assert picture.size==(width,height)
            frame.paste(picture,(0,64))
            proc.stdin.write(frame.tobytes())
        proc.stdin.close()
        assert proc.wait()==0
    data=subprocess.check_output([str(ffmpeg),"-v","error","-xerror","-i",str(path),"-f","framemd5","-"],text=True)
    hashes=[s.split(",")[-1] for s in data.splitlines() if not s.startswith("#")]
    assert len(hashes)==len(sequence) and len(set(hashes))>1
    video_log[name]=[len(hashes),len(set(hashes))]

encode("09_body_motion.mp4",[(f"Bfitted_{i:03d}",cols,frames) for i in range(len(meta["movie"]["Bfitted"]))])
encode("10_clothing_motion.mp4",[(f"{model}_{i:03d}",[name+" · эталон"]+cols[1:],frames)
    for model,name in [("Btunic","Туника"),("Bskirt","Юбка"),("Bcloak","Плащ")] for i in range(len(meta["movie"][model]))])
encode("11_independent_phases.mp4",[(f"phase_{i:03d}",["Шаг · фаза 0","Шаг · фаза 17","Шаг · фаза 9"],frames) for i in range(72)])
encode("12_equipment_motion.mp4",[(f"{k}_{i:03d}",[label],equipment) for k,label in [("switch","Смена и снятие"),("two","Двуручный хват"),("independent","Разные владельцы")] for i in range(96)],1280,720)
dump("videos",video_log)
print(video_log)
files=sorted(root.glob("[01][0-9]_*"))
assert len(files)==12
for file in files:
    if file.suffix==".png":
        with Image.open(file) as img:img.load()
(root/"review_paths.txt").write_text("\n".join(map(str,files))+"\n",encoding="utf-8")
