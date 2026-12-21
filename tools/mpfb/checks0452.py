"""Проверка фаз на реальных кадрах, строгие сравнения и парные замеры."""
import csv
import json
import math
import sys
from pathlib import Path
from statistics import median, mean
from PIL import Image, ImageChops, ImageStat

root=Path(sys.argv[1])
def read(name):
    return json.loads((root/(name+".json")).read_text())

images=[Image.open(root/"frames"/f"phase_{i:03d}.png").convert("RGB") for i in range(25)]
errors=[]
for i,frame in enumerate(images):
    for j in [1,2]:
        expected=images[(i+17*j)%25].crop((0,0,480,480))
        actual=frame.crop((480*j,0,480*(j+1),480))
        errors.append(max(ImageStat.Stat(ImageChops.difference(actual,expected)).mean))
assert max(errors)<.01
assert len({img.tobytes() for img in images})>20
rows=read("geometry_rows")
checks={"phase_samples":len(errors),"max_color_mae":max(errors),"mesh_pose_rows":len(rows),
        "extra_pairs":[],"extra_edges":[],"reference_stretch":[]}
for row in rows:
    for label,field in [("extra_edges",row["new_edges"][1]),("extra_pairs",row["new_pairs"][1]),
                        ("reference_stretch",row["stretch"][0][1])]:
        if field:checks[label].append([row["model"],row["pose"],row["part"],field])
checks["geometry_regression_pass"]=not (checks["extra_pairs"] or checks["extra_edges"])
(root/"checks.json").write_text(json.dumps(checks,indent=2))
print({k:v if k!="reference_stretch" else len(v) for k,v in checks.items()})
trials=read("paired")
assert len(trials)==18
with (root/"paired.csv").open("w",newline="") as stream:
    writer=csv.writer(stream)
    writer.writerow(["count","corrected","fps","p50","p95","p99","cpu_ms","gpu_ms","seconds"])
    for n in (100,500,1000):
        for state in (False,True):
            dt,cpu,gpu=zip(*(f for count,index,enabled,frames in trials if count==n and enabled==state for f in frames))
            assert len(dt)==270
            row=[n,state,1000/mean(dt),*[sorted(dt)[math.ceil(len(dt)*p/100)-1] for p in (50,95,99)],
                 median(cpu),median(gpu),sum(dt)/1000]
            print(row)
            writer.writerow(row)
