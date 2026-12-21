"""Aggregate actual Compatibility captures and per-frame logs, no generated art."""
from pathlib import Path
import csv, json, math, sys, subprocess
from statistics import mean, median
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

q = Path(sys.argv[1]).resolve()
ffmpeg = sys.argv[2]
names = """profiles skin_colors hair_colors clothing_colors outfits hair_headwear equipment individuality game_scale crowd performance resource_scaling independent_motion appearance_switch outfit_equipment_switch crowd_motion""".split()
paths = [q / (f"{i:02}_{name}" + (".png" if i <= 12 else ".mp4")) for i,name in enumerate(names,1)]
navy = "#152838"
mint = "#8ae9ce"
paper = "#c6cfd7"

def read(name):
    return json.loads((q/(name+".json")).read_text())

def frame(name):
    return Image.open(q/"frames"/(name+".png")).convert("RGB")

def write(im,x,y,s,size=25,color="white",bold=False):
    font=ImageFont.truetype("C:/Windows/Fonts/arial"+("bd" if bold else "")+".ttf",size)
    draw=ImageDraw.Draw(im)
    assert x+draw.textlength(s,font=font)<=im.width,(s,im.width)
    draw.text((x,y),s,font=font,fill=color)

def canvas(i,title,w,h):
    im=Image.new("RGB",(w,h),navy)
    write(im,24,16,f"{i:02}   /   {title}",29,mint,True)
    return im

def plate(i,title,source,captions):
    parts=[frame(k) for k in source]
    w,h=parts[0].size
    im=canvas(i,title,w,64+(h+50)*len(parts))
    for j,p in enumerate(parts):
        y=64+(h+50)*j
        im.paste(p,(0,y))
        write(im,22,y+h+10,captions[j],22)
    im.save(paths[i-1])

def checks():
    results={}
    for channel in ["skin","hair","main","trim"]:
        diff=ImageChops.difference(frame("base"),frame(channel+"test"))
        box=diff.getbbox()
        assert box and 320<=box[0]<box[2]<=640
        results[channel]=box
    assert not ImageChops.difference(frame("styles"),frame("restore")).getbbox()
    box=ImageChops.difference(frame("styles"),frame("headwear")).getbbox()
    assert box and box[0]>=640 and box[2]<=960
    results["hat"]=box
    seq=[frame(f"phase{i:02}") for i in range(25)]
    errors=[]
    for i,im in enumerate(seq):
        for j in [1,2]:
            diff=ImageChops.difference(seq[(i+17*j)%25].crop((0,0,320,520)),im.crop((320*j,0,320*(j+1),520)))
            errors.append(max(ImageStat.Stat(diff).mean))
    assert max(errors)<.01 and len({im.tobytes() for im in seq})>20
    results["phase_max"]=max(errors)
    results["phase_count"]=len(errors)
    for j in range(120):
        diff=ImageChops.difference(frame(f"14_{j:03}"),frame(f"15_{j:03}"))
        box=diff.getbbox()
        assert box and 320<=box[0]<box[2]<=640,(j,box)
    results["switch_frame_pairs"]=120
    results["prior_geometry"]=json.loads((q.parent/"corrections_review/checks.json").read_text())["geometry_regression_pass"]
    (q/"pixels.json").write_text(json.dumps(results,indent=2))
    print(results)
    assert not read("tests")["failures"]

def stills():
    plate(1,"Профили   A   /   B   /   C",["profiles"],["Один костюм, поза и свет. Исходные цвета."])
    plate(2,"Кожа   /   постоянное освещение",["skin"],["Исходный оттенок слева. Меняется только множитель цвета поверхности тела."])
    plate(3,"Волосы   /   базовая причёска",["hair"],["Исходный цвет, холодный, рыжий и светлый варианты."])
    plate(4,"Одежда   /   основной и дополнительный цвет",["cloth"],["Жилет и повязка используют основной оттенок. Пояс и обувь используют дополнительный."])
    plate(5,"Костюмы   /   повязка, жилет, туника, юбка, плащ",["suits"+k for k in "ABC"],["Телосложение "+k for k in "ABC"])
    plate(6,"Головной убор   /   третий персонаж",["headwear","restore"],["Базовая и короткая причёски. Под убором волосы полностью скрыты.","После снятия восстановлена короткая причёска."])
    plate(7,"Предметы   /   независимые крепления",["equipment"],["Пустые руки, меч справа, щит слева, топор и щит, один посох в двух руках."])
    plate(8,"Одна группа   /   независимые движения",["diverse","diverse2"],["Такт 3","Такт 18"])
    im=canvas(9,"Условная высота   /   без увеличения кадров",1380,1120)
    y=64
    for px in [64,128,256]:
        a=frame("scale"+str(px))
        write(im,50,y,str(px)+" px   ·   базовая высота 1,8 м",21)
        im.paste(a,((1380-a.width)//2,y+32))
        y+=a.height+46
    im.save(paths[8])
    im=canvas(10,"Смешанная группа   /   одинаковый ракурс",1920,764)
    for j,n in enumerate([100,500,1000]):
        im.paste(frame("crowd"+str(n)).resize((640,640),Image.Resampling.LANCZOS),(640*j,64))
        write(im,640*j+24,717,str(n)+" NPC")
    im.save(paths[9])

def summarize():
    ram=[(int(t)/1000,int(v)/2**20) for t,v in csv.reader((q/"ram.csv").open())]
    data=read("bench453")
    assert len(data)==60
    summaries=[]
    for n in [1,100,500,1000]:
        for case in "ABCDE":
            runs=[r for r in data if r["case"]==case and r["n"]==n]
            assert len(runs)==3
            a=runs[0]
            rows=[f for r in runs for f in r["frames"]]
            assert len(rows)==270
            times=sorted(f[0] for f in rows)
            updates=[v for r in runs for v in r["updates"]]
            peaks=[v for t,v in ram if any(r["begin"]<=t<=r["end"] for r in runs)]
            fps=[1000/mean(f[0] for f in r["frames"]) for r in runs]
            result=dict(n=n,case=case,fps=1000/mean(times),low=min(fps),high=max(fps),
                        cpu=median(f[1] for f in rows),gpu=median(f[2] for f in rows),
                        step=median(f[3] for f in rows),prep=median(r["prep"] for r in runs),
                        update=median(updates or [0]),ram=max(peaks),vram=max(r["vram"] for r in runs)/2**20)
            for p in (50,95,99):result["p"+str(p)]=times[math.ceil(p*len(times)/100)-1]
            for k in ["draw","materials","groups","meshes","textures","state","buffer","array_bytes","texture_bytes"]:result[k]=a[k]
            summaries.append({k:round(v,4) if isinstance(v,float) else v for k,v in result.items()})
    with (q/"summary.csv").open("w",newline="") as out:
        writer=csv.DictWriter(out,fieldnames=summaries[0])
        writer.writeheader()
        writer.writerows(summaries)
    for i,title,fields,labels in [
        (11,"Время кадра   /   три серии по 90 кадров","n case fps p50 p95 p99 cpu gpu step","NPC Серия FPS P50 P95 P99 CPU GPU Скрипт"),
        (12,"Активные ресурсы   /   общая память процесса и рендера","n case groups materials meshes textures draw ram vram","NPC Серия Группы Материалы Сетки Текстуры Вызовы RAM VRAM")]:
        im=canvas(i,title,1620,1120)
        write(im,24,64,"A одинаковые    B цвета    C профили и костюмы    D смешанные    E смешанные с обновлениями",24)
        for j,s in enumerate(labels.split()):write(im,24+178*j,124,s,23,mint,True)
        for k,r in enumerate(summaries):
            y=170+k*40
            if (k//5)%2:ImageDraw.Draw(im).rectangle((0,y-3,1620,y+36),fill="#203c51")
            for j,f in enumerate(fields.split()):
                v=r[f]
                write(im,24+178*j,y,f"{v:.2f}" if isinstance(v,float) else str(v),23)
        write(im,24,1000,"Время в мс. CPU и GPU — медианы рендера. Скрипт — обновление анимации и креплений." if i==11 else "Память в МиБ с предварительно загруженным каталогом. Группы и ресурсы на старте, вызовы в конце серии.",22)
        write(im,24,1052,"Godot Compatibility    /    1280 × 1280    /    RTX 4090    /    полная геометрия",21,mint)
        im.save(paths[i-1])

def movies():
    for i,title in enumerate(["Разные клипы, фазы и скорости","Внешность второго персонажа","Одежда и предметы второго персонажа","100 NPC в движении"],13):
        w,h=frame(f"{i}_000").size
        dest=paths[i-1]
        args=[ffmpeg,"-v","error","-xerror","-y","-f","rawvideo","-pix_fmt","rgb24","-s",f"{w}x{h+64}","-r","24","-i","-","-c:v","libx264","-crf","15","-pix_fmt","yuv420p","-movflags","+faststart",str(dest)]
        with subprocess.Popen(args,stdin=subprocess.PIPE) as proc:
            for j in range(120):
                im=canvas(i,title,w,h+64)
                raw=frame(f"{i}_{j:03}")
                assert raw.size==(w,h)
                im.paste(raw,(0,64))
                proc.stdin.write(im.tobytes())
        assert not proc.returncode

def verify():
    results={}
    for path in paths[:12]:
        with Image.open(path) as im:
            im.load()
            assert im.width>=900 and len(im.resize((120,80)).getcolors(9600))>30
            results[path.name]=im.size
    for path in paths[12:]:
        data=subprocess.check_output([ffmpeg,"-v","error","-xerror","-i",str(path),"-f","framemd5","-"],text=True)
        hashes=[s.split(",")[-1] for s in data.splitlines() if s and not s.startswith("#")]
        assert len(hashes)==120 and len(set(hashes))>20
        results[path.name]=[len(hashes),len(set(hashes))]
    (q/"media.json").write_text(json.dumps(results,indent=2))
    (q/"review_paths.txt").write_text("\n".join(map(str,paths))+"\n",encoding="utf-8")
    print(results)

def regressions():
    """Compare neutral output against the accepted technical baseline and retain BVH failures."""
    old=q.parent/"corrections_review"
    for filename in ["geometry.json","geometry_rows.json","error_summary.json"]:
        assert read(filename[:-5])==json.loads((old/filename).read_text()),filename
    baseline=list((old/"frames").glob("*.png"))
    assert len(baseline)>=285
    changed=[]
    for path in baseline:
        if path.read_bytes()!=(q/"frames"/path.name).read_bytes():
            if ImageChops.difference(Image.open(path).convert("RGB"),frame(path.stem)).getbbox():
                changed.append(path.name)
    gear=read("gear/equipment_checks")
    assert gear["checks"]==41589 and not gear["failures"]
    rows=read("geometry_rows")
    result={"old_frames":len(baseline),"different_frames":changed,"gear":gear["checks"],
            "pairs":[[r["model"],r["pose"],r["part"],r["new_pairs"][1]] for r in rows if r["new_pairs"][1]],
            "stretch":sum(r["new_edges"][1] for r in rows)}
    result["strict_geometry_pass"]=not (result["pairs"] or result["stretch"])
    (q/"regressions.json").write_text(json.dumps(result,indent=2))
    print(result)
    assert not changed and not result["stretch"]



if __name__=="__main__":
    if "--regression" in sys.argv:
        regressions()
    else:
        checks()
        stills()
        summarize()
        movies()
        verify()
