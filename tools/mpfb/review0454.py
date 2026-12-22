"""Report only measured data and untouched viewport captures."""
from pathlib import Path
from statistics import median,mean
import csv,json,sys,subprocess
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageChops
q=Path(sys.argv[1]).resolve()
ffmpeg=sys.argv[2]
names="lod_geometry profiles outfits corrections equipment individuality game_scale lod_thresholds crowd performance memory resource_scaling lod_switch lod_motion equipment_switch individuality_switch crowd_lod".split()
paths=[q/(f"{i:02}_{name}"+(".png" if i<=12 else ".mp4")) for i,name in enumerate(names,1)]
def read(name):
    return json.loads((q/(name+".json")).read_text())
def csvfile(name,rows):
    with (q/name).open("w",newline="",encoding="utf-8-sig") as file:
        w=csv.DictWriter(file,fieldnames=rows[0])
        w.writeheader()
        w.writerows(rows)
def pic(label):
    return Image.open(q/"frames"/(label+".png")).convert("RGB")
def text(im,x,y,s,size=23,color="white"):
    draw=ImageDraw.Draw(im)
    font=ImageFont.truetype("C:/Windows/Fonts/arial.ttf",size)
    assert x+draw.textlength(s,font=font)<=im.width and y+size<=im.height,s
    draw.text((x,y),s,font=font,fill=color)
def canvas(i,title,w,h):
    im=Image.new("RGB",(w,h),"#14283b")
    text(im,22,14,f"{i:02}   /   "+title,29,"#8ce9ca")
    return im

def resources():
    catalog=read("catalog")
    stats=read("levels")["stats"]
    models=[]
    for name,parts in catalog["assets"].items():
        totals=np.array([stats[k] for k in parts.values()]).sum(axis=0)
        for level,(v,t) in enumerate(totals):
            models.append(dict(model=name,level=level,vertices=v,triangles=t,percent=round(100*t/totals[0,1],2)))
    csvfile("models.csv",models)
    print([x for x in models if x["model"]=="Bfitted"])
    return models

def summary():
    ram=np.loadtxt(q/"ram.csv",delimiter=",")
    rows=[]
    data=read("bench454")
    assert len(data)==75
    for n in [1,100,500,1000,2000]:
        for case in "ABCDE":
            runs=[x for x in data if x["case"]==case and x["n"]==n]
            times=np.vstack([r["frames"] for r in runs])
            assert times.shape==(270,4)
            fps=[1000/mean(f[0] for f in r["frames"]) for r in runs]
            cpu,gpu,script=np.median(times[:,1:],axis=0)
            p50,p95,p99=np.percentile(times[:,0],[50,95,99],method="inverted_cdf")
            peak=max(ram[(ram[:,0]>=r["begin"]*1000)&(ram[:,0]<=r["end"]*1000),1].max() for r in runs)
            row=dict(n=n,case=case,fps=1000/times[:,0].mean(),p50=p50,p95=p95,p99=p99,cpu=cpu,gpu=gpu,script=script,
                     switch=median([t for r in runs for t in r["updates"]] or [0]),ram=peak/2**20,vram=max(r["vram"] for r in runs)/2**20,
                     prep=median(r["prep"] for r in runs),low=min(fps),high=max(fps))
            for k in ["triangles","groups","draw","materials","meshes","textures","array_bytes","texture_bytes","buffer"]:
                row[k]=runs[0][k]
            rows.append({k:round(v,4) if isinstance(v,float) else v for k,v in row.items()})
    csvfile("summary.csv",rows)
    return rows

def compare():
    results=[]
    for label in ["profiles","outfits","equipment","individuality","joints","diag","scale64","scale128","scale256"]:
        def mask(i):
            pixels=np.asarray(pic(label+str(i))).astype(int)
            return np.abs(pixels-pixels[0,0]).max(axis=2)>12
        a=mask(0)
        for i in [1,2]:
            b=mask(i)
            results.append(dict(scene=label,lod=i,iou=float((a&b).sum()/(a|b).sum())))
    csvfile("silhouette.csv",results)
    print(min(results,key=lambda r:r["iou"]))
    for i,title,key in [(2,"Телосложения A, B и C","profiles"),(3,"Повязка, жилет, туника, юбка, плащ","outfits"),
                        (5,"Пустые руки, меч, щит, два предмета, посох","equipment"),(6,"Цвета, волосы, убор и предметы","individuality")]:
        w,h=pic(key+"0").size
        im=canvas(i,title,w+104,64+3*h)
        for j in range(3):
            text(im,12,60+j*h+h//2,f"LOD {j}")
            im.paste(pic(key+str(j)),(100,60+j*h))
        im.save(paths[i-1])
    im=canvas(4,"Суставы и ткань   /   плечо, локоть, колено, подбор, подъём",1900,2270)
    for j in range(3):
        im.paste(pic("diag"+str(j)),(100,60+j*730))
        text(im,10,360+j*730,f"LOD {j}")
    im.save(paths[3])
    im=canvas(7,"Игровой ракурс   /   исходные пиксели",1470,2850)
    y=64
    for px in [64,128,256]:
        for j in range(3):
            text(im,16,y+px-12,f"{px} px · LOD {j}",20)
            im.paste(pic("scale"+str(px)+str(j)),(167,y))
            y+=px*2+8
    im.save(paths[6])
    im=canvas(9,"500 персонажей   /   принудительное смешение уровней",1280,1344)
    im.paste(pic("crowd"),(0,64))
    im.save(paths[8])

def tables(rows,models):
    im=canvas(1,"Профиль B   /   жилет   /   вершины и треугольники",1200,820)
    for i,r in enumerate(x for x in models if x["model"]=="Bfitted"):
        im.paste(pic("profiles"+str(i)).crop((320,0,640,640)),(40+400*i,60))
        text(im,50+400*i,718,f"LOD {i}     {r['percent']}%")
        text(im,50+400*i,760,f"{r['vertices']} вер.     {r['triangles']} тр.")
    im.save(paths[0])
    im=canvas(8,"Ортографическая камера   /   гистерезис",1260,490)
    text(im,24,80,"Отдаление     LOD0 → LOD1 ниже 168 px     ·     LOD1 → LOD2 ниже 80 px")
    text(im,24,126,"Приближение     LOD2 → LOD1 от 96 px     ·     LOD1 → LOD0 от 192 px")
    for j,(px,level) in enumerate(read("switches")["steps"]):
        x=24+j*81
        ImageDraw.Draw(im).rectangle((x,220,x+73,330),fill=["#206766","#335b8a","#7b5043"][level])
        text(im,x+10,230,str(px))
        text(im,x+6,288,f"LOD{level}",19)
    text(im,24,380,"Верхний ряд — высота в пикселях. Нижний — фактический выбор при смене масштаба.")
    im.save(paths[7])
    for i,title,fields,heads in [(10,"Время кадра   /   мс, кроме FPS","n case fps p50 p95 p99 cpu gpu script switch","NPC Серия FPS P50 P95 P99 CPU GPU Скрипт Смена"),
        (11,"Память в МиБ   /   ресурсы на старте серии","n case ram vram groups draw materials meshes textures triangles","NPC Серия RAM VRAM Группы Вызовы Материалы Сетки Текстуры Треуг.")]:
        im=canvas(i,title,1740,1250)
        text(im,22,72,"A — LOD0      B — LOD1      C — LOD2      D — смешанные      E — переключение каждые 15 кадров")
        for j,h in enumerate(heads.split()):text(im,22+170*j,130,h,22,"#8ce9ca")
        for k,r in enumerate(rows):
            y=178+40*k
            if (k//5)%2:ImageDraw.Draw(im).rectangle((0,y-3,1740,y+35),fill="#223d53")
            for j,f in enumerate(fields.split()):
                v=r[f]
                text(im,22+170*j,y,f"{v:.2f}" if isinstance(v,float) else str(v),22)
        text(im,22,1190,"Godot Compatibility    /    RTX 4090    /    1280 × 1280    /    3 серии по 90 кадров")
        im.save(paths[i-1])
    im=canvas(12,"Активные ресурсы   /   1000 NPC",1450,630)
    for j,r in enumerate(rows[15:20]):
        text(im,30,95+j*60,f"{r['case']}     Массивы сеток   {r['array_bytes']/2**20:.2f} МиБ      Текстуры   {r['texture_bytes']/2**20:.2f} МиБ      Буфер экземпляров   {r['buffer']/1024:.1f} КиБ")
    c=read("catalog")
    text(im,30,432,f"Общие коррекции   {sum(c['shapes'].values())/2**20:.2f} МиБ     Дополнительные карты адресов   {c['remap']/1024:.1f} КиБ")
    text(im,30,488,"Прогноз при удвоении числа NPC того же состава — удвоение буферов экземпляров.")
    text(im,30,544,"Новые сочетания сеток и деформаций потребуют дополнительных общих ресурсов.")
    im.save(paths[11])

def poses():
    labels=json.loads((q.parent/"individuality_review/geometry.json").read_text())["tests"]
    rows=[]
    for label in labels:
        images=[np.asarray(pic(label+"_"+str(i)),dtype=int) for i in range(3)]
        for col,suit in enumerate(["loose","fitted","tunic","skirt","cloak"]):
            for row,profile in enumerate("ABC"):
                tiles=[a[256*row:256*row+256,256*col:256*col+256] for a in images]
                masks=[np.abs(tile-images[0][0,0]).max(axis=2)>12 for tile in tiles]
                for i in [1,2]:
                    overlap=masks[0]&masks[i]
                    assert overlap.any()
                    rows.append(dict(model=profile+suit,pose=label,level=i,iou=float(overlap.sum()/(masks[0]|masks[i]).sum()),
                        mae=float(np.abs(tiles[0]-tiles[i])[overlap].mean())))
    csvfile("poses.csv",rows)
    for i in [1,2]:
        selected=[r for r in rows if r["level"]==i]
        print(min(selected,key=lambda r:r["iou"]),max(selected,key=lambda r:r["mae"]))

def videos():
    report={}
    for i,title in enumerate(["Приближение и отдаление","Одна фаза   /   LOD0, LOD1, LOD2","Смена предметов и костюма в центре","Внешность и фазы при смене уровня","Толпа   /   три группы приоритета"],13):
        trace=read("trace"+str(i))
        dest=paths[i-1]
        args=[ffmpeg,"-v","error","-xerror","-y","-f","rawvideo","-pix_fmt","rgb24","-s","1280x784","-r","24","-i","-","-c:v","libx264","-crf","15","-pix_fmt","yuv420p","-movflags","+faststart",str(dest)]
        with subprocess.Popen(args,stdin=subprocess.PIPE) as proc:
            for j,(px,a,b,c) in enumerate(trace):
                raw=pic(f"{i}_{j:03}")
                assert raw.size==(1280,720)
                im=canvas(i,title,1280,784)
                text(im,865,19,f"{px:.0f} px     LOD   {a}   /   {b}   /   {c}",23)
                im.paste(raw,(0,64))
                proc.stdin.write(im.tobytes())
        assert not proc.returncode
        data=subprocess.check_output([ffmpeg,"-v","error","-xerror","-i",str(dest),"-f","framemd5","-"],text=True)
        hashes=[s.split(",")[-1] for s in data.splitlines() if s and not s.startswith("#")]
        assert len(hashes)==120 and len(set(hashes))>20
        report[dest.name]=[len(hashes),len(set(hashes))]
    for path in paths[:12]:
        with Image.open(path) as im:
            im.load()
            assert len(im.resize((120,80)).getcolors(9600))>30
            report[path.name]=im.size
    (q/"media.json").write_text(json.dumps(report,indent=2))
    (q/"review_paths.txt").write_text("\n".join(map(str,paths))+"\n",encoding="utf-8")
    print(report)

if __name__=="__main__":
    models=resources()
    rows=summary()
    tables(rows,models)
    compare()
    poses()
    videos()
