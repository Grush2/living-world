"""Paired diagnostic views for the owner. Run after capture_r3.gd."""
from compare_r3 import *
from review_a2 import Image,ImageDraw,text,load,bg,fg,gold,aqua
import subprocess,imageio_ffmpeg
credit='Snow Rig (CC) Blender Foundation | studio.blender.org  •  CC BY 4.0  •  адаптация правой кисти'
def pair(key,caption):
 im=Image.new('RGB',(1200,730),bg)
 im.paste(load(key),(0,72))
 text(im,20,10,'R2   /   MPFB',30,aqua)
 text(im,620,10,'R3   /   Snow',30,gold)
 text(im,20,52,caption,23)
 text(im,20,690,credit,18)
 return im
names=[]
def series(name,rows):
 im=Image.new('RGB',(2400,730*((len(rows)+1)//2)),bg)
 for i,(key,title) in enumerate(rows):
  im.paste(pair(key,title),(1200*(i%2),730*(i//2)))
 im.save(dest/name);names.append(name)
series('01_poses.png',[('pose0','Раскрытие'),('pose1','Покой'),('pose21','Середина сжатия'),('pose41','Кулак')])
series('02_fist.png',[('turn41_'+str(i),f'Кулак • {6*i}°') for i in [0,15,30,45]]+[('side41','Профиль'),('low41','Снизу')])
series('03_grip.png',[('pose62','Подход • 50%'),('pose82','Удержание • 35 мм'),('side82','Профиль'),('low82','Снизу')])
im=Image.new('RGB',(1500,810),bg)
text(im,30,20,'Размер кисти при заданной высоте персонажа B',36)
height=np.ptp(get(a['attributes']['POSITION'])[:,1])*1000
for j,title in enumerate(['R2 • кулак','R3 • кулак','R2 • хват','R3 • хват']):
 text(im,250+300*j,105,title,25,aqua)
 for i,h in enumerate([256,128,64,32,16]):
  x=load('pose'+('41' if j<2 else '82'))
  a0=600*(j%2)
  n=round(h*280/height)
  im.paste(x.crop((a0,0,a0+600,600)).resize((n,n),Image.Resampling.LANCZOS),(320+j*300-n//2,205+i*100-n//2))
  if j==0:text(im,30,187+i*100,str(h)+' px',27,gold)
text(im,30,692,'Просмотр 1:1 • расчёт по высоте тела B и полю камеры 280 мм. Без интеграции и переключения LOD.',23)
text(im,30,759,credit,19)
names.append('04_scale.png');im.save(dest/names[-1])
ff=imageio_ffmpeg.get_ffmpeg_exe()
movie={}
for name,ids in [('05_fist.mp4',[*range(83,124),*range(2,42),*range(125,165)]),('06_grip.mp4',[*range(42,83),*range(81,41,-1)])]:
 names.append(name)
 enc=subprocess.Popen([ff,'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1200x730','-r','24','-i','-','-vcodec','libx264','-preset','veryfast','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart',str(dest/name)],stdin=subprocess.PIPE)
 for i,k in enumerate(ids):
  frame=pair('pose'+str(k),('Сжатие и раскрытие' if name.startswith('05') else 'Цилиндр 35 мм • подход, удержание и освобождение')+f'    {i+1}/{len(ids)}')
  enc.stdin.write(frame.tobytes()*2)
 enc.stdin.close();assert enc.wait()==0
 subprocess.run([ff,'-v','error','-xerror','-i',str(dest/name),'-f','null','-'],check=True)
 import cv2
 cap=cv2.VideoCapture(str(dest/name));frames=[]
 while True:
  ok,img=cap.read()
  if not ok:break
  frames.append(sha(img[110:650].tobytes()))
 assert len(frames)==len(ids)*2 and len(set(frames))>30
 movie[name]=dict(frames=len(frames),fps=cap.get(5));cap.release()
report=read(dest/'comparison.json')
for k in ['R2','R3']:
 z=getclip(k,'grip')
 report['clips'][k+'grip']['distal_clearance_mm_index_middle_ring_little_thumb']=[norm((z['positions'][-1][z['labels']==h]-center)[:,[0,2]]).min()-17.5 for h in [3,6,12,9,15]]
save(dest/'comparison.json',report)
names.append('comparison.json')
for name in names:
 if name.endswith('.png'):Image.open(dest/name).load()
save(dest/'media.json',dict(sha256={n:sha((dest/n).read_bytes()) for n in names},videos=movie,credit=report['credit']))
names.append('media.json')
assert sorted(names)==sorted(p.name for p in dest.iterdir())
(t/'review.sha256').write_text(''.join(sha((dest/n).read_bytes())+'  '+n+'\n' for n in names))
(t/'review_paths.txt').write_text(''.join(str((dest/n).resolve())+'\n' for n in names))
print(movie)
