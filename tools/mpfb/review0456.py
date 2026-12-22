"""Aggregate completed ART-PIPE-004.5.6 runs, never synthesize missing trials."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageFont,ImageDraw
import json,csv,hashlib,subprocess,sys

q=Path(sys.argv[1])
ff=sys.argv[2]
t,src,out=[q/k for k in ('technical','intermediate','manual_review')]
rows=[]
resources=[]
summary={}
check={}
def read(k):return json.loads((t/(k+'.json')).read_bytes())
def dump(k,d):
    f=out/(k+'.json')
    f.write_text(json.dumps(d,ensure_ascii=False,allow_nan=False,indent=2),encoding='utf8')
    assert json.loads(f.read_bytes())==d
def save(k,data):
    f=out/(k+'.csv')
    with f.open('w',encoding='utf-8-sig',newline='') as h:
        w=csv.DictWriter(h,fieldnames=data[0].keys())
        w.writeheader()
        w.writerows(data)
    with f.open(encoding='utf-8-sig') as h:assert len(list(csv.DictReader(h)))==len(data)
def num(x):return round(float(x),6)
def metric(v,op=np.mean):return num(op(v)) if len(v) else None
def process(tag):
    ram=np.loadtxt(t/(tag+'.ram'),delimiter=',')
    for line in (t/(tag+'.jsonl')).read_text().splitlines():
        a=json.loads(line)
        n,c,vis=a['n'],a['case'],a['visible']
        v=np.fromfile(t/a['trace'],'<f8').reshape(-1,10)
        assert np.isfinite(v).all() and (v[:,0]>0).all()
        dt,cpu,gpu,tris,draw,video,event,seq,groups,lod=v.T
        clock=np.cumsum(dt)/1000
        assert abs(clock[-1]-a['seconds'])<.001
        seconds=ram[:,0]/1000-a['begin']
        active=(seconds>=0)&(seconds<=clock[-1])
        mem=ram[active,1]/2**20
        assert len(mem)
        mix=[0,0,0,0]
        if c=='C':mix=[len(range(i,n,4)) for i in range(4)]
        elif c=='E':
            mix[2]=num((lod==2).mean()*n)
            mix[3]=num((lod==3).mean()*n)
        else:mix[2 if c=='A' else 3]=vis
        ids=dict(series=tag,scenario=c,trial=a['rep'],existing=n,full_sim=0,reduced_sim=0,visible=vis,updated=vis,
                 **{'avg_lod'+str(j):z for j,z in enumerate(mix)})
        measured=(seq>0) if not (c=="G" and n==1) else np.zeros(len(seq),dtype=bool)
        row=dict(ids,warm_s=a['warm'],seconds=num(clock[-1]),frames=len(v),fps=num(len(v)/clock[-1]),
                 p50_ms=num(np.median(dt)),p95_ms=num(np.percentile(dt,95)),p99_ms=num(np.percentile(dt,99)),
                 peak_ms=num(dt.max()),script_ms=num(cpu.mean()),gpu_ms=num(gpu.mean()),calls=num(draw.mean()),
                 triangles=num(tris.mean()),events=int(measured.sum()),event_mean_ms=metric(event[measured]),
                 event_max_ms=metric(event[measured],max),event_frame_peak_ms=metric(dt[measured],max),
                 lod_ms=metric(event[measured]) if c=='E' else None,
                 single_ms=metric(event[seq%2==1]) if c=='F' else None,
                 bulk_ms=metric(event[measured&(seq%2==0)]) if c=='F' else None)
        rows.append(row)
        res=dict(ids,load_ms=a['load'],scene_ms=a['setup'],ram_start_mib=num(mem[0]),ram_end_mib=num(mem[-1]),
                 peak_mib=num(mem.max()),video_peak_mib=num(video.max()/2**20),groups_peak=int(groups.max()),
                 **a['initial'],final_buffer=a['final']['buffer'],final_groups=a['final']['groups'],
                 **{'end_'+k:a['final'][k] for k in ('tris','textures','materials','meshes','texture_bytes','array_bytes')},
                 global_lod3_mesh_bytes=sum(d[2] for d in read(tag+'parts')['maps'].values()),
                 shared_bat=1,shared_mount=1,mount_bytes=read(tag+'gpu')['bytes'])
        resources.append(res)
        if tag=='long':
            assert clock[-1]>=600 and vis==10000
            summary.update(run=row,resources=res,peak_s=num(clock[np.argmax(dt)]),minutes=[],
                           machine='Windows • i7-13700KF • 31.77 GiB usable • RTX 4090 • 621.14 • Godot 4.7.2 Compatibility • 1280×1280 • VSync off • max FPS 0',
                           method='Реальный прогон H без захвата. Рабочий набор процесса с шагом около 100 мс. Видеопамять по Godot. События входят во время скрипта.')
            for j in range(10):
                mask=(clock>j*60)&(clock<=(j+1)*60)
                mempart=ram[(seconds>=j*60)&(seconds<(j+1)*60),1]
                summary['minutes'].append(dict(minute=j+1,fps=num(1000/dt[mask].mean()),p95=num(np.percentile(dt[mask],95)),
                    ram_mib=num(mempart.mean()/2**20),video_mib=num(video[mask].mean()/2**20),groups=int(groups[mask].max())))
def get(c,n,key='fps',table=None):
    v=[x[key] for x in (rows if table is None else table) if x['series']=='series' and x['scenario']==c and x['existing']==n]
    assert len(v)==3
    return num(np.mean(v))
def mask(im):
    x=np.array(im.convert('RGB'),dtype=int)
    return np.max(abs(x-x[0,0]),axis=-1)>4
def frame(name):return Image.open(src/(name+'.png')).convert('RGB')
def diag():
    test=read('verifychecks')
    geom=read('verifygeometry')
    old=json.loads((q.parent/'lod_review/technical/stress.json').read_bytes())
    allrows=read('stress')
    assert [r for r in allrows if r[3]<3]==old
    geometry=read('stress_summary')
    switches=read('verifyswitches')
    switches['thresholds']=read('capturethresholds')
    switches['events']=[r for r in rows if r['events']]
    dump('switches',switches)
    game=(t/'game.log').read_text(encoding='utf-8-sig')
    assert 'Пройдено: 536' in game and 'Провалено: 0' in game
    assert test["total"]>=168280
    check.update(godot=test,regression_rows=len(old),strict=geometry,game=dict(total=536,passed=536,failed=0),
                 maps=read('maps'),components=geom,attempt=json.loads((q/'archive/hem240/stress_summary.json').read_bytes())[3],
                 projection=switches['projected'],measurements=len(rows),hair=[],scales=[],samples=[])
    check["comparisons"]=[]
    for level in (1,2,3):
        rejected=sum(bool(a[5] or a[7]>b[7]) for a,b in zip(allrows[level::4],allrows[::4]))
        check["comparisons"].append(dict(level=level,criterion="Есть новое растяжение или рост числа пар против LOD0",rows=len(old)//3,failed=rejected,passed=len(old)//3-rejected,skipped=0))
    check["limits"]=["Смена сектора для одного NPC не применима","Нет оценки слабых ПК и нагрузки с игровой симуляцией","Ручная оценка открыта"]
    for level in range(4):
        hair=mask(frame(f'only{level}'))
        bald=mask(frame(f'bald{level}'))
        head=frame(f'hair{level}')
        v=np.array(head)
        visible=(np.max(abs(v.astype(int)-np.array(frame(f'bald{level}'),dtype=int)),axis=-1)<2)&bald
        y,x=np.where(hair)
        box=np.s_[y.min()+25:y.min()+70,215:285]
        check['hair'].append(dict(lod=level,hair_pixels=int(hair.sum()),box_y=int(y.min()+25),sample_area=3150,
                            uncovered_scalp=int((visible&~hair)[box].sum()),skin_front=int(visible[box].sum())))
        for h in heights:
            m=mask(frame(f'scale{level}_{h}'))
            y=np.where(m)[0]
            check['scales'].append([level,h,int(np.ptp(y)+1) if len(y) else 0,int(m.sum())])
    for name,n in [('profiles',3),('outfits',5),('equipment',8),('individuality',8),('defect',3),('fold',3)]:
        a,b=[mask(frame(name+str(i))) for i in [2,3]]
        for j,(x,y) in enumerate(zip(np.hsplit(a,n),np.hsplit(b,n))):
            check['samples'].append(dict(view=name,id=j,iou=num((x&y).sum()/(x|y).sum()),area_ratio=num(y.sum()/x.sum())))
    check['scale_columns']=['LOD','nominal_height_px','raster_height_px','foreground_pixels']
    check['strict_scope']='Строгое сравнение с LOD0 по строкам и длинам. Шнур учтён в диагностике, скрыт на LOD3.'
    check['unchanged_maps']=sum(hashlib.sha256((t/(k+'3.lod')).read_bytes()).hexdigest()==v[-1] for k,v in check['maps']['stats'].items())
    check['same_counts']=all(abs(r['triangles']-s['tris'])<.01 for r,s in zip(rows,resources) if r['scenario'] in 'ABCD')
    check['budget']={}
    for model,parts in geom['models'].items():
        check['budget'][model]=[sum(p[i] for p in parts.values()) for i in range(4)]
    dump('checks',check)
    print('Checks',test['total'],len(test['failures']),check['same_counts'],check['hair'],min(z['iou'] for z in check['samples']))
heights=[256,128,64,32,24,16,8,4]
counts=[1,10,100,500,1000,2000,5000,10000]
names='lod3_geometry lod3_profiles lod3_outfits lod3_equipment lod3_game_scale lod3_thresholds lod3_individuality lod3_geometry_regressions lod3_performance lod3_memory lod3_crowd architecture_summary lod3_motion lod3_switching lod3_equipment_switch lod3_visibility lod3_stress'.split()
def path(i):return out/(f'{i:02}_'+names[i-1]+('.png' if i<=12 else '.mp4'))


bg='#11233b'
blue='#a6ccfd'
mint='#80efcf'
white='#f4f8ff'
def text(im,x,y,s,size=28,c=white,b=False,center=False):
    f=ImageFont.truetype('C:/Windows/Fonts/arial'+('bd' if b else '')+'.ttf',size)
    draw=ImageDraw.Draw(im)
    s=str(s)
    length=draw.textlength(s,font=f)
    if center:x-=length/2
    assert x>=0 and x+length<im.width,(x,s)
    draw.text((int(x),y),s,font=f,fill=c)
def sheet(i,title,caption):
    im=Image.new('RGB',(1920,1200),bg)
    text(im,50,30,f'{i:02}   /   '+title,48,mint,True)
    text(im,52,105,caption,28)
    text(im,52,1142,'LIVING WORLD     /     ART-PIPE-004.5.6      •      Прототип    /    Godot Compatibility    /    RTX 4090    •    Изолированная графическая сцена',23,blue)
    return im
def place(im,pic,x,y,w,h,near=False):
    factor=min(w/pic.width,h/pic.height)
    p=pic.resize((int(pic.width*factor),int(pic.height*factor)),Image.Resampling.NEAREST if near else Image.Resampling.LANCZOS)
    im.paste(p,(int(x+(w-p.width)/2),int(y+(h-p.height)/2)))
def trim(pic,pad=12):
    l,t0,r,b=Image.fromarray(mask(pic)).getbbox()
    return pic.crop((max(0,l-pad),max(0,t0-pad),min(pic.width,r+pad),min(pic.height,b+pad)))
def table(im,head,body,cols,step=84):
    for j,row in enumerate([head]+body):
        y=177+j*step
        ImageDraw.Draw(im).rectangle((42,y,1875,y+step-4),fill='#24415d' if j%2==0 else '#1c334d')
        for k,s in enumerate(row):
            s=f'{s:.2f}' if isinstance(s,float) else str(s)
            font=28
            while ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',font).getlength(s)>cols[k+1]-cols[k]-10:font-=1
            assert font>=19,(s,font)
            text(im,cols[k],y+(step-font)//2-4,s,font,blue if j==0 else (mint if k==0 else white),j==0)
def rowpic(im,label,name,level,y,h):
    pic=frame(name+str(level))
    p=pic.crop((0,int(pic.height*.18),pic.width,int(pic.height*.82)))
    place(im,p,185,y,1660,h)
    text(im,42,y+h//2-20,label,31,mint,True)
def charts():
    im=sheet(1,'Геометрия четырёх уровней','Профиль B в жилете без предметов. Размеры увеличены для диагностики. В LOD3 шнур скрыт.')
    model=check['components']['models']['Bfitted']
    for i in range(4):
        x=55+460*i
        pic=frame('profiles'+str(i))
        w=pic.width//3
        text(im,x+215,170,f'LOD{i}   •   {check["budget"]["Bfitted"][i]:,} тр.'.replace(',',' '),29,mint,True,True)
        place(im,pic.crop((w,180,2*w,700)),x,225,430,535)
        for j,(k,title) in enumerate([('Fixed','Тело'),('Hair','Волосы'),('Leather','Обувь'),('Vest','Жилет'),('Wrap','Повязка'),('Cord','Шнур')]):
            text(im,x+26,780+j*43,title,26,blue)
            text(im,x+290,780+j*43,model[k][i],26)
    text(im,52,1060,'Глаза и детали лица входят в итог. Разбивка всех моделей и предметов приведена в checks.json.',26)
    im.save(path(1))
    for i,name,title,desc,levels in [
        (2,'profiles','Телосложения A, B и C','Одинаковый костюм, фронтальный ракурс. Слева направо — A, B, C.',range(4)),
        (3,'outfits','Пять типов одежды','Слева направо — повязка, жилет, туника, юбка и плащ. На LOD3 видны пробои ткани и потеря формы обуви.',[2,3]),
        (4,'equipment','Независимые предметы','Пустые руки   /   меч   /   щит   /   топор и щит   /   посох   /   молоток и шар   /   дубинка   /   копьё',[2,3]),
        (7,'individuality','Вариативность персонажей','Сравните цвета, силуэт, головной убор и принадлежность предметов. Художественные хваты остаются открытыми.',[0,2,3])]:
        im=sheet(i,title,desc)
        h=920//len(levels)
        for j,lv in enumerate(levels):rowpic(im,f'LOD{lv}',name,lv,166+h*j,h-10)
        im.save(path(i))
    im=sheet(5,'Масштаб на экране','Номиналы камеры. Сверху — исходные пиксели. Внизу — увеличение ×6. При 4 px у всех уровней остался один пиксель.')
    canvas=Image.new('RGB',(1920,1660),bg)
    canvas.paste(im.crop((0,0,1920,145)))
    canvas.paste(im.crop((0,1130,1920,1200)),(0,1590))
    im=canvas
    pos=[282,557,793,983,1160,1340,1520,1700]
    for x,h in zip(pos,heights):text(im,x,152,f'{h} px',26,mint,True,True)
    for i in range(4):
        y=246+266*i
        text(im,38,y+55,'LOD'+str(i),28,white,True)
        for x,h in zip(pos,heights):
            p=trim(frame(f'scale{i}_{h}'),2)
            im.paste(p,(x-p.width//2,y+80-p.height//2))
    for j,h in enumerate(heights[3:]):
        x=65+366*j
        text(im,x+160,1300,f'{h} px  •  LOD2 / LOD3',23,blue,True,True)
        for i in [2,3]:
            p=trim(frame(f'scale{i}_{h}'),1)
            p=p.resize((p.width*6,p.height*6),0)
            im.paste(p,(x+80+(i-2)*160-p.width//2,1450-p.height//2))
    im.save(path(5))
    im=sheet(6,'Гистерезис и быстрые переходы','Вход в LOD3 ниже 24 px. Возврат в LOD2 от 32 px. Точки показывают реальные переключения в ролике 14.')
    d=ImageDraw.Draw(im)
    trace=read('capturethresholds')
    colors=['#ffcda0','#98aeff','#80efcf','#ffd36c']
    for h in [4,16,24,32,40,48,64]:
        y=870-h*10
        d.line((140,y,1850,y),fill=blue if h in (24,32) else '#38526d',width=2)
        text(im,48,y-15,h,24)
    for j,(i,h,l) in enumerate(trace):
        x=150+j*11.8
        y=870-min(64,h)*10
        if j:d.line((px,py,x,y),fill=colors[l],width=5)
        if j and trace[j-1][2]!=l:d.ellipse((x-9,y-9,x+9,y+9),fill=colors[l])
        px,py=x,y
    for i in range(4):text(im,140+i*425,910,'LOD'+str(i),32,colors[i],True)
    text(im,55,1000,'Кадры 0–35 — отдаление, 36–71 — колебания 23–29 px, 72–107 — приближение, далее прямые переходы.',27)
    text(im,55,1055,'Верх графика ограничен 64 px. Исходные значения до 256 px сохранены в switches.json.',25,blue)
    im.save(path(6))
    im=sheet(8,'Пересечения и просвет в волосах','Вверху — B в жилете, короткая причёска и её отдельная геометрия. Внизу — A, плащ в walk_6, туника и юбка.')
    for i in range(4):
        x=60+i*455
        text(im,x+212,157,f'LOD{i}',29,mint,True,True)
        for j,name in enumerate(['hair','only']):place(im,frame(name+str(i)).crop((125,155,375,405)),x+215*j,205,214,220)
        for j,name in enumerate(['defect','fold']):
            p=frame(name+str(i))
            place(im,p.crop((0,160,p.width,860)),x,440+206*j,430,196)
        s=check['strict'][i]
        text(im,x,877,f"Рост пар к LOD0: {s['increased_count']}",25)
        text(im,x,929,f"Новые растяжения: {s['new_stretch']}",25)
    text(im,56,1006,'Верхний ряд поз — кадр 6. Нижний — кадр 16. Рост числа пересечений не определяет видимость дефекта.',26,blue)
    text(im,56,1058,'Строгий анализ LOD3 включает контрольную сетку шнура, скрытую при отрисовке.',26)
    im.save(path(8))


    im=sheet(9,'Производительность по числу видимых NPC','Среднее трёх коротких запусков, 1280 × 1280. Смешанный режим содержит четыре уровня в равных долях при кратности четырём.')
    table(im,['NPC','LOD2, FPS','LOD3, FPS','Смесь, FPS','LOD3 P95, мс','P99, мс','GPU, мс'],
        [[n,get('A',n),get('B',n),get('C',n),get('B',n,'p95_ms'),get('B',n,'p99_ms'),get('B',n,'gpu_ms')] for n in counts],
        [65,280,540,799,1070,1370,1610,1880],86)
    long=summary['run']
    text(im,56,995,f"10 000 NPC • тест H, 600 с без захвата    /    {long['fps']:.2f} FPS    /    P95 {long['p95_ms']:.3f} мс    /    максимум {long['peak_ms']:.3f} мс",28,mint)
    text(im,56,1057,'Плато около 120 FPS в оконном режиме не определяет предел GPU.',27)
    im.save(path(9))
    im=sheet(10,'Память и ресурсы','Длительный H без записи изображений. Рабочий набор процесса и счётчик Godot по минутам, МиБ.')
    table(im,['Минута','RAM','Видео Godot','Группы','FPS','P95, мс'],
          [[x[k] for k in ('minute','ram_mib','video_mib','groups','fps','p95')] for x in summary['minutes']],
          [64,329,639,994,1274,1550,1870],70)
    z=summary['resources']
    text(im,55,973,f"На старте • {z['meshes']} сеток, {z['materials']} материалов, {z['textures']} текстуры    /    буферы {z['buffer']/2**20:.2f} МиБ    /    текстуры {z['texture_bytes']/2**20:.2f} МиБ",27)
    text(im,55,1034,f"Общая загрузка {z['load_ms']} мс    /    создание групп {z['scene_ms']:.1f} мс    /    видеопамять Godot не включает все расходы драйвера",25,blue)
    im.save(path(10))
    im=sheet(11,'10 000 видимых NPC','Отдельный прогон H с захватом. Слева — весь кадр. Справа — фрагмент 180 × 180 пикселей с увеличением в 5 раз.')
    p=frame('17_000')
    place(im,p,50,175,900,900)
    place(im,p.crop((550,550,730,730)),970,175,900,900,True)
    im.save(path(11))
    im=sheet(12,'Выбор направления','Лабораторные результаты и инженерная оценка. Итоговое решение принимает пользователь.')
    table(im,['Вариант','Сильная сторона','Ограничение','Статус'],[
        ['Скелет','Точность контроля','Цена CPU для толпы','Эталон'],
        ['BAT до LOD2','Сохраняет детали','Дорогая дальняя сетка','Контроль A'],
        ['BAT до LOD3','Общие клипы и предметы','Деградация силуэта','Кандидат вдали'],
        ['Спрайты','Мало геометрии','Рост числа вариантов','Резерв'],
        ['Гибрид','Выбор пути по масштабу','Два конвейера и переход','Прогноз']],
        [65,448,978,1500,1875],101)
    text(im,53,850,f"10 000 видимых NPC    /    LOD2 {get('A',10000):.1f} FPS    /    LOD3 {get('B',10000):.1f} FPS    /    смешанный режим {get('C',10000):.1f} FPS",30,mint)
    text(im,53,937,'Открыты посадка ткани, просвет в волосах, естественность хватов и стоимость массовых изменений.',27)
    text(im,53,1015,'Совместная нагрузка с симуляцией и минимальная конфигурация не проверены.',27)
    im.save(path(12))

def media():
    manifest={}
    trace=read('capturethresholds')
    times=np.array(read('capturetimes'))
    assert np.all(np.diff(times[:,0])>0)
    for i in range(13,18):
        w,h=(1280,1280) if i==17 else (1280,720)
        count=round(24*times[-1,0]) if i==17 else 144
        cmd=[ff,'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h+60}','-framerate','24',
             '-i','-','-c:v','libx264','-preset','veryfast','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart',str(path(i))]
        with subprocess.Popen(cmd,stdin=subprocess.PIPE) as proc:
            for j in range(count):
                k=j
                if i==17:
                    k=int(np.abs(times[:,0]-j/24).argmin())
                    caption=f'10 000 NPC    /    запись H    /    {times[k,0]:.2f} с    /    кадр {times[k,1]:.2f} мс    /    реальное время'
                else:
                    caption={13:'LOD3   •   36 персонажей',14:f'Высота {trace[j][1]:.1f} px   •   LOD{trace[j][2]}',
                             15:'Экипировка   •   LOD'+str([0,3,3,3,2,0][j//24]),16:'LOD3   •   сектор '+('А' if j//36%2==0 else 'Б')}[i]
                    caption+='    /    покадровая демонстрация, 24 кадра/с'
                pic=frame(f'{i}_{k:03}')
                assert pic.size==(w,h)
                im=Image.new('RGB',(w,h+60),bg)
                im.paste(pic,(0,60))
                text(im,26,13,caption,25,mint,True)
                proc.stdin.write(im.tobytes())
            proc.stdin.close()
            assert proc.wait()==0
        data=subprocess.check_output([ff,'-v','error','-xerror','-i',str(path(i)),'-f','framemd5','-'],text=True)
        hashes=[s.split(',')[-1] for s in data.splitlines() if not s.startswith('#')]
        assert len(hashes)==count and len(set(hashes))>1
        manifest[path(i).name]=dict(fps=24,frames=count,unique=len(set(hashes)),size=[w,h+60],
            method='Кадры отдельного прогона H по реальным меткам времени, накладные расходы захвата' if i==17 else 'Покадровая запись, не измеряет плавность')
    for i in range(1,13):
        with Image.open(path(i)) as im:
            im.load()
            assert im.getbbox()
            manifest[path(i).name]=list(im.size)
    for file in ['summary.csv','resources.csv','checks.json','stress_summary.json','switches.json']:
        manifest[file]=(out/file).stat().st_size
    dump('media',dict(files=manifest,source_seconds=times[:,0].tolist(),
         sha256={k:hashlib.sha256((out/k).read_bytes()).hexdigest() for k in manifest}))
    paths=sorted(out.iterdir())
    assert len(paths)==23 and {p.name for p in paths}==set(manifest)|{'media.json'}
    (t/'review_paths.txt').write_text('\n'.join(str(p.resolve(strict=True)) for p in paths)+'\n',encoding='utf8')

if __name__=='__main__':
    process('series')
    process('long')
    assert len(rows)==193
    summary['noswap']=[{k:v for k,v in x.items() if k!='frames'} for x in read('reservetrials')]
    save('summary',rows)
    save('resources',resources)
    dump('stress_summary',summary)
    diag()
    charts()
    media()

