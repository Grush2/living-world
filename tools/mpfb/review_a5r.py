"""A5-R. Compose measured surfaces, orthographic Godot captures and protocols."""
from review_a2 import *
from hand_a5r import *
from review_a2 import load
import imageio_ffmpeg
names='anatomical_diagnosis thumb_anatomy rotation_axes skin_weights topology approaches open_relaxed fist palm_contact thumb_motion volume_deformations grip_35mm fist_motion grip_motion - game_scale - - decision_matrix'.split()
files={i:f'{i:02}_{n}.'+('mp4' if i in (13,14) else 'png') for i,n in enumerate(names,1) if n!='-'}
labels=['Исходная','A2-A','A3-3','A5-C','A5-E3','R1','R2']
keys=['old','A','X','C','E3','R1','R2']
geo=read(dest/'geometry_checks.json')
red='#ff846b'
def sheet(n,title,foot,w,h):
 im=Image.new('RGB',(w,h+148),bg)
 text(im,24,16,f'A5-R   /   {n:02}     {title}',41)
 text(im,24,h+92,foot,25,gold)
 return im
def projections(n,title,rows,foot):
 im=sheet(n,title,foot,2100,760*len(rows))
 for row,items in enumerate(rows):
  for col,(label,tag,idx,side) in enumerate(items):
   x=col*700;y=80+row*760
   text(im,x+25,y,label,28,aqua)
   z=data(tag+'fist') if tag else None
   w=W if not tag else z['weights']
   j=J if not tag else z['centers']
   f=np.tile(np.eye(4),(16,1,1)) if idx<0 else z['matrices'][idx]
   p=skin(f,V,w)
   v=f[:,:3,3]+(f[:,:3,:3]@j[:,:,None])[:,:,0]
   mat=Rotation.from_euler('xy',side,degrees=True).as_matrix()
   def screen(points):return (points-[-15,0,26])@mat.T*[3,-3,1]+[x+350,y+388,0]
   uv=screen(p);d=ImageDraw.Draw(im)
   palette=np.array([[69,94,123],[245,174,88],[66,176,178],[167,131,231],[219,111,135],[91,197,122]])
   color=w@palette[[0]+[k for k in range(1,6) for _ in range(3)]]
   tri=uv[I];depth=tri[:,:,2].mean(1)
   highlights=set()
   if n==11:highlights=set(np.ravel(read(t/(tag+'fist_bvh.json'))[idx]['pairs']))
   for i in np.argsort(depth):
    poly=list(map(tuple,tri[i,:,:2]))
    fill=tuple(color[I[i]].mean(0).astype(int)) if n==4 else red if i in highlights else '#456281'
    d.polygon(poly,fill,outline='#8ca1b5' if n==5 else '#364f69' if n!=4 else None)
   if n in [1,2,3]:
    for k in order:
     for h in range(k,k+3):
      end=v[h+1] if h%3 else v[h]+(f[h,:3,:3]@axis[h-1])*max((V[L==h]-j[h])@axis[h-1])
      start,b=screen(np.array([v[h],end]))[:,:2]
      d.line([tuple(start),tuple(b)],fill=gold if h>=13 else fg,width=5)
      xx,yy=start;d.ellipse((xx-6,yy-6,xx+6,yy+6),fill=red if h==13 else aqua)
      if n==3:
       transverse=M[:3,:3]@R[h,:3,0] if not tag else ta.local(axis)[h-1,:,1]
       for vec,c in [(transverse,red),(np.cross(axis[h-1],transverse),gold)]:
        d.line([tuple(start),tuple(screen(v[h]+f[h,:3,:3]@vec*11)[:2])],fill=c,width=4)
 im.save(dest/files[n])
def drawings():
 front=[0,0];diag=[-56,22]
 base=[('MPFB',None,-1,front),('R1','R1',-1,front),('R2','R2',-1,front)]
 projections(1,'Центры суставов и поверхность правой кисти B',[base,[(a,b,c,diag) for a,b,c,_ in base]],'Бирюзовый — центры. Коралловый — основание большого пальца. Конец последней фаланги оценён по поверхности.')
 projections(2,'Большой палец и первая межпальцевая складка',[[(tag+'   '+title,tag,i,diag) for i,title in [(0,'покой'),(40,'сгибание'),(80,'кулак')]] for tag in keys[-2:]],'Жёлтый — цепь большого пальца. Движение R2 включает поворот вокруг основания. Пересечение с ладонью сохраняется.')
 projections(3,'Ориентация поперечной оси и сгибание',[base,[(k+'  /  '+str(i),k,i,[-83,0]) for k,i in [('R1',80),('R2',40),('R2',80)]]],'Красный — исходная X либо ориентир поперёк ладони для четырёх пальцев. Жёлтый — перпендикуляр. У большого пальца показан ориентир, вращение свободное.')
 projections(4,'Веса по цепям пальцев',[base],'Синий — ладонь. От указательного к мизинцу — охра, бирюза, розовый, сиреневый. Зелёный — большой палец. Смешанные цвета отражают веса.')
 projections(5,'Триангуляция в области суставов',[[(a,b,c,diag) for a,b,c in [('Покой сетки',None,-1),('R1 • кулак','R1',80),('R2 • кулак','R2',80)]]],'Одна и та же сетка • 1 811 вершин и 3 166 треугольников. Верхний слой показан по средней глубине треугольника.')
 projections(11,'Складки и пересечения • красным выделены затронутые грани',[[(tag+'   '+title,tag,i,side) for i,title,side in [(40,'половина',front),(80,'кулак',diag),(80,'сбоку',[-86,12])]] for tag in keys[-2:]],'Потеря объёма кисти / худшего из четырёх пальцев в кулаке     R1   9,21% / 16,20%       R2   8,82% / 13,20%. Часть пересечений скрыта поверхностью.')
def compare(n,title,rows,foot,ids=range(7)):
 im=sheet(n,title,foot,len(ids)*500,len(rows)*520+60)
 bar(im,[labels[i] for i in ids],75)
 for row,(name,desc) in enumerate(rows):
  frame=load(name)
  for col,i in enumerate(ids):im.paste(frame.crop((500*i,0,500*i+500,500)),(500*col,147+520*row))
  text(im,24,121+520*row,desc,25,gold)
 im.save(dest/files[n])
def charts():
 compare(6,'Скелетная основа • одинаковый ракурс',[('pose1','Покой'),('pose21','Середина сжатия'),('pose41','Кулак')],'R1 — перекалибровка. R2 — реконструкция с подвижной ладонью. R3 не выполнялся.')
 compare(7,'Раскрытие и расслабление',[('pose0','Раскрытие'),('pose1','Покой'),('side1','Покой • профиль')],'Справа — две версии без корректирующих форм.')
 compare(8,'Кулак • пять ракурсов',[('turn41_'+str(i),str(i*6)+'°') for i in (0,15,30,45)]+[('side41','Профиль')],'Одинаковая камера, освещение и размер ячейки. Самопересечения требуют отдельной проверки на листе 11.')
 compare(9,'Прилегание пальцев к ладони',[('low41','Снизу'),('side41','Сбоку'),('turn41_30','Оборотная сторона')],'R1 до 5,57 мм • R2 до 2,39 мм по вершинам. Близость не исключает проникновения.',range(3,7))
 compare(10,'Траектория большого пальца',[('pose'+str(k+1),str(k*2.5)+'%') for k in (0,10,20,30,40)],'Сравните основание и положение кончика относительно указательного пальца.',range(3,7))
 compare(12,'Цилиндр 35 × 150 мм',[('pose82','Удержание'),('side82','Профиль'),('low82','Снизу')],'Ранние подходы к цилиндру различаются. Здесь показан только конечный хват. В R2 остаётся проникновение до 1,45 мм при удержании.')
 im=sheet(16,'Масштаб персонажа B • кулак', 'Высота в пикселях при просмотре 1:1. Диагностическая стойка, без игровых LOD.',2450,720)
 frame=load('body')
 for i in range(7):
  p=frame.crop((500*i,0,500*i+500,500));a=np.array(p).astype(int)
  ys=np.where(np.max(abs(a-a[0,0]),2)>10)[0]
  p=p.crop((0,int(ys.min()),500,int(ys.max()+1)))
  text(im,i*350+75,80,labels[i],29,aqua)
  for h,y in zip([256,128,64,32,16],[135,423,583,675,741]):
   w=round(h*p.width/p.height);im.paste(p.resize((w,h),Image.Resampling.LANCZOS),(i*350+(350-w)//2,y))
   text(im,i*350+6,y,str(h),18,gold)
 im.save(dest/files[16])
 im=sheet(19,'Сжатие кисти • обязательные критерии','R2 сохраняет пересечения и потерю объёма. Переносимость и GPU заблокированы. Художественная оценка остаётся за владельцем.',2040,720)
 for i,row in enumerate([['Версия','Пересеч. / 41','Объём Δ %','Зазор мм','Ладонь мм','Растяжение ×','Δ² мм']] + [[label,41-a['no_cross_41'],*[f'{a[k]:.2f}' for k in ('volume_end_pct','gap_max_mm','pad_palm_max_mm','max_stretch','max_accel')]] for label,a in zip(labels,[geo[k+'fist']['summary'] for k in keys])]):
  for j,v in enumerate(row):text(im,28+j*285,100+84*i,str(v),32,aqua if not i else red if j in (1,2) else fg)
 im.save(dest/files[19])


def movies():
 for n in [13,14]:
  dims=(1920,580)
  enc=subprocess.Popen([imageio_ffmpeg.get_ffmpeg_exe(),'-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1920x580','-r','24','-i','-','-vcodec','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(dest/files[n])],stdin=subprocess.PIPE)
  seq=list(range(83,124))+list(range(2,42))+list(range(125,165)) if n==13 else list(range(42,83))+list(range(81,41,-1))
  for i in seq:
   im=Image.new('RGB',dims,bg)
   text(im,24,7,{13:'Раскрытая кисть → расслабление → кулак → раскрытие',14:'35 мм • подход → обхват → удержание → освобождение',20:'Кулак • Godot Skin и GPU BAT • одинаковые фазы'}[n],30,gold)
   bar(im,['A5-E3','R1','R2'],52,640)
   frame=load('pose'+str(i))
   for j in range(3):
    im.paste(frame.crop((2000+j*500,0,2500+j*500,500)).resize((480,480)),(80+j*640,100))
   for _ in range(2):enc.stdin.write(im.tobytes())
  enc.stdin.close();assert enc.wait()==0
def verify():
 target=list(files.values())+'geometry_checks.json motion_checks.json anatomy_checks.json references.json checks.json decision.json'.split()
 meta={}
 for n in target:
  a=dest/n
  row={'sha256':sha(a.read_bytes()),'bytes':a.stat().st_size}
  if n.endswith('json'):read(a)
  if n.endswith('png'):
   im=Image.open(a);im.load();row['size']=im.size
  if n.endswith('mp4'):
   subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error','-xerror','-i',str(a),'-f','null','-'],check=True)
   cap=cv2.VideoCapture(str(a));frames=[]
   while True:
    ok,x=cap.read()
    if not ok:break
    frames.append(sha(cv2.resize(x,(220,75)).tobytes()))
   assert len(frames)==(242 if n.startswith('13') else 162) and len(set(frames))>28
   row.update(frames=len(frames),unique=len(set(frames)),fps=cap.get(5));cap.release()
   print(n,row)
  meta[n]=row
 save(dest/'media.json',meta);target.append('media.json')
 assert sorted(target)==sorted(p.name for p in dest.iterdir())
 (t/'review_paths.txt').write_text(''.join(str((dest/k).resolve())+'\n' for k in sorted(target)),encoding='utf8')
 (t/'review.sha256').write_text(''.join(sha((dest/k).read_bytes())+'  '+k+'\n' for k in sorted(target)))

if __name__=='__main__':
 if sys.argv[3]!='verify':
  drawings();charts();movies()
 verify()
