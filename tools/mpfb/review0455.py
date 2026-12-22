"""Aggregate completed GPU trials. Usage: python review0455.py <performance_review> <ffmpeg>"""
import csv
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

root = Path(sys.argv[1])
tech, src, dest = (root / x for x in ('technical', 'intermediate', 'manual_review'))
lod = root.parent / 'lod_review'
ff = sys.argv[2]
runs = []
profiles = []
resources = []
stress = {}
stages = ['baselong', 'beforesweep', 'fastlong', 'aftersweep', 'stress']


def read(name):
    return json.loads((tech / (name + '.json')).read_text(encoding='utf-8-sig'))


def dump(name, data):
    p = dest / (name + '.json')
    p.write_text(json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False), encoding='utf8')
    assert json.loads(p.read_bytes()) == data


def write_csv(name, rows):
    p = dest / (name + '.csv')
    with p.open('w', encoding='utf-8-sig', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=rows[0])
        writer.writeheader()
        writer.writerows(rows)
    with p.open(encoding='utf-8-sig') as f:
        assert len(list(csv.DictReader(f))) == len(rows)


def rnd(x):
    return round(float(x), 6)


def process(tag):
    ram = np.loadtxt(tech / (tag+'.ram'), delimiter=',')
    for line in (tech / (tag+'.jsonl')).open():
        d = json.loads(line)
        ids = dict(stage=tag, case=d['case'], n=d['n'], visible=d['visible'], updated=d['visible'],
                   simulation=0, width=d['resolution'], height=d['height'], trial=d['trial'])
        a = np.array(d['frames'])
        b = np.array(d['breakdown'])
        dt, cpu, gpu, script, detect, update, changes, calls, prim = a.T
        active = changes > 0
        cost = detect + update
        event = cost[active]
        timeline = dt.cumsum()/1000
        ms = timeline[-1]
        assert ms+.001 >= d['duration'] and (ids['width'], ids['height']) in [(1280,1280),(1920,1080)]
        p = np.percentile(dt, [50,95,99,100])
        row = dict(ids, warm_s=d['warm'], elapsed_s=rnd(ms), frames=len(dt), fps=rnd(len(dt)/ms),
                   p50_ms=rnd(p[0]), p95_ms=rnd(p[1]), p99_ms=rnd(p[2]), max_ms=rnd(p[3]),
                   cpu_view_ms=rnd(cpu.mean()), gpu_view_ms=rnd(gpu.mean()), script_ms=rnd((script+cost).mean()),
                   calls=rnd(calls.mean()), primitives=rnd(prim.mean()), triangles_initial=d['tris'],
                   setup_ms=d['prep'], events=len(event), event_max_ms=rnd(event.max(initial=0)),
                   event_frame_max_ms=rnd(dt[active].max(initial=0)), commit_frames=int(active.any()))
        runs.append(row)
        before = tag in stages[:2]
        detail = dict(ids, render_script_ms=rnd(script.mean()), body_tick_ms=None if before else rnd(b[:,0].mean()),
                      equipment_tick_ms=None if before else rnd(b[:,1].mean()), operations='full' if before else 'replace' if tag=='bulk' else 'partial')
        for k,v in [('event',cost),('select', detect),('groups',update),('writes', b[:,3]),('flush',b[:,2]),('changed',changes)]:
            detail[k+('_ms' if k not in ('writes','changed') else '')] = (
                rnd(v[active].mean()) if active.any() and not (before and k in ('flush','writes')) else None)
        profiles.append(detail)
        mem = ram[(ram[:,0]>=1000*d['begin']) & (ram[:,0]<=1000*d['end']), 1]/2**20
        assert len(mem)
        res = dict(ids, **{k:d[k] for k in ('groups','materials','meshes','textures','array_bytes','texture_bytes','buffer','state')},
                   godot_video_bytes=d['vram'], ram_start_mib=rnd(mem[0]), ram_end_mib=rnd(mem[-1]),
                   ram_peak_mib=rnd(mem.max()), ram_delta_mib=rnd(mem[-1]-mem[0]),
                   process_peak_mib=rnd(ram[:,2].max()/2**20))
        resources.append(res)
        if tag=='stress':
            stress.update(run=row, resources=res, profile=detail, intervals=[])
            for j in range(10):
                take = (timeline>60*j)&(timeline<=60*(j+1))
                subset = dt[take]
                since = ram[:,0]/1000-d['begin']
                block = ram[(since>=60*j)&(since<60*(j+1)),1]/2**20
                stress['intervals'].append(dict(minute=j+1, fps=rnd(1000/subset.mean()),
                    p95_ms=rnd(np.percentile(subset,95)), max_ms=rnd(subset.max()), ram_mib=rnd(block.mean())))
            stress['capture'] = read('stresscapture')
            telemetry = np.array(d['memory_samples'])
            stress['memory'] = {'columns':['elapsed_s','godot_video_bytes','static_bytes','groups'],
                                'samples':d['memory_samples'], 'peak_video_bytes':int(telemetry[:,1].max())}
            stress['no_swap'] = [{k:v for k,v in trial.items() if k!='frames'} for trial in read('reservetrials')]
            stress['shared_load'] = [{k:read(stage+'catalog')[k] for k in ['cpu','init_ms','lod_ms']} | {'stage':stage} for stage in stages]
            stress['peak_frame_elapsed_s'] = rnd(timeline[dt.argmax()])
            stress['method'] = 'Elapsed seconds, frame ms and index. Includes readback at 30–35s. RAM includes frame arrays, cached captures and engine.'
            stress['machine'] = 'Windows, i7-13700KF, RTX 4090, NVIDIA 621.14, Godot 4.7.2 Compatibility GL 3.3, max-fps 0, VSync off'
            stress['long_trials'] = [x for x in runs if x['stage'].endswith('long')]
            stress['mount_table'] = read('fastlonggpu')
            stress['microbench_ms_9x1000'] = read('baselongprofile')


def get(data, stage, key, case='D', n=1000, width=1280):
    return float(np.mean([r[key] for r in data if (r['stage'], r['case'], r['n'], r['width']) == (stage,case,n,width)]))


def validate():
    base = read('tests')
    tests = read('verifytests')
    previous = json.loads((lod/'technical/catalog.json').read_bytes())
    hashes = []
    with (lod/'technical/inventory.csv').open(encoding='utf-8-sig') as f:
        for record in csv.DictReader(f):
            file = lod/record['Current']
            if file.suffix == '.lod' and file.parent == lod/'technical':
                hashes.append(hashlib.sha256(file.read_bytes()).hexdigest().upper()==record['SHA256'])
    diff = []
    for j in range(24):
        x,y = [np.array(Image.open(src/f'{k}{j:02}.png').convert('RGB'), dtype=np.int16) for k in ('old','new')]
        delta = np.abs(x-y).max(axis=2)
        diff.append([j,int((delta>0).sum()),int((delta>5).sum()),int(delta.max())])
    reg = dict(inherited=base, cumulative=tests, added=tests['total']-base['total'],
               geometry_hashes=len(hashes), matched=sum(hashes), pixel_diff_frame_changed_over5_max=diff,
               same_lod_tables=all(read(k+'catalog')['lookup']==previous['lookup'] for k in stages+['verify']),
               retained_failures={'LOD1_cases':48,'LOD2_cases':33,'A_tunic_pairs':2})
    reg['no_swap_unconfirmed'] = [t for t in stress['no_swap'] if not t['changed']]
    reg['timing_records'] = len(runs)
    reg['clock_diagnostic'] = {'previous_failures':len(read('probetests')['failures']) if (tech/'probetests.json').exists() else None,
                               'case':'4407 read back as 4404', 'fix':'uniform base per side plus small clip offset'}
    reg['image_comparison'] = {'pairs':len(diff),'changed_pixels':sum(row[1] for row in diff),'max_delta':max(row[3] for row in diff)}
    reg['scope'] = 'Shared pre-existing LOD maps and fixed inputs. No new triangle collision audit.'
    reg['media_check'] = 'see media.json for decoded frame counts and hashes'
    reg['paired_trials'] = all(sum((x['case'],x['n'],x['width'],x['stage'])==(r['case'],r['n'],r['width'],s)
        for x in runs)==3 for s in ('beforesweep','aftersweep') for r in runs if r['stage']=='beforesweep')
    reg['initial_triangle_mismatches'] = [k for k in range(141) if [r for r in runs if r['stage']=='beforesweep'][k]['triangles_initial']
                                    != [r for r in runs if r['stage']=='aftersweep'][k]['triangles_initial']]
    reg['bulk_separate'] = read('bulktests')
    dump('checks',reg)
    print('Checks', reg['added'],len(tests['failures']), len(hashes),sum(hashes),reg['same_lod_tables'],max(diff,key=lambda x:x[2]))


pictures = 'baseline_comparison cpu_breakdown gpu_breakdown equipment_performance instance_updates lod_switching scalability frame_times memory visibility crowd visual_regression'.split()
movies = 'crowd_motion mass_updates lod_switching visibility stress_test'.split()
titles = ['Смешанные LOD  •  1 000 NPC','Стоимость работы CPU','Геометрия и время GPU','Крепления предметов',
          'Изменение состояния','Переключения LOD','Масштабирование','Время кадра','Память процесса и видео','Две области видимости',
          '10 000 NPC одновременно','До и после оптимизации']
white, mint, blue, bg = '#eff5ff','#74edcb','#9bcaff','#102035'


def label(im, x, y, msg, size=28, color=white, bold=False):
    f = ImageFont.truetype('C:/Windows/Fonts/arial'+('bd' if bold else '')+'.ttf', size)
    draw = ImageDraw.Draw(im)
    assert x+draw.textlength(msg,font=f)<im.width, msg
    draw.text((x,y),msg,font=f,fill=color)


def sheet(i, sub):
    im = Image.new('RGB',(1800,1080),bg)
    label(im,60,37,f'{i:02}   /   '+titles[i-1],46,mint,True)
    label(im,60,110,sub,29)
    label(im,60,1010,'LIVING WORLD     /     ART-PIPE-004.5.5      •      Godot Compatibility     /     RTX 4090     •     Изолированная сцена без симуляции',23,blue)
    return im


def table(i, sub, heads, rows, note):
    im = sheet(i,sub)
    w = 1220//(len(heads)-1)
    h = min(95,740//(len(rows)+1))
    for j,row in enumerate([heads]+rows):
        y = 185+j*h
        ImageDraw.Draw(im).rectangle((50,y,1740,y+h-4),fill='#243d59' if j%2==0 else '#1b324b')
        for k,v in enumerate(row):
            s = f'{v:.3f}' if isinstance(v,float) else str(v)
            label(im,75 if not k else 520+(k-1)*w,y+(h-32)//2,s,27 if len(s)<25 else 24,
                  blue if not j else mint if not k else white,j==0)
    label(im,60,933,note,25)
    im.save(dest/f'{i:02}_{pictures[i-1]}.png')


def charts():
    pair = ['beforesweep','aftersweep']
    long = ['baselong','fastlong']
    counts = [1,10,100,500,1000,2000,5000,10000]
    def vals(keys,case='D',n=1000,stages=pair,data=runs):
        return [get(data,s,k,case,n) for s in stages for k in keys]
    two = ['Метрика','До','После']
    table(1,'Три серии по 120 с после 20 с прогрева  •  1280 × 1280  •  среднее по сериям',two,
          [[name,*vals([key],stages=long)] for name,key in [('FPS','fps'),('P50, мс','p50_ms'),('P95, мс','p95_ms'),
          ('P99, мс','p99_ms'),('Максимум серии, мс','max_ms'),('Скрипт, мс','script_ms'),('GPU, мс','gpu_view_ms'),('Вызовы отрисовки','calls')]],
          'Время CPU и GPU частично перекрывается. Максимум по каждому прогону приведён в summary.csv.')
    table(2,'Исходный алгоритм  •  1 000 NPC  •  отдельные измерения, включая цикл GDScript',
          ['Операция','Мин, мс','Медиана, мс','Макс, мс'],[[k,*map(rnd,np.percentile(v,[0,50,100]))]
          for k,v in read('baselongprofile').items()],'Вложенные операции нельзя складывать. buffers измеряет чтение и запись через API, без отдельного таймера шины.')
    table(3,'1 000 NPC  •  три коротких прогона  •  геометрия на старте сценария',
          ['Сценарий','Млн треуг.','GPU до, мс','GPU после, мс','Вызовы после'],
          [[name,get(runs,pair[1],'triangles_initial',c)/1e6,*vals(['gpu_view_ms'],c),get(runs,pair[1],'calls',c)]
          for c,name in zip('ABCDEFG',['LOD0','LOD1','LOD2','Смешанные','Без предметов','Профиль B','С экипировкой'])],
          'GPU измерен для всего видового окна. Отдельные шейдеры не хронометрировались.')
    table(4,'1 000 NPC  •  стоимость скрипта за кадр, мс  •  CPU считал матрицу для каждого предмета',
          ['Сценарий','Всё до','Всё после','Тело после','Предметы после'],
          [[c,*vals(['render_script_ms'],c,data=profiles),*vals(['body_tick_ms','equipment_tick_ms'],c,stages=pair[1:],data=profiles)] for c in 'ABCDEFG'],
          'После оптимизации CPU передаёт время. Вершинный шейдер выбирает матрицу по клипу и фазе. Хваты художественно не оценивались.')
    table(5,'1 000 NPC  •  цена события в мс  •  второй вариант применяется только для полной замены и смены сектора',
          ['Изменено','До','Точечно','Пакетом','Запись¹'],
          [[name,*vals(['event_ms'],c,data=profiles),get(profiles,'bulk','event_ms',c) if c in ['I100','L'] else '—',get(profiles,'bulk' if c in ['I100','L'] else pair[1],'flush_ms',c)]
          for c,name in zip(['H','I10','I50','I100','M','L'],['Один NPC','10 %','50 %','100 %','10 % + LOD','Смена сектора'])],
          '¹ Время записи последнего варианта входит в событие. При росте ёмкости обновляется весь затронутый буфер.')
    table(6,'Среднее на событие и худший кадр с изменением  •  мс',
          ['Сценарий','До','После','Пик до','Пик после'],
          [[name,*vals(['event_ms'],c,n,data=profiles),*[max(r['event_frame_max_ms'] for r in runs if r['stage']==s and r['case']==c) for s in pair]]
          for c,name,n in [('J','Все 1 000 NPC',1000),('K','Зум и гистерезис • 9 NPC',9),('M','LOD + изменения • 1 000',1000)]],
          'Все изменения переданы за один кадр. Пик включает и другую работу кадра. Задержка физического вывода не измерялась.')
    table(7,'FPS  •  1280 × 1280  •  короткие серии, среднее трёх запусков',
          ['Видимых NPC','Смесь до','Смесь после','LOD0 после','LOD1 после','LOD2 после'],
          [[n,*vals(['fps'],'D',n),*[get(runs,pair[1],'fps',c,n) for c in 'ABC']] for n in counts],
          'Зафиксированная скорость зависит от режима вывода. Длительная смешанная нагрузка M приведена отдельно.')
    table(8,'Смешанные LOD после оптимизации  •  мс  •  средние перцентили серий и худший кадр',
          ['Видимых NPC','P50','P95','P99','Максимум'],
          [[n,*vals(['p50_ms','p95_ms','p99_ms'],'D',n,pair[1:]),max(r['max_ms'] for r in runs if r['stage']==pair[1] and r['n']==n and r['case']=='D' and r['width']==1280)] for n in counts],
          'Короткие серии чувствительны к единичным скачкам. Для стабильных 60 FPS ориентир P95 ≤ 16,67 мс.')
    table(9,'Стресс M  •  10 000 NPC  •  средний рабочий набор по минутам',
          ['Минута','RAM, МиБ','FPS','P95, мс','Макс, мс'],
          [[r[k] for k in ('minute','ram_mib','fps','p95_ms','max_ms')] for r in stress['intervals']],
          f"Видеопамять по Godot в конце {stress['resources']['godot_video_bytes']/2**20:.1f} МиБ. RAM включает кадры захвата с 30-й секунды и накопление протокола.")
    table(10,'L  •  1 000 существующих NPC  •  первая оптимизация  •  пакетная смена сектора показана на листе 05',two,
          [[name,*vals([k],'L',data=data)] for name,k,data in [('Отрисовано','visible',runs),('Активные фазы','updated',runs),
          ('FPS','fps',runs),('P95, мс','p95_ms',runs),('Смена сектора, мс','event_ms',profiles),('Скрипт, мс','script_ms',runs),('GPU, мс','gpu_view_ms',runs)]],
          'Вне кадра сохраняются состояние и смещение времени. Возвращение восстанавливает текущую фазу без переигрывания пропущенных кадров.')
    im = sheet(11,'Комбинированная нагрузка  •  один кадр реального испытания  •  справа увеличенный фрагмент')
    shot = Image.open(src/'stress0.png').convert('RGB')
    im.paste(shot.resize((790,790)),(65,180))
    im.paste(shot.crop((520,520,760,760)).resize((790,790),Image.Resampling.NEAREST),(925,180))
    im.save(dest/'11_crowd.png')
    im = sheet(12,'Один и тот же кадр  •  сверху исходный вариант, снизу оптимизированный  •  три LOD, разные фазы и предметы')
    for j,k in enumerate(['old','new']):
        im.paste(Image.open(src/f'{k}09.png').convert('RGB'),(100,166+j*410))
    im.save(dest/'12_visual_regression.png')


def film(index):
    path = dest/f'{index}_{movies[index-13]}.mp4'
    frames = 120
    rate = 24
    if index==17:
        times = np.array(stress['capture'])
        assert len(times)>1 and np.all(np.diff(times[:,0])>0)
        frames = int((times[-1,0]-times[0,0])*rate)+1
    w,h = (1280,1280) if index==17 else (1280,720)
    cmd = [ff,'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h+60}',
           '-framerate',str(rate),'-i','-','-c:v','libx264','-preset','veryfast','-crf','16',
           '-pix_fmt','yuv420p','-movflags','+faststart',str(path)]
    with subprocess.Popen(cmd,stdin=subprocess.PIPE) as proc:
        for i in range(frames):
            if index==17:
                which = int(np.searchsorted(times[:,0],times[0,0]+i/rate,side='right'))-1
                when,dt,_ = times[which]
                file = src/f'stress{which}.png'
                title = f'M   /   10 000 NPC    •    {when:.2f} с    •    кадр {dt:.1f} мс    •    {1000/dt:.1f} FPS    •    реальное время'
            else:
                file = src/f'{index}_{i:03}.png'
                what = {13:'Смешанные LOD и фазы',14:['Начальное состояние','Один NPC','10 % с округлением','50 % с округлением','100 %'][i//24],
                        15:'Приближение и отдаление',16:'Сектор '+('А' if (i//24)%2==0 else 'Б')}[index]
                title = f'{index}    /    {what}    •    покадровая демонстрация, 24 кадра/с'
            im = Image.open(file).convert('RGB')
            assert im.size==(w,h), (file, im.size)
            panel = Image.new('RGB',(w,h+60),bg)
            panel.paste(im,(0,60))
            label(panel,24,12,title,26,mint,True)
            proc.stdin.write(panel.tobytes())
        proc.stdin.close()
        assert proc.wait()==0
    return frames


def media():
    manifest = {}
    for j in range(13,18):
        target = film(j)
        name = f'{j}_{movies[j-13]}.mp4'
        decoded = subprocess.check_output([ff,'-v','error','-xerror','-i',str(dest/name),'-f','framemd5','-'],text=True)
        hashes = [l.split(',')[-1] for l in decoded.splitlines() if not l.startswith('#')]
        assert len(hashes)==target and len(set(hashes))>1
        manifest[name] = dict(frames=target, unique=len(set(hashes)),fps=24,seconds=target/24)
    for i,k in enumerate(pictures,1):
        p = dest/f'{i:02}_{k}.png'
        with Image.open(p) as im:
            im.load()
            assert im.size==(1800,1080) and im.getbbox()
            manifest[p.name] = list(im.size)
    for n in ('summary.csv','profiling.csv','stress_summary.json','resources.csv','checks.json'):
        manifest[n] = (dest/n).stat().st_size
    dump('media',dict(files=manifest,sha256={n:hashlib.sha256((dest/n).read_bytes()).hexdigest() for n in manifest}))
    paths = sorted(dest.iterdir())
    assert len(paths)==23 and set(p.name for p in paths)==set(manifest)|{'media.json'}
    (tech/'review_paths.txt').write_text('\n'.join(str(p.resolve()) for p in paths)+'\n',encoding='utf8')


if __name__ == '__main__':
    for stage in stages:
        process(stage)
    process('bulk')
    assert len(runs)==295
    write_csv('summary',runs)
    write_csv('resources',resources)
    for row in profiles:
        for key, times in stress['microbench_ms_9x1000'].items():
            row['probe_1000_'+key+'_median_ms'] = rnd(np.median(times)) if row['stage']=='baselong' and row['trial']==0 else None
    write_csv('profiling',profiles)
    dump('stress_summary',stress)
    validate()
    charts()
    media()

