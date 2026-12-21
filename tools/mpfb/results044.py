"""Воспроизведение сводок из полных протоколов Godot без округления исходных данных."""
import csv
import json
import math
import sys
from itertools import product
from pathlib import Path
from statistics import median, mean

root = Path(sys.argv[1])
def read(key):
    return json.loads((root / (key + ".json")).read_text())

def write(name, rows):
    with (root / name).open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.DictWriter(file, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)

def summarize(name):
    key = "bench_" + name
    data = read(key if (root / (key+".json")).exists() else name)
    for mode, n in sorted({(x["mode"], x["count"]) for x in data.values()}):
        trials = [data[mode+str(n)+"_"+str(i)] for i in range(3)]
        assert all(t["trial"]==i and len(t["frames"])>=20 for i,t in enumerate(trials))
        dt, submit, cpu, gpu = zip(*(f for t in trials for f in t["frames"]))
        assert min(dt)>0 and all(math.isfinite(x) for x in dt+submit+cpu+gpu)
        row = dict(series=name, mode=mode, n=n, total=trials[0]["total"], frames=len(dt),
                   fps=1000/mean(dt), submit_ms=median(submit), render_cpu_ms=median(cpu),
                   gpu_ms=median(gpu), load_ms=trials[0]["load_ms"], first_prep_ms=trials[0]["prep_ms"])
        for p in (50,95,99):
            row["p"+str(p)] = sorted(dt)[math.ceil(len(dt)*p/100)-1]
        for field in ("prep_ms","nodes","draws","primitives","static","vram"):
            row[field] = median(t[field] for t in trials)
        yield {k:round(v,5) if isinstance(v,float) else v for k,v in row.items()}

series = "A limitA finalB limitB C finalD normalA normal2B normalC normal2D probe costA costB costC costD".split()
rows = [x for name in series for x in summarize(name)]
write("performance.csv", rows)
times = read("bake")
sheets = list((root/"atlas").glob("*144*.png"))
assert len(sheets)==24 and len(times)==25
models = [root/"godot"/(name+".glb") for name in "Afitted Bfitted Cfitted Btunic Askirt Ccloak".split()]
avg = mean(p.stat().st_size for p in models)
png = sum(p.stat().st_size for p in sheets)/(24*331)
ms = sum(v for k,v in times.items() if "_144_" in k)/(24*331)
matrix = []
for bodies, suits, clips, directions in product((3,5,10),(10,100,1000),(10,50,100),(4,8,16)):
    fits = bodies*suits
    frames = clips*24
    cards = fits*directions*frames
    matrix.append(dict(bodies=bodies,suits=suits,clips=clips,directions=directions,
                       fit_tests=fits,motion_tests=fits*clips,
                       AB_full_glb_bytes=round(avg*fits),A_library_bytes=round((root/"godot/Library.glb").stat().st_size*clips/len(read("registry")["clips"])),
                       B_shared_bat_bytes=54*48*frames,VAT_if_all_panels_bytes=fits*25600*frames,
                       C_frames=cards,C_png_bytes=round(png*cards),C_RGBA_bytes=cards*144**2*4,
                       C_bake_hours=round(ms*cards/3600000,3),
                       D_one_shared_proxy_per_body_bytes=bodies*directions*frames*144**2*4,
                       D_exact_extra_bytes=cards*144**2*4))
write("production.csv",matrix)
from PIL import Image, ImageChops

# Сравнение бинарных проекций в одном ракурсе. Не заменяет оценку контактов.
def mask(image):
    diff = ImageChops.difference(image, Image.new("RGB",image.size,image.getpixel((0,0))))
    return diff.convert("L").point(lambda x: 255 if x>8 else 0)

def compare(path):
    frame = Image.open(path).convert("RGB")
    assert frame.size==(1280,320)
    masks = [mask(frame.crop((j*320,0,(j+1)*320,320))) for j in range(4)]
    values = {"frame":path.name}
    for key, i, j in [("AB",0,1),("BC",1,2),("BD",1,3)]:
        first, second = masks[i], masks[j]
        assert first.getbbox() and second.getbbox()
        values[key+"_iou"]=ImageChops.darker(first,second).histogram()[255]/ImageChops.lighter(first,second).histogram()[255]
        values[key+"_bottom"]=abs(first.getbbox()[3]-second.getbbox()[3])
    return values

pairs = [compare(p) for stem in ("anim","item") for p in sorted((root/"frames").glob(stem+"????.png"))]
assert len(pairs)==293
write("projection.csv",pairs)
for k in list(pairs[0])[1:]:
    print(k,min(x[k] for x in pairs),median(x[k] for x in pairs),max(x[k] for x in pairs))
for n,file in [(100,"crowd0000"),(1000,"grid1000"),(10000,"grid10000")]:
    m=mask(Image.open(root/"frames"/(file+".png")).convert("RGB"))
    cols=math.ceil(math.sqrt(n))
    edge=lambda i: round(i*m.width/cols)
    visible=sum(bool(m.crop((edge(i%cols),edge(i//cols),edge(i%cols+1),edge(i//cols+1))).getbbox()) for i in range(n))
    print(file,visible,n)
    assert visible==n
print(len(rows),sum(x["frames"] for x in rows),len(matrix),avg,png,ms)
for x in rows:
    if x["mode"] in ("phase","shadow","lod","crowd"):
        print(*(round(x[k],2) if isinstance(x[k],float) else x[k] for k in "series mode n fps p95 gpu_ms".split()))
