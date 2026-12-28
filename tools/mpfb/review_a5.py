from transfer_a5 import *
from metrics_a2 import read,table,cv2
from review_a2 import text,bar,font,load,bg,gold,fg,aqua,Image,ImageDraw,subprocess
import csv,imageio_ffmpeg
names='reference_comparison correction_architecture open_relaxed fist palm_contact thumb volume_deformations grip_35mm grip_diameters body_profiles left_right gpu_comparison game_scale performance resource_scaling decision_matrix fist_motion grip_motion profiles_motion gpu_motion'.split()
files={i:f'{i:02}_{n}.'+('png' if i<=16 else 'mp4') for i,n in enumerate(names,1) if i not in (9,10,11,19)}
def save(n,data):
 (dest/(n+'.json')).write_text(json.dumps(data,ensure_ascii=False,allow_nan=False,default=serialize),encoding='utf8')
geo=read(dest/'geometry_checks.json')
labels=['Исходная','A2 · A','A3 · 3','C','E2','E3']
def gpu():
 r={}
 for tag in 'CEDG':
  series=[]
  for i in range(0,81,2):
   a,b=np.split(np.array(load(tag+str(i))).astype(float),2,1)
   ma=a[:,:,0]>60;mb=b[:,:,0]>60
   assert min(ma.sum(),mb.sum())>20000
   series.append(dict(iou=(ma&mb).sum()/(ma|mb).sum(),xor=(ma!=mb).sum(),mae=abs(a-b).mean()))
  im=np.array(load('phase'+tag))
  l,r0=np.split(im,2,1)
  r[tag]=dict(frames=series,min_iou=min(x['iou'] for x in series),phase_difference_pixels=int(((l[:,:,0]>60)!=(r0[:,:,0]>60)).sum()))
 save('gpu_checks',dict(skin_vs_bat=r,blender_vs_numpy=read(t/'blender.json'),tags='C/E fist, D/G grip. C,D uncorrected; E,G with 8 shapes. Skin: CPU drivers and rest deltas then Godot Skin; BAT: vertex shader. One shared mesh, material and palette per group. No vertex readback.'))
 rows=read(t/'fullgpu.json')
 samples=np.loadtxt(t/'fullsamples.csv',delimiter=',')
 for a in rows:
  q=samples[(samples[:,0]>=1000*(a['time']-120/a['fps']))&(samples[:,0]<=a['time']*1000)]
  a.update(duration_s=120/a['fps'],warmup=30,frames=120,ram_peak_MiB=q[:,1].max()/1048576,device_vram_peak_MiB=q[:,4].max(),device_gpu_mean_pct=q[:,3].mean(),cpu_process_cores=np.ptp(q[:,2])*1000/np.ptp(q[:,0]),samples=len(q),godot_video_estimate_bytes=a.pop('vram'),os_process_vram='not measured',materials=1,groups=1,vertices=41845,triangles=71425,engine='Godot 4.7.2 Compatibility')
 table('performance',rows)
 table('resources',[dict(scope=name,hands=n,clips=c,shared_shape_bytes=115904*n,bat_bytes=62208*c*n,driver_bytes=2592*c*n,instance_custom_bytes=16,additional_per_NPC_shapes=0) for name,n,c in [('E3 measured single',1,1),('projected two',2,1),('projected three bodies two hands',6,1),('projected three bodies two hands 100 clips',6,100)]])
 perf=[]
 for n in [1,100,500,1000,2000]:
  def avg(tag,k):
   values=[a[k] for a in rows if a['tag']==tag and a['count']==n]
   assert len(values)==3
   return np.mean(values)
  c=avg('C','fps');e=avg('E3','fps')
  perf.append([n,c,e,100*(1-e/c),avg('E3','p95_ms'),avg('E3','gpu_ms')])
 save('decision',dict(status='Не рекомендовать. Лимит итераций исчерпан. A6 и B не начаты.',columns=['count','C','E3','loss_pct','E3_p95_ms','E3_gpu_ms'],performance=perf,limitations=['B right only, isolated, independent frame phases, no GPU vertex readback','Hand wobble and contact errors persist. No production eligibility.','No approval for other diameters, bilateral or profile tests.'],variants={k:v['summary'] for k,v in geo.items()},excluded={9:'35 mm failed',10:'B failed',11:'B failed',19:'B failed'}))
 print(perf)
 return perf
def chart(i,title,rows,foot='',heads=labels):
 width=3000;im=Image.new('RGB',(width,226+sum(x.height for x,h in rows)),bg)
 text(im,30,12,f'{i:02}   /   '+title,48)
 if heads:bar(im,heads,83,width//len(heads))
 y=145
 for x,h in rows:
  im.paste(x,(0,y));text(im,25,y+3,h,24,gold)
  y+=x.height
 text(im,25,y+13,foot,29,gold)
 im.save(dest/files[i],format='PNG')
def panel(i,title,lines):
 im=Image.new('RGB',(1900,166+88*len(lines)),bg);d=ImageDraw.Draw(im)
 text(im,42,30,f'{i:02}    /    '+title,47)
 for k,line in enumerate(lines):
  y=135+k*88;d.line((40,y-10,1850,y-10),fill='#456070')
  for l,a in enumerate(line):text(im,42+l*int(1800/len(line)),y+7,str(a),30,aqua if k==0 else fg)
 im.save(dest/files[i],format='PNG')
def pose(k):return load('pose'+str(k))
def section():
 im=Image.new('RGB',(3000,460),bg);d=ImageDraw.Draw(im)
 for i,k in enumerate(['old','A','X','C','E2','E3']):
  a=np.load(t/(k+'fist.npz'));v=a['positions'][-1];f=a['faces'];l=a['labels']
  y=v[l==6,1].mean()
  for tri in v[f]:
   hits=[]
   for start,end in zip(tri,np.roll(tri,1,axis=0)):
    if (start[1]>y)!=(end[1]>y):
     u=start+(end-start)*(y-start[1])/(end[1]-start[1]);hits.append((i*500+339+u[0]*2.8,310-u[2]*2.8))
   if len(hits)==2:d.line(hits,fill=aqua,width=3)
 return im
def four(i):
 im=Image.new('RGB',(3000,750),bg)
 for n,k in enumerate(['C','E']):im.paste(load(k+str(i)).resize((1500,750)),(n*1500,0))
 return im
def stills(perf):
 top=Image.new('RGB',(3000,690),bg);snow=Image.open(out.parent/'stage_a4/manual_review/01_snow_poses.png');top.paste(snow.resize((990,684)),(12,1))
 for h,txt in enumerate(['Snow Rig (CC) Blender Foundation | studio.blender.org','CC BY 4.0 • creativecommons.org/licenses/by/4.0/','Слева — выделение левой кисти Snow и проекция сетки без подразделения.','Внизу — правая кисть MPFB B. Все шесть столбцов в одинаковом масштабе.','Порядок: исходная, A2 A, A3-3, C, E2, E3. Пропорции Snow не переносились.']):text(top,1040,80+95*h,txt,37,aqua)
 chart(1,'Профессиональные ориентиры и результат',[(top,''),(pose(41),'Кулак'),(pose(82),'Хват')],'Эталонные позы Snow не доказывают качество контакта.',[])
 panel(2,'Общие коррекции до костной деформации',[
 ['Этап','Вход','Выход'],['Snow • левая','Flat, Relaxed, Fist','Направления фаланг'],['MPFB B • правая','Базис ладони, пределы суставов','Общая палитра C и E'],['C','Исходная поверхность','Только BAT'],['E1','Локальный поворот суставов','2 поля поправок'],['E2','Основание большого пальца','5 опорных полей'],['E3','8 полей RGBA16F','8 весов на фазу'],['Порядок','Вершина + сумма дельт','Затем BAT один раз'],['Предел','Нет контроля контакта в кадре','Сохраняются пересечения']])
 chart(3,'Раскрытие и расслабление',[(pose(0),'Раскрытая'),(pose(1),'Расслабленная')],'Исходные варианты — собственные начальные позы. Запястье отсечено для диагностики.')
 chart(4,'Кулак • пять ракурсов',[(load('turn41_'+str(k)),str(k*6)+'°') for k in (0,15,30,45)]+[(pose(41),'Под углом')],'Заметные складки и проникновения остаются. Художественная приёмка не пройдена.')
 chart(5,'Контакт ладони',[(load('low41'),'Снизу'),(section(),'Сечение на уровне конца среднего пальца'),(load('side41'),'Сбоку')],'E3 • максимальная дистанция подушечки до ладони по вершинам 13,55 мм.')
 chart(6,'Большой палец • траектория закрытия',[(pose(k),str((k-1)*2.5)+' %') for k in (11,21,31,41)],'Сравнивайте основание пальца, наложения на указательный и наружное положение.')
 chart(7,'Сгибы и объём',[(load('turn41_15'),'Торец'),(pose(31),'75 %'),(load('turn41_30'),'Тыльная сторона')],'Потеря объёма кулака C 12,09% • E1 11,23% • E2 6,92% • E3 6,14%. Предел 5%.')
 chart(8,'Хват • 35 × 150 мм',[(pose(42),'Старт'),(pose(62),'Середина'),(pose(82),'Удержание'),(load('side82'),'Сбоку')],'Первые две базы — неподвижный цилиндр. В E3 при подходе и обхвате есть пересечения.')
 chart(12,'Скелет и GPU • кулак',[(four(i),f'Отсчёт {i} / 80') for i in (0,40,80)],'Слева без коррекций, справа с коррекциями. Сравнение силуэтов, без чтения вершин GPU.',['C • Godot Skin','C • BAT','E3 • Godot Skin','E3 • BAT'])
 scale=Image.new('RGB',(3000,1160),bg)
 b=load('body')
 for n,h in enumerate([256,128,64,32,16]):
  for i in range(6):
   crop=b.crop((500*i,0,500*i+500,500));mask=np.asarray(crop)[:,:,0]>60
   yy,xx=np.where(mask);crop=crop.crop((xx.min(),yy.min(),xx.max()+1,yy.max()+1))
   w0=round(crop.width*h/crop.height)
   scale.paste(crop.resize((w0,h),Image.Resampling.LANCZOS),(i*500+250-w0//2,[20,340,540,680,786][n]))
  text(scale,12,[20,340,540,680,786][n],str(h)+' px',23,gold)
 scale.paste(pose(41).resize((3000,500)).crop((0,100,3000,400)),(0,850))
 chart(13,'Персонаж и кисть',[(scale,'')],'Одна и та же сетка • изменение экранного масштаба без переключения LOD. Внизу увеличенная область кисти.')
 panel(14,'RTX 4090 • Compatibility • 1280 × 640', [['NPC','C FPS','E3 FPS','Потеря %','P95 E3 мс','GPU E3 мс']]+[[n]+[f'{x:.3f}' for x in row] for n,*row in perf]+[['Три запуска • 30 кадров прогрева и 120 измерений • только правая кисть B'],['Плато 120 FPS не исключает затраты. Допуск 5% превышен.']])
 panel(15,'Общие ресурсы E3 • байты',[['Сценарий','Дельты','BAT','Веса фаз'],['Одна кисть','115 904','62 208','2 592'],['Две • расчёт','231 808','124 416','5 184'],['Три тела • расчёт','695 424','373 248','15 552'],['100 клипов × 6','695 424','37 324 800','1 555 200'],['Один материал и одна группа • 16 байт параметров экземпляра'],['Расчёт без выравнивания драйвера и служебной памяти.']])
 lines=[['Кулак','Пересеч. /41','Объём OK /41','Пик ×','Ладонь мм','Скачки']]
 for k in ['old','A','X','C','E1','E2','E3']:
  a=geo[k+'fist']['summary'];lines.append([k,41-a['no_cross_41'],a['volume_ok_41'],round(a['max_stretch'],2),round(a['pad_palm_max_mm'],2),a['smooth_failures']])
 panel(16,'Допуск к развитию • обязательные критерии',lines+[['Отклонено • контакт, плавность и производительность не прошли критерии.']])
def movies():
 for n in [17,18,20]:
  dims=(1920,580)
  enc=subprocess.Popen([imageio_ffmpeg.get_ffmpeg_exe(),'-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1920x580','-r','24','-i','-','-vcodec','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(dest/files[n])],stdin=subprocess.PIPE)
  seq=list(range(83,124))+list(range(2,42))+list(range(125,165)) if n==17 else list(range(42,83))+list(range(81,41,-1)) if n==18 else list(range(0,81,2))+list(range(78,-1,-2))
  for i in seq:
   im=Image.new('RGB',dims,bg)
   text(im,24,7,{17:'Раскрытая кисть → расслабление → кулак → раскрытие',18:'35 мм • подход → обхват → удержание → освобождение',20:'Кулак • Godot Skin и GPU BAT • одинаковые фазы'}[n],30,gold)
   if n==20:
    bar(im,['C • Skin','C • BAT','E3 • Skin','E3 • BAT'],52,480)
    im.paste(four(i).resize((1920,480)),(0,100))
   else:
    bar(im,['C','E2','E3'],52,640)
    for j in range(3):
     im.paste(pose(i).crop((1500+j*500,0,2000+j*500,500)).resize((480,480)),(80+j*640,100))
   for _ in range(2):enc.stdin.write(im.tobytes())
  enc.stdin.close();assert enc.wait()==0
def verify():
 target=list(files.values())+'geometry_checks.json motion_checks.json gpu_checks.json performance.csv resources.csv references.json checks.json decision.json'.split()
 meta={}
 for n in target:
  a=dest/n
  row={'sha256':sha(a.read_bytes()),'bytes':a.stat().st_size}
  if n.endswith('json'):read(a)
  if n.endswith('csv'):
   rows=list(csv.reader(a.open(encoding='utf-8-sig')))
   assert len(rows)==(31 if n.startswith('performance') else 5) and all(len(x)==len(rows[0]) for x in rows)
  if n.endswith('png'):
   im=Image.open(a);im.load();row['size']=im.size
  if n.endswith('mp4'):
   cap=cv2.VideoCapture(str(a));frames=[]
   while True:
    ok,x=cap.read()
    if not ok:break
    frames.append(sha(cv2.resize(x,(220,75)).tobytes()))
   assert len(frames)==(242 if n.startswith('17') else 162) and len(set(frames))>28
   row.update(frames=len(frames),unique=len(set(frames)),fps=cap.get(5));cap.release()
   print(n,row)
  meta[n]=row
 save('media',meta);target.append('media.json')
 assert sorted(target)==sorted(p.name for p in dest.iterdir())
 (t/'review_paths.txt').write_text(''.join(str((dest/k).resolve())+'\n' for k in sorted(target)),encoding='utf8')
 (t/'review.sha256').write_text(''.join(sha((dest/k).read_bytes())+'  '+k+'\n' for k in sorted(target)))
if __name__=='__main__':
 if sys.argv[3]!='verify':
  perf=gpu();stills(perf);movies()
 verify()
