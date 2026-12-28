from poses_a3 import *
import imageio_ffmpeg
from review_a2 import text,bar,font,load,bg,gold,fg,aqua,Image,ImageDraw,csv,subprocess,cv2
from metrics_a2 import read
keys=['old','v3','A','T','X','U']
titles=['Исходная','Этап A · v3','A2 · A','A3 · 1','A3 · 3','A3 · 2']
files='reference_sources retargeting defect_diagnosis relaxed_hand closed_fist finger_contact thumb_anatomy joint_deformation cylinder_grip motion_sequence character_scale gpu_compatibility performance_resources final_comparison fist_motion grip_motion hand_turntable gpu_motion'.split()
names=[f'{i:02}_{v}.'+('png' if i<=14 else 'mp4') for i,v in enumerate(files,1)]
def compose(name):
 im=load(name)
 if im.width!=3000:return im
 return Image.fromarray(np.hstack(np.split(np.asarray(im),6,1)[:4]+[np.asarray(im)[:,2500:],np.asarray(im)[:,2000:2500]]))
titles=['Исходная','Этап A · v3','A2 · A','A3 · 1','A3 · 2','A3 · 3']
keys=['old','v3','A','T','U','X']
def chart(num,title,rows,labels=titles,foot='',height=500):
 im=Image.new('RGB',(3000,140+height*len(rows)+70),bg)
 text(im,25,10,f'{num:02}   /   '+title,45)
 bar(im,labels,80,3000//len(labels))
 for i,(name,desc) in enumerate(rows):
  y=140+i*height
  srcimg=compose(name) if isinstance(name,str) else name
  im.paste(srcimg,(0,y))
  text(im,20,y+4,desc,25,gold)
  ImageDraw.Draw(im).line((0,y,2499,y),fill='#344968',width=2)
 text(im,25,im.height-53,foot,27,gold)
 im.save(dest/names[num-1])

def bat(k):
 im=Image.new('RGB',(3000,800),bg)
 for i,key in enumerate(['X','G']):
  im.paste(load(key+str(k)).resize((1480,740)),(1500*i,50))
 return im
def movie(num,idx,fn):
 ff=imageio_ffmpeg.get_ffmpeg_exe()
 w,h=1920,{15:432,16:432,17:1072,18:632}[num]
 p=subprocess.Popen([ff,'-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r','30','-i','-','-vcodec','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(dest/names[num-1])],stdin=subprocess.PIPE)
 for i,slow in idx:
  im=Image.new('RGB',(w,h),bg)
  label=['Кулак','Цилиндр 35 мм  •  v3 без поправок  •  у баз предмет неподвижен','Обзор  •  покой, кулак, хват','A3 · 3    /    кулак слева, хват справа    •    без отображения предмета'][num-15]
  text(im,20,6,label+'     /     '+('замедлено ×3' if slow else 'обычный темп')+f'    /    {i}',27,gold)
  bar(im,titles if num!=18 else ['Скелет','GPU BAT','Скелет','GPU BAT'],52,320 if num!=18 else 480)
  im.paste(fn(i).resize((w,{15:320,16:320,17:960,18:512}[num])),(0,98))
  p.stdin.write(im.tobytes())
 p.stdin.close();assert p.wait()==0
def movies():
 cycle=list(range(41))+list(range(39,0,-1))
 ix=[(i,False) for i in cycle]+[(i,True) for i in cycle for _ in range(3)]
 for num in [15,16]:movie(num,ix,lambda i:compose('pose'+str((1 if num==15 else 42)+i)))
 def turn(i):
  im=Image.new('RGB',(3000,1500))
  for j,k in enumerate([1,41,82]):im.paste(compose(f'turn{k}_{i}'),(0,500*j))
  return im
 movie(17,[(i,False) for i in range(60)]+[(i,True) for i in range(60) for _ in range(3)],turn)
 movie(18,ix,lambda i:bat(i*2))
def skeleton(view):
 im=Image.new('RGB',(3000,510),bg)
 pen=ImageDraw.Draw(im)
 for i,key in enumerate(['Flat','Grab','T','U','X','G']):
  if key in ['Flat','Grab']:
   x=flat if key=='Flat' else grab
   paths=[x[h] for h in ids];wrist=x[1]
  else:
   z=np.load(t/('Xgrip.npz' if key=='G' else key+'fist.npz'))
   b=z['matrices'][-1]
   q=(b[:,:3,:3]@j[:,:,None])[:,:,0]+b[:,:3,3]
   paths=[np.vstack([q[h:h+3],z['positions'][-1][z['labels']==h+2].mean(0)]) for h in [1,4,7,10,13]]
   wrist=q[0]
  def xy(v):return (i*500+257+v[0]*2.05,260-v[view]*2.05)
  for n,line in enumerate(paths):
   col=[aqua,'#6dc1ff','#bbabff','#f3ac90',gold][n]
   pen.line([xy(wrist),*map(xy,line)],fill=col,width=5)
   for a in line:
    x,y=xy(a);pen.ellipse((x-6,y-6,x+6,y+6),fill=fg)
   if view==1:
    for a,b in zip(line,line[1:]):pen.line([xy(a),xy(a+np.cross(unit(b-a),[0,0,1])*10)],fill='#ef7080',width=3)
 return im
def diagnostics(mode):
 im=Image.new('RGB',(3000,500),bg)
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
 labels=['MRTK · Flat','MRTK · Grab','Перенос 1','Перенос 2','Перенос 3','Хват 3']
 chart(1,'Ориентиры и реконструкция   /   статические данные Microsoft MRTK 2.8.3',[(skeleton(1),'Ладонь'),(skeleton(2),'Профиль'),('pose0','Раскрытие моделей в порядке сравнения ниже')],labels,'Верх — собственные схемы по Flat и Grab. Низ — исходная, v3, A2 A, A3 1–3. Источники и права в references.json. Записи движения нет.',510)
 chart(2,'Перенос   /   локальные оси и сгибание',[(skeleton(1),'Исходные и целевые цепи'),(skeleton(2),'Сбоку')],labels,'Бирюзовый — указательный, синий — средний, сиреневый — мизинец, розовый — безымянный, жёлтый — большой. Поперечные оси выделены красным.',510)
 chart(3,'Диагностика   /   влияние суставов и сетки',[(diagnostics('weights'),'Веса и оси'),(diagnostics('wire'),'Топология'),('side41','Обычный скиннинг в A3')],foot='В A3 сетка одна. Вторая итерация меняет позу и веса, третья — траекторию. Покадровых поправок в A3 нет. У v3 есть поправка поверхности.')
 for num,k,name in [(4,1,'Покой'),(5,41,'Кулак')]:
  chart(num,name,[(f'turn{k}_0','Ладонь'),(f'turn{k}_30','Тыл'),(f'turn{k}_15','Торец'),(f'side{k}','Сбоку'),(f'pose{k}','Под углом')],foot='Мужское телосложение B   /   правая кисть   •   У границы запястья модель отсечена.')
 chart(6,'Полость и контакт',[(diagnostics('slice'),'Сечение Y = −2 мм'),('side41','Сбоку'),('low41','Под углом')],foot='Максимум из четырёх расстояний до ладони, мм     18,21  /  8,87  /  3,28  /  17,81  /  7,00  /  14,91. Пересечения остаются.')
 chart(7,'Большой палец',[(f'pose{k}',f'{(k-1)*2.5:g} %') for k in [1,21,31,41]],foot='Оцените переход снаружи кулака и перекрытие указательного пальца.')
 chart(8,'Складки и деформации',[('side21','Половина сгиба'),('side41','Полное сжатие'),('turn41_30','Тыл')],foot='Потеря локального объёма в A3 до 16,25 / 19,21 / 17,99 %. Самопересечения в 24 / 19 / 18 из 41 состояния.')
 chart(9,'Хват   /   35 × 150 мм',[('pose82','Удержание'),('side82','Сбоку'),('low82','Под углом')],foot='У v3 только костная замена. Глубина проникновения в конце у A3   16,91 / 6,90 / 1,05 мм. Цилиндр пересекает кисть во всех конечных позах.')
 chart(10,'Сжатие, раскрытие и хват',[(f'pose{i}',desc) for i,desc in [(1,'Покой'),(21,'Сжатие'),(41,'Кулак'),(11,'Раскрытие'),(62,'Подход'),(82,'Хват')]],foot='Для A3 предмет приближается относительно кисти. В контрольных вариантах цилиндр неподвижен.')
 body=compose('body')
 im=Image.new('RGB',(3000,1640),bg)
 text(im,25,15,'11    /    Телосложение B   •   одна сетка в пяти размерах без переключения LOD',40)
 bar(im,titles,85);im.paste(body,(0,140))
 y=665
 for h in [256,128,64,32,16]:
  text(im,12,y,str(h)+' px',22,gold)
  for i in range(6):
   q=body.crop((500*i,0,500*i+500,500))
   box=Image.fromarray(((np.array(q)[:,:,0]>55)*255).astype('uint8')).getbbox()
   q=q.crop(box).resize((round((box[2]-box[0])*h/(box[3]-box[1])),h),Image.Resampling.LANCZOS)
   im.paste(q,(500*i+250-q.width//2,y))
  y+=h+65
 text(im,20,1570,'Размер задан высотой фигуры. Просмотр 1:1.',29,gold)
 im.save(dest/names[10])
 chart(12,'Godot   /   третья итерация',[(bat(i),f'{i*1.25:g} %') for i in [0,40,80]],['Кулак · скелет','Кулак · GPU','Хват · скелет','Хват · GPU'],'Сравнение изображений кистей без предмета. Прямого считывания координат GPU нет.',800)
 perf=list(csv.DictReader(open(dest/'resources.csv',encoding='utf-8-sig')))
 dec=read(dest/'decision_matrix.json')
 for num,label in [(13,'Изолированная сцена 1280 × 640   /   только правая кисть движется'),(14,'Предварительное сравнение   /   допуск закрыт')]:
  im=Image.new('RGB',(2600,1210),bg)
  text(im,30,24,str(num)+'    '+label,42)
  rows=[]
  if num==13:
   rows.append(['Модели','Контроль','A3 · FPS','Потеря %','P95 мс','P99 мс','GPU %','RAM МиБ','VRAM МиБ'])
   for n in [1,100,500,1000,2000]:
    def avg(field,k='X'):return np.mean([float(r[field]) for r in perf if r['count']==str(n) and r['tag']==k])
    oldfps=avg('fps','old');fps=avg('fps')
    rows.append([str(n)]+[f'{v:.2f}' for v in [oldfps,fps,100*(1-fps/oldfps)]+[avg(k) for k in ['p95_ms','p99_ms','gpu_device_pct','ram_peak_MiB','vram_device_MiB']]])
   notes=['41 845 вершин, 71 425 треугольников. Общая таблица 60,75 КиБ на движение. Отдельных поправок поверхности нет.','Один материал. Для 1000 и 2000 моделей — средние трёх серий. Нагрузка GPU и VRAM относится ко всему устройству.','Влияние симуляции, других движений и игровых материалов не проверялось.']
  else:
   rows.append(['Образец','Анатомия','Скорость','Перенос','GPU','Стоимость','Поддержка','Итог','Допуск'])
   for k,v in dec['variants'].items():rows.append([k]+[str(x) if x!=None else 'н/д' for x in v['scores']]+[str(v['total'] if v['total']!=None else 'н/д'),'Нет'])
   notes=['Веса   25 / 25 / 20 / 15 / 10 / 5 %. Отсутствие замера исключает полный балл.','Критические пересечения остаются во всех вариантах. Для лабораторного сравнения выбрана третья итерация.','Оценки A2 сохранены в исходных условиях. Решение принимает владелец проекта.']
  for i,row in enumerate(rows):
   for j,cell in enumerate(row):text(im,25+285*j,146+i*104,cell,32,aqua if not i else fg)
  for i,note in enumerate(notes):text(im,25,935+i*73,note,32,gold)
  im.save(dest/names[num-1])
def verify():
 target=names+['checks.json','decision_matrix.json','references.json','retargeting.json','resources.csv','summary.csv']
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

if __name__=='__main__':
 from sources_a3 import protocol
 protocol()
 stills()
 movies()
 verify()
