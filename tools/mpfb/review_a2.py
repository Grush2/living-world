from anatomy_a2 import *
from PIL import Image,ImageDraw,ImageFont
import csv,subprocess,cv2,functools
src=out/'intermediate'
keys=['old','v3','A','B','C']
titles=['Исходная','Этап A · v3','A · суставы','B · WebXR','C · сетка']
files='approaches_overview skeleton_and_weights topology_comparison relaxed_hand closed_fist finger_contact thumb_anatomy joint_deformation cylinder_grip motion_sequence character_scale gpu_compatibility performance_resources decision_matrix fist_motion grip_motion hand_turntable gpu_motion'.split()
names=[f'{i:02}_{v}.'+('png' if i<=14 else 'mp4') for i,v in enumerate(files,1)]
bg='#142234';gold='#ffcd82';fg='#f5f7fb';aqua='#7be6d6'
@functools.lru_cache(None)
def font(size):return ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',size)
def text(im,x,y,s,size=28,color=fg):
 draw=ImageDraw.Draw(im)
 while draw.textlength(s,font(size))>im.width-x-5:size-=1
 draw.text((x,y),s,font=font(size),fill=color)
def load(name):return Image.open(src/(name+'.png')).convert('RGB')
def bar(im,labels,y,width=500):
 for i,s in enumerate(labels):text(im,i*width+25,y,s,31,aqua)
def chart(num,title,rows,labels=titles,foot='',height=500):
 im=Image.new('RGB',(2500,140+height*len(rows)+70),bg)
 text(im,25,10,f'{num:02}   /   '+title,45)
 bar(im,labels,80,2500//len(labels))
 for i,(name,desc) in enumerate(rows):
  y=140+i*height
  srcimg=load(name) if isinstance(name,str) else name
  im.paste(srcimg,(0,y))
  text(im,20,y+4,desc,25,gold)
  ImageDraw.Draw(im).line((0,y,2499,y),fill='#344968',width=2)
 text(im,25,im.height-53,foot,27,gold)
 im.save(dest/names[num-1])
def bat(k):
 im=Image.new('RGB',(2500,410),bg)
 for i,key in enumerate(['old','A','B','C']):
  im.paste(load(key+str(k)).resize((624,312)),(625*i,48))
  text(im,625*i+30,367,'Скелет                     GPU BAT',26)
 return im
def movie(num,idx,fn):
 ff=Path(sys.executable).parent/'Library/bin/ffmpeg.exe'
 w,h=2000, (920 if num==17 else 540)
 p=subprocess.Popen([str(ff),'-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r','30','-i','-','-vcodec','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(dest/names[num-1])],stdin=subprocess.PIPE)
 for i,slow in idx:
  im=Image.new('RGB',(w,h),bg)
  label=['Кулак','Цилиндр 35 мм  •  v3 без коррекции поверхности','Обзор  •  покой и кулак','Скелет  /  GPU BAT   •   v3 не переносился'][num-15]
  text(im,20,6,label+'     /     '+('замедлено ×3' if slow else 'обычный темп')+f'    /    {i}',27,gold)
  bar(im,titles if num!=18 else ['Исходная','A','B','C'],52,400 if num!=18 else 500)
  im.paste(fn(i).resize((w,800 if num==17 else (328 if num==18 else 400))),(0,98))
  p.stdin.write(im.tobytes())
 p.stdin.close();assert p.wait()==0
def movies():
 cycle=list(range(41))+list(range(39,0,-1))
 ix=[(i,False) for i in cycle]+[(i,True) for i in cycle for _ in range(3)]
 for num in [15,16]:movie(num,ix,lambda i:load('pose'+str((1 if num==15 else 42)+i)))
 def turn(i):
  im=Image.new('RGB',(2500,1000))
  for j,k in enumerate([1,41]):im.paste(load(f'turn{k}_{i}'),(0,500*j))
  return im
 movie(17,[(i,False) for i in range(60)]+[(i,True) for i in range(60) for _ in range(3)],turn)
 movie(18,ix,lambda i:bat(i*2))
def protocol():
 rows=list(csv.DictReader(open(dest/'summary.csv',encoding='utf-8-sig')))[::2]
 scores=[[1,7,5,8,7,6],[3,None,2,2,2,2],[3,7,6,8,6,6],[2,7,3,6,3,3],[3,7,4,7,4,4]]
 reasons=[
 ['Большие зазоры, пересечения','105,30 FPS на 1000 моделях B','Есть таблица поз, требуется правка анатомии','Текущая структура, прямой тест','Существующий код','Небольшой объём данных'],
 ['Скачки и потеря объёма','GPU для остатка не реализован','Остаток зависит от движения','Поправка после скиннинга','Нужно сжатие и проверка','Покадровые зависимости'],
 ['Сближение с пересечениями','103,78 FPS, изолированная сцена','Срезы и оси вычисляются по модели','Те же индексы и BAT, изменены центры','Нет пересборки сетки','Перепроверка весов и клипов'],
 ['Глубокое перекрытие, неверный обхват','105,89 FPS, переменная нагрузка','Нужны стык и перепривязка','Перенос 25 суставов в 16, нет полной интеграции','Подгонка каждой основы','Сопровождение переходной полосы'],
 ['Складки и потеря объёма','103,88 FPS при росте сетки','Требует переноса данных вершин','BAT работает, индексы изменены','Переподготовка LOD и UV','Потребуется проверка каждого упрощения']]
 decision=dict(criteria=['Анатомия','Производительность','Масштабирование','GPU','Стоимость','Сопровождение'],weights=[25,25,20,15,10,5],preferred_for_research='A',reserve='C',approved=False,uncertainty='Высокая. Оценки инженерные, нет приёмки, полных NPC и переноса на другие тела. Быстродействие ограничено потолком FPS.',variants={})
 for i,key in enumerate(keys):
  lo=sum((x or 0)*y/10 for x,y in zip(scores[i],decision['weights']))
  decision['variants'][key]=dict(scores=scores[i],basis=reasons[i],evidence=rows[i],total=lo if i!=1 else None,bounds=[lo,lo+(25 if i==1 else 0)],gates=dict(license=True,anatomy=False,intersection=False,smooth=i!=1,architecture=None if i==1 else True,scaling=None),eligible=False)
 write(dest/'decision_matrix.json',decision)
 base='https://github.com/immersive-web/webxr-input-profiles/blob/main/packages/assets/'
 write(dest/'licenses.json',dict(resources=[
 dict(resource='generic-hand/right.glb',source=base+'profiles/generic-hand/right.glb',version='assets 1.0.19, SHA256 '+sha((out/'archive/right.glb').read_bytes()),author='Immersive Web contributors, package copyright 2019 Amazon. Individual artist not named in GLB.',license='MIT',notice=(out/'archive/assets-MIT.txt').read_text(),url=base+'LICENSE.md',rights='Commercial game, modification, redistribution and public source permitted with notice. No model committed.'),
 dict(resource='MPFB / MakeHuman core hm08 and male1591 proxy',author='MakeHuman Community, Data Collection AB, Joel Palmius, Jonas Hauquier',version='hm08 / male1591 UUID d7e4934e-daed-4ad5-a055-18c9cba487dc',license='CC0 (core graphics only)',source='https://static.makehumancommunity.org/about/license.html',rights='Commerce, modification, game distribution and public source allowed without attribution. Proxy is a low resolution body, not an independent articulated hand. No extension code redistributed.'),
 dict(resource='Free Male Base Mesh',author='Blender Studio, individual credit/version to verify',version='realistic_human_base.blend, Blender 3.4',license='CC BY, exact version not verified',source='https://studio.blender.org/training/realistic-human-research/use-of-base-meshes/',rights='Commercial modification and redistribution normally require credit, changes and license link. No source used or authorized for project until confirmed.')],anatomical_references=['https://pmc.ncbi.nlm.nih.gov/articles/PMC10840131/','https://pmc.ncbi.nlm.nih.gov/articles/PMC4701170/','https://yourhealth.leicestershospitals.nhs.uk/library/csi/therapies/occupational-therapy/666-rheumatology-general-hand-exercises/file'],reference_use='Observation only. Convergence, coupled flexion, opposition. No third-party photos embedded.'))
 return decision
if __name__=='__main__' and sys.argv[3]=='movies':movies()
def diagnostics(mode):
 im=Image.new('RGB',(2500,500),bg)
 for i,key in enumerate(keys):
  z=np.load(t/(key+'fist.npz'))
  p,j,f,w=z['rest'],z['centers'],z['faces'],z['weights']
  d=ImageDraw.Draw(im)
  def xy(v):return (i*500+280+2.17*v[0],250-2.17*v[1])
  if mode=='wire':
   for tri in f:d.line([xy(p[n]) for n in list(tri)+[tri[0]]],fill='#7999ae',width=1)
  elif mode=='weights':
   for point,row in zip(p,w):
    x,y=xy(point)
    d.ellipse((x-2,y-2,x+2,y+2),fill=(int(240*row.max()),int(190*(1-row.max())),96))
   for n in range(1,16):
    x,y=xy(j[n]);d.line([xy(j[n-1 if n%3!=1 else 0]),(x,y)],fill=aqua,width=3)
    d.ellipse((x-5,y-5,x+5,y+5),fill='#ffffff')
    axis=dirs(j)[n-1] if n<13 else unit(j[n]-j[n-1])
    d.line([(x,y),xy(j[n]+np.cross(axis,[0,0,1])*9)],fill=gold,width=4)
  else:
   x=z['positions'][-1]
   for tri in f:
    q=x[tri];y=q[:,1]+2
    pts=[]
    for h in range(3):
     if y[h]*y[h-1]<0:
      a=q[h]+(q[h-1]-q[h])*y[h]/(y[h]-y[h-1])
      pts.append((500*i+320+a[0]*2.65,310-a[2]*2.65))
    if len(pts)==2:d.line(pts,fill=gold,width=3)
  text(im,i*500+20,445,f'{len(p)} вершин   /   {len(f)} треуг.',23)
 return im
def stills():
 dec=protocol()
 chart(1,'Правая кисть B   /   три варианта и две базы',[('pose0','Раскрытие'),('pose1','Покой'),('pose41','Кулак'),('pose82','Цилиндр 35 мм')],foot='В колонке v3 для раскрытия и цилиндра показана костная основа без коррекции поверхности. Запястья отсечены по границе образцов.')
 chart(2,'Суставы и веса   /   проекция на плоскость ладони',[(diagnostics('weights'),'Центры и поперечные оси по направлениям звеньев'),('turn1_0','Покой'),('turn41_0','Кулак')],foot='Светлая точка — сустав. Жёлтая черта — поперечная ось. Красный — одно сильное влияние, зелёный — смешение. Схема без глубины.')
 chart(3,'Плотность сетки и зоны сгибания',[(diagnostics('wire'),'Проекция всех рёбер'),('side21','Половина сгиба'),('side41','Кулак')],foot='В C разделены длинные рёбра в направлении сгиба у суставов. B использует отдельную сетку WebXR.')
 for n,k,label in [(4,1,'Расслабленная кисть'),(5,41,'Сжатый кулак')]:
  chart(n,label,[(f'turn{k}_0','Ладонь'),(f'turn{k}_30','Тыл'),(f'turn{k}_15','Торец'),('pose'+str(k),'Под углом')],foot='Слева направо — исходная, третья итерация этапа A, три новых образца. Все показаны в едином масштабе.')
 chart(6,'Контакт пальцев   /   полость кулака',[('side41','Сбоку'),(diagnostics('slice'),'Сечение через средний палец, Y = −2 мм'),('low41','Под углом')],foot='Максимум зазора между концевыми участками в мм                  18,16     /     1,72     /     2,44     /     3,11     /     2,47. Малый зазор не исключает пересечения.')
 chart(7,'Большой палец   /   положение относительно указательного',[('pose1','Покой'),('pose21','50%'),('pose31','75%'),('pose41','100%')],foot='Обратите внимание на вхождение большого пальца в соседние пальцы. Оценивать также на видео 15 и 17.')
 chart(8,'Складки, растяжение и локальный объём',[('side21','50%'),('side41','100%'),('turn41_30','Тыл')],foot='Пик растяжения за цикл   2,61 / 1,81 / 1,85 / 2,25 / 1,85 ×      •      Потеря объёма худшего из четырёх пальцев   18,90 / 15,69 / 16,91 / 14,36 / 17,10 %')
 chart(9,'Хват   /   конечный цилиндр 35 × 150 мм',[('pose82','Под углом'),('side82','Сбоку'),('low82','Снизу')],foot='v3 — только костный перенос. Глубина проникновения в конце по вершинам   0,73 / 0,73 / 1,56 / 1,61 / 1,14 мм. Все варианты пересекают цилиндр.')
 chart(10,'Сжатие   /   равномерные отсчёты',[(f'pose{i+1}',f'{i*2.5:g} %') for i in [0,10,20,30,40]],foot='Раскрытие воспроизводит те же состояния в обратном порядке. Кадры между отсчётами не гарантированы.')
 body=load('body')
 im=Image.new('RGB',(2500,1650),bg)
 text(im,25,15,'11    /    Телосложение B   •   одна сетка в пяти размерах без переключения LOD',40)
 bar(im,titles,85);im.paste(body,(0,140))
 y=665
 for h in [256,128,64,32,16]:
  text(im,12,y,str(h)+' px',22,gold)
  for i in range(5):
   q=body.crop((500*i,0,500*i+500,500))
   box=Image.fromarray(((np.array(q)[:,:,0]>55)*255).astype('uint8')).getbbox()
   q=q.crop(box).resize((round((box[2]-box[0])*h/(box[3]-box[1])),h),Image.Resampling.LANCZOS)
   im.paste(q,(500*i+250-q.width//2,y))
  y+=h+65
 text(im,20,1570,'Размер задан высотой фигуры. Просмотр 1:1. У B — диагностическая полоса соединения без финальной UV-развёртки.',29,gold)
 im.save(dest/names[10])
 chart(12,'Godot Compatibility   /   парные кадры Skin и GPU BAT',[(bat(i),f'{i*1.25:g} %') for i in [0,40,80]],['Исходная','A','B','C'],'Вариант v3 с покадровыми смещениями на GPU не переносился. Совпадение изображения не проверяет анатомию.',410)
 for n,title,labels in [(13,'Стоимость   /   модели B, движение правой кисти, RTX 4090, 1280 × 640',['Вариант','Вершины','Треуг.','Байт сетки','FPS · 1000','P95 мс','GPU %','RAM МиБ','VRAM МиБ']),(14,'Матрица выбора   /   предварительная инженерная оценка',['Вариант','Анатомия','Скорость','Перенос','GPU','Стоимость','Поддержка','Итог','Допуск'])]:
  im=Image.new('RGB',(2500,1050),bg);text(im,40,34,str(n)+'   /   '+title,48)
  rows=list(csv.DictReader(open(dest/'resources.csv',encoding='utf-8-sig')))
  for i,key in enumerate(keys):
   row=dec['variants'][key]
   q=[r for r in rows if r['tag']==key and r['count']=='1000' and r['scenario'].startswith('full')]
   if n==13:
    cells=[titles[i]]+([f'{np.mean([float(r[k]) for r in q]):.{places}f}' for k,places in zip(['vertices','triangles','geometry_bytes','fps','p95_ms','gpu_device_pct','ram_peak_MiB','vram_device_MiB'],[0,0,0,2,3,1,1,0])] if q else ['—']*8)
   else:cells=[titles[i]]+[str(v) if v!=None else 'н/д' for v in row['scores']]+[str(row['total']) if i!=1 else '17,5–42,5*','Нет']
   for j,s in enumerate(cells):
    x=32+274*j
    if i==0:text(im,x,156,labels[j],30,aqua)
    text(im,x,252+94*i,s,30)
  foot=['Средние трёх серий по 120 кадров при 1000 экземплярах. GPU и VRAM по устройству, RAM процесса. Один вызов отрисовки.','Потолок около 120 FPS. Таблица на 81 позу — 60,75 КиБ. Для v3 отдельно оценено 870,13 КиБ остаточных поправок.','Одна поверхность на модель. Нет симуляции, других движений и игровых материалов. Порог 5% не подтверждён.'] if n==13 else ['Веса   25 / 25 / 20 / 15 / 10 / 5 %. Звёздочка — интервал при неизвестной скорости v3, без подстановки оценки.','Все варианты заблокированы по анатомии и пересечениям. Итоговый балл не отменяет обязательных условий.','Для дальнейшего исследования — A, резерв — C. Нужно решение владельца.']
  for j,s in enumerate(foot):text(im,32,760+70*j,s,30,gold)
  im.save(dest/names[n-1])
def verify():
 study=json.loads((dest/'checks.json').read_text(encoding='utf8'))
 study['blender_reference']=json.loads((t/'blender.json').read_text())
 study['controls_raw']=json.loads((t/'controls.json').read_text())
 study['criteria']=json.loads((prev.parent/'manual_review/checks.json').read_text(encoding='utf8'))['criteria']
 study['notes_A2']='A/B/C sampled at 81 states. Compare indices 0,2,...80. Full cylinder fixed during approach. BVH crossing counts and vertex penetration measured separately. Digit depth approximated with capped submeshes. Compare alternate topology cautiously. Skin and BAT use one shared palette. No GPU vertex readback. 16 matrices, 4 weights max. B cuff strip for full figure only.'
 for result in study['results']:
  name=result['summary']['tag']
  z=np.load(t/(name+'.npz'))
  result['pose_sha256']=sha(z['positions'].tobytes())
  result['spacing_vertex_end_pass']=bool(max(result['frames'][-1]['gap_mm'])<=3) if name.endswith('fist') else None
  result['welded_section']='centroid' if name.startswith('B') else 'boundary fan'
  result['angle_basis']='segment directions' if name[0] in 'ABC' else 'original bind axes'
  result['thumb_path_mm']=z['positions'][:,z['labels']==15].mean(1).tolist()
  result['end_vertex_contact_warning']='Nearest distances alone do not rule out penetration.'
 (dest/'checks.json').write_text(json.dumps(study,ensure_ascii=False),encoding='utf8')
 target=names+['checks.json','decision_matrix.json','licenses.json','resources.csv','summary.csv']
 meta={}
 for name in target:
  path=dest/name
  row={'sha256':sha(path.read_bytes()),'bytes':path.stat().st_size}
  if name.endswith('.png'):
   im=Image.open(path);row['size']=im.size;im.verify()
  if name.endswith('.mp4'):
   cap=cv2.VideoCapture(str(path));frames=[]
   row.update(fps=cap.get(5),size=[cap.get(3),cap.get(4)])
   while True:
    ok,x=cap.read()
    if not ok:break
    frames.append(sha(cv2.resize(x,(160,80)).tobytes()))
   assert len(frames)==(240 if name.startswith('17') else 320) and len(set(frames))>=40
   row.update(frames=len(frames),unique=len(set(frames)),seconds=len(frames)/row['fps'])
   print(name,row)
   cap.release()
  meta[name]=row
 write(dest/'media.json',meta)
 target.append('media.json')
 assert sorted(target)==sorted(x.name for x in dest.iterdir())
 (t/'review.sha256').write_text(''.join(sha((dest/k).read_bytes())+'  '+k+'\n' for k in target))
if __name__=='__main__' and sys.argv[3]=='finish':
 stills();verify()
