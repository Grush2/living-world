"""Review layout. Images come only from the isolated Blender capture."""
from pathlib import Path
import math,sys,hashlib,subprocess,json
from functools import lru_cache
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from reference04611 import t,out,I,J,V,joints,R,M,order,keep,a,get
src=out/'intermediate';dest=out/'manual_review'
read=lambda f:json.loads(f.read_text(encoding='utf8'))
checks=read(dest/'checks.json')
variants=checks['variants']
cam=read(t/'cameras.json')
data=[dict(np.load(t/f'v{i}.npz')) for i in range(4)]
names=['hand_diagnosis','relaxed_hand','closed_fist','finger_spacing','thumb_anatomy','joint_deformation','hand_transition','character_scale','hand_motion','hand_turntable']
files=[f'{i:02}_{name}.'+('png' if i<=8 else 'mp4') for i,name in enumerate(names,1)]+['checks.json','media.json']
titles=['Почему расходятся пальцы','Расслабленная кисть','Сжатый кулак','Промежутки между пальцами','Противопоставление большого пальца','Сгибы и объём','Сжатие и раскрытие','Кисть на модели B','Сжатие и раскрытие','Кисть со всех сторон']
navy='#111f31';bg='#37495e';white='#f3f5fa';teal='#69e0c8';muted='#c5d3e2';red='#ff987c';yellow='#ffd36d'
@lru_cache(None)
def font(size,b):return ImageFont.truetype('C:/Windows/Fonts/'+('segoeuib' if b else 'segoeui')+'.ttf',size)
def text(im,x,y,s,size=28,c=white,b=False,w=None):
 dr=ImageDraw.Draw(im);w=w or im.width-x-25
 while size>14 and dr.textlength(s,font=font(size,b))>w:size-=1
 dr.text((x,y),s,font=font(size,b),fill=c)
def base(k,w,h,sub=''):
 im=Image.new('RGB',(w,h),navy)
 text(im,32,14,f'LIVING WORLD     /     004.6.1.1     •     A     /     B     •     ПРАВАЯ КИСТЬ                                   {k:02}   /   10',19,teal,True)
 text(im,30,44,titles[k-1],40,white,True)
 if sub:text(im,32,106,sub,26,muted)
 return im
def projection(v,pts):
 h,u,_,o,size=cam[v]
 p=np.asarray(pts)*[1,-1,1]-o
 return 360+720/size*(p@np.array([h,-np.array(u)]).T)
def shot(k,v,f,mode=''):
 im=Image.open(src/f'h{k}_{v}_{f}.png').convert('RGBA')
 layer=Image.new('RGB',im.size,bg);layer.paste(im,mask=im.getchannel('A'))
 draw=ImageDraw.Draw(layer)
 P=data[k]['positions'][f];F=data[k]['matrices'][f]
 if mode in ('axes','thumb'):
  points=joints(F);basis=M[:3,:3]@R[:,:3,:3]
  for j in (order if mode=='axes' else [13]):
   start=projection(v,points[j:j+3])
   draw.line(list(map(tuple,start)),fill=navy,width=8);draw.line(list(map(tuple,start)),fill=teal,width=4)
   for b,(x,y) in enumerate(start,j):
    tip=projection(v,points[b]+F[b,:3,:3]@basis[b,:,0]*11)
    draw.line([(x,y),tuple(tip)],fill=yellow,width=4)
    draw.ellipse((x-6,y-6,x+6,y+6),fill=white,outline=navy,width=2)
 if mode=='gaps':
  for val,points in variants[k]['frames'][f]['surface']:
   q=projection(v,points)
   draw.line(list(map(tuple,q)),fill=teal,width=5)
   for x,y in q:draw.ellipse((x-4,y-4,x+4,y+4),fill=yellow,outline=navy)
 if mode=='bvh':
  pairs=read(t/f'v{k}_bvh.json')[f]['pairs']
  for pair in pairs:
   center=projection(v,P[I[pair]].mean((0,1)));x,y=center
   draw.ellipse((x-19,y-19,x+19,y+19),outline=red,width=3)
 if mode=='wire':
  p=projection(v,P)
  for tri in I:
   points=list(map(tuple,p[tri]))
   draw.line(points+[points[0]],fill='#203945',width=1)
 return layer
def tile(im,img,x,y,s,txt,color=white,crop=None):
 if crop:img=img.crop(crop)
 im.paste(img.resize((s,s),Image.Resampling.LANCZOS),(x,y))
 text(im,x+2,y+s+7,txt,24,color,True,s-6)
def save(im,k):im.save(dest/files[k-1])
def panels():
 im=base(1,1910,1330,'Одинаковая сетка. Бирюзовый — фаланги, жёлтый — локальная ось X кости. Красные кольца — пересечения в проекции.')
 cells=[(0,0,'wire','Исходная сетка B'),(0,0,'axes','Суставы в исходной позе'),(0,40,'bvh','Прежний кулак · 004.6.1'),(1,40,'','1   Поворот у основания'),(2,40,'','2   Плоскость каждого пальца'),(3,40,'bvh','3   Коррекция поверхности')]
 for j,(k,f,m,txt) in enumerate(cells):
  tile(im,shot(k,0,f,m),36+462*(j%3),165+530*(j//3),447,txt,teal if j==5 else white)
 for i,(line,col) in enumerate([('Раскрытие пальцев',teal),('В покое оси расходятся.',white),('В прежнем кулаке края',white),('соседних кончиков разделяют',white),('10–18 мм. Общая ось сгиба',white),('сохраняет разведение.',white),('',white),('Локальные оси',teal),('Поворот фаланг по своим',white),('плоскостям сближает пальцы,',white),('но на сгибах сетка заходит',white),('сама в себя.',white),('',white),('Итог третьей итерации',teal),('Зазоры 1,1–1,7 мм.',white),('Пересечения в 11 из 41',red),('состояния. Проверить зону',red),('у основания указательного',red),('пальца и большой палец.',red)]):
  text(im,1447,184+i*49,line,25,col,col==teal)
 text(im,37,1240,'Показана правая кисть. Контуры и оси нанесены поверх изображения, включая невидимые с этой стороны участки.',25,muted)
 save(im,1)
 for number,f in [(2,0),(3,40)]:
  im=base(number,2240,1410,'Сверху  —  004.6.1     /     Снизу  —  этап A, вариант 3     •     Ортографическая камера, поле 237 мм')
  for row,k in enumerate([0,3]):
   for j,name in enumerate(['Ладонь','Тыл','Со стороны большого пальца','Под углом']):
    tile(im,shot(k,j,f),32+547*j,160+594*row,534,('До   /   ' if row==0 else 'После   /   ')+name,muted if not row else teal)
  text(im,32,1350,'Проверить расслабленный изгиб и разведение пальцев.' if f==0 else 'Остаётся локальное пересечение у основания указательного пальца. Проверьте прилегание и позицию большого пальца.',24,red if f else muted)
  save(im,number)
 im=base(4,2020,1600,'Минимальные расстояния между дистальными участками сетки, мм. Точки показывают ближайшие участки, включая скрытые.')
 for row,k in enumerate([0,3]):
  for j,f in enumerate([0,20,40]):
   numbers=[v[0] for v in variants[k]['frames'][f]['surface']]
   txt=('До' if k==0 else 'После')+'    '+str(int(f*2.5))+'%    /    '+'   ·   '.join(('%.2f'%v).replace('.',',') for v in numbers)
   tile(im,shot(k,0,f,'gaps'),34+656*j,156+679*row,629,txt,teal if k else white,(80,0,670,590))
 text(im,32,1523,'Пары по порядку — указательный и средний, средний и безымянный, безымянный и мизинец. Зазор не исключает пересечений в других местах.',24,muted)
 save(im,4)
 im=base(5,1960,1460,'Верхний ряд — до, нижний — после. Сравните траекторию и положение большого пальца относительно указательного и среднего.')
 for row,k in enumerate([0,3]):
  for j,(f,v,m,txt) in enumerate([(0,0,'thumb','Покой · оси'),(20,0,'','Полусжатие'),(40,0,'thumb','Кулак · оси'),(40,2,'','Кулак · вид сбоку')]):
   tile(im,shot(k,v,f,m),33+478*j,160+534*row,463,txt,teal if k else white,(160,125,680,645))
 text(im,36,1245,'Кадр 24 из диапазона 0–40',32,red,True)
 text(im,36,1309,'У большого пальца есть локальная складка с пересечением. В замедлении проверьте',26)
 text(im,36,1350,'скачок поверхности во второй половине сжатия. Справа показан проблемный кадр.',26)
 tile(im,shot(3,0,24,'bvh'),1490,1192,217,'24 / 40',red,(230,195,590,555))
 save(im,5)
 im=base(6,1970,1510,'Объём оценён по сетке с замыканием открытых сечений. Изменения приведены относительно исходной геометрии B.')
 for row,k in enumerate([0,3]):
  for j,v in enumerate([0,2,4]):
   tile(im,shot(k,v,40,'bvh' if v==0 else ''),34+470*j,159+536*row,456,('До' if not k else 'После')+'   /   '+['Ладонь','Лучевая сторона','Локтевая сторона'][j],teal if k else white)
  sample=variants[k]['frames'][40]
  text(im,1475,186+535*row,'Кулак · '+('после' if k else 'до'),30,teal,True)
  for j,(name,x) in enumerate(zip(['Кисть','Указательный','Средний','Безымянный','Мизинец','Большой'],sample['volume_delta'])):
   text(im,1475,255+535*row+45*j,name,24)
   text(im,1765,255+535*row+45*j,('%+.2f %%'%(100*x)).replace('.',','),24,red if abs(x)>.1 else white)
  text(im,1475,555+535*row,'Макс. растяжение  %.2f×'%sample['stretch'],24)
 text(im,34,1265,'Общий объём удалось сохранить, но четыре пальца теряют часть объёма при сгибании.',32,red,True)
 text(im,34,1330,'Красным отмечены пересечения треугольников и отклонения локального объёма более 10%.',25)
 text(im,34,1380,'Оценка отдельных пальцев зависит от границы сегмента. Изменение их объёма частично компенсируется в ладони.',25,muted)
 save(im,6)
 im=base(7,2070,1460,'Слева направо, сверху вниз. Числа обозначают долю движения от покоя к кулаку. Возврат проходит через те же состояния.')
 for j,f in enumerate([0,8,16,24,32,40,32,24,16,8,0,0]):
  v=0 if j<11 else 3
  tile(im,shot(3,v,f),30+j%4*504,160+j//4*425,380,('Сжатие' if j<5 else 'Кулак' if j==5 else 'Раскрытие' if j<11 else 'Покой под углом')+'  ·  '+str(int(f*2.5))+'%',red if f>=31 or f==24 else teal)
 save(im,7)
 im=base(8,2010,1500,'Исходный персонаж B с изменением только правой кисти. Игровые масштабы сравнивать при просмотре файла 1:1.')
 for j,f in enumerate([0,40]):
  for l,name in enumerate(['detail','body']):
   raw=Image.open(src/f'{name}{f}.png').convert('RGBA')
   sheet=Image.new('RGB',raw.size,bg);sheet.paste(raw,mask=raw.getchannel('A'))
   tile(im,sheet,34+j*492,163+l*535,473,'Покой' if f==0 else 'Кулак',teal)
   if l:
    obj=raw.crop(raw.getbbox())
    for line,h in enumerate([256,128,64,32,16]):
     small=obj.resize((round(obj.width*h/obj.height),h),Image.Resampling.LANCZOS)
     im.paste(small,(1285+j*338-small.width//2,253+line*214+125-h//2),small)
     if not j:text(im,1020,360+line*214,str(h)+' px',25,muted)
 text(im,1225,165,'Покой',27,teal,True);text(im,1570,165,'Кулак',27,teal,True)
 text(im,35,1350,'Один и тот же исходный уровень геометрии. Размер проекции меняется без переключения LOD.',26)
 text(im,35,1405,'Левая кисть, одежда, обувь и волосы оставлены без изменений.',24,muted)
 save(im,8)
def movie(k):
 fps=30 if k==9 else 24
 ff=Path(sys.executable).parent/'Library/bin/ffmpeg.exe'
 proc=subprocess.Popen([ff,'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1480x896','-r',str(fps),'-i','-','-c:v','libx264','-threads','6','-pix_fmt','yuv420p','-crf','15','-movflags','+faststart',dest/files[k-1]],stdin=subprocess.PIPE)
 for i in range(360 if k==9 else 120):
  im=base(k,1480,896)
  if k==9:
   v=[0,2,3][i//120];j=i%120
   u=j*2 if j<40 else j-40
   f=min(u,80-u)
   desc=['Ладонь','Сбоку','Под углом'][i//120]+'    /    '+('Обычная скорость' if j<40 else 'Замедление вдвое')+'    /    '+str(f)+' из 40'
   pics=[shot(h,v,f) for h in [0,3]]
   labels=['До   /   004.6.1','После   /   вариант 3']
  else:
   desc='Оборот   /   %03d°'%(i*3)
   labels=['Расслабленная кисть','Сжатый кулак']
   pics=[]
   for f in [0,40]:
    raw=Image.open(src/f'rot{f}_{i}.png').convert('RGBA')
    pane=Image.new('RGB',raw.size,bg);pane.paste(raw,mask=raw.getchannel('A'));pics.append(pane)
  text(im,720,51,desc,25,muted)
  for col,pic in enumerate(pics):tile(im,pic,14+col*733,110,720,labels[col],teal if col else white)
  proc.stdin.write(im.tobytes())
 proc.stdin.close();assert proc.wait()==0
def verify():
 ff=Path(sys.executable).parent/'Library/bin/ffmpeg.exe'
 sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
 meta={'engine':'Blender Workbench, studio paint, 720x720, 237 mm ortho, AA 8. B right, matched views. No performance inference.',
       'cameras':cam,'sequence':'09: palm, side, diagonal; 40 frames regular then 80 half speed each; 10: 120 steps x 3 deg.','files':{}}
 for name in files[:-1]:
  f=dest/name
  x={'bytes':f.stat().st_size,'sha256':sha(f)}
  if f.suffix=='.png':
   with Image.open(f) as im:im.load();x['size']=im.size
  elif f.suffix=='.mp4':
   result=subprocess.check_output([ff,'-v','error','-xerror','-i',f,'-f','framemd5','-']).decode()
   seq=[v.split(',')[-1] for v in result.splitlines() if v and not v.startswith('#')]
   fps,count=(30,360) if name.startswith('09') else (24,120)
   assert len(seq)==count and all(x!=y for x,y in zip(seq,seq[1:]))
   x.update(decoded=len(seq),distinct=len(set(seq)),fps=fps,seconds=len(seq)/fps,size=[1480,896])
  else:assert read(f)['replay']
  meta['files'][name]=x
 (dest/'media.json').write_text(json.dumps(meta,indent=2))
 assert set(files)=={x.name for x in dest.iterdir()} and len(files)==12
 (t/'review_paths.txt').write_text(''.join(str((dest/f).resolve())+'\n' for f in files))
 (t/'review.sha256').write_text(''.join(sha(dest/f)+'  '+f+'\n' for f in files))
 for line in (t/'review.sha256').read_text().splitlines():
  digest,name=line.split('  ');assert digest==sha(dest/name)
 for name,spec in read(dest/'media.json')['files'].items():assert sha(dest/name)==spec['sha256']
 print('verified 12/12')
if __name__=='__main__':
 if 'still' in sys.argv:panels()
 if 'video' in sys.argv:movie(9);movie(10)
 if 'verify' in sys.argv:verify()
