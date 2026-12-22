"""Assemble unretouched Godot captures and verify the review set."""
import sys,json,hashlib,csv,subprocess,math,statistics
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
d=Path(sys.argv[2]);t=d/'technical';out=d/'manual_review';src=d/'intermediate'
ff=Path(sys.executable).parent/'Library/bin/ffmpeg.exe'
names=['hand_diagnosis','hand_anatomy','hand_poses','grip_diameters','one_hand_weapons','tools_and_shields','two_hand_grips','independent_hands','motion_contacts','skeleton_gpu_comparison','lod_game_scale','performance_regressions','hand_motion','one_hand_motion','two_hand_motion','equipment_transitions','gpu_lod_motion']
files=[f'{i:02}_{name}.'+('png' if i<=12 else 'mp4') for i,name in enumerate(names,1)]+['summary.csv','resources.csv','grip_contacts.json','equipment_checks.json','checks.json','media.json']
plan=json.loads((t/'shots.json').read_text(encoding='utf8'))
titles=['Почему крепления недостаточно','Форма кисти  /  три телосложения','Библиотека поз  /  обе руки','Диаметр и обхват','Оружие  /  две стороны','Инструменты, щит и шар','Две руки на одном древке','Восемь состояний экипировки','Контакт в движении','Скелет и GPU  /  один ракурс','Детализация в игровом масштабе','Производительность и ограничения','От ладони к обхвату','Одна рука  /  оружие и инструменты','Ведущая и поддерживающая руки','Подъём, снятие и смена','Скелет, GPU и группа']
notes=['Вверху пальцы сохраняют позу клипа. Внизу обхват зависит от диаметра. Изменена и диагностическая рукоять.',
'Молот 40 мм. В каждой паре слева исходное крепление, справа профиль. Сетка и веса сохранены.',
'R — правая, L — левая. В кулаке есть пересечение большого и среднего пальцев.',
'Ладонь, тыл и вид сбоку. На 15 мм пересекаются большой и указательный пальцы.',
'Верхние два ряда — руки крупно, нижние — общий вид. R — правая, L — левая.',
'Щит с поперечинами и ручкой. Шар диаметром 100 мм удерживается всей кистью.',
'Буква обозначает ведущую руку. Ряды — верхний, нижний и смешанный хват. Проверьте сгиб локтей.',
'Три последних кадра — щит с мечом и два варианта единственного двуручного предмета.',
'Слева направо — фазы клипа. В начале подъёма шар неподвижен и может быть вне кадра.',
'Столбцы — исходный вариант, скелет с профилем, GPU с профилем. Сравните пальцы и запястье.',
'Наверху увеличенная кисть. Ниже натуральный размер при просмотре 1:1, тот же кадр с посохом.',
'Godot Compatibility  /  RTX 4090  /  1280 × 1280  /  без игровой симуляции']
bg='#101f30';ink='#eff5fa';teal='#67e3cb';muted='#c4d2e0';orange='#ffb577'
def label(img,x,y,s,size=24,color=ink,bold=False,width=9999):
 dr=ImageDraw.Draw(img)
 while True:
  font=ImageFont.truetype('C:/Windows/Fonts/'+('segoeuib' if bold else 'segoeui')+'.ttf',size)
  if dr.textlength(s,font=font)<=width or size<13:break
  size-=1
 dr.text((x,y),s,font=font,fill=color)
def head(i,w,h):
 canvas=Image.new('RGB',(w,h),bg)
 label(canvas,30,16,'LIVING WORLD     /     004.6.1      +      GODOT 4     /     %02d'%i,18,teal,True)
 label(canvas,28,40,titles[i-1],38,ink,True)
 if i<=12:label(canvas,30,98,notes[i-1],23,muted,width=w-60)
 return canvas
def pic(code):return Image.open(src/(str(code)+'.png')).convert('RGB')
def caption(code):
 z=plan['shots'][str(code)]
 words={'walk':'Шаг','run':'Бег','use':'Взмах','bar':'Верхний','mixed':'Смешанный','under':'Нижний','down':'Приседание','up':'Подъём','pickup':'Подбор','crowd':'Группа','ref':'Скелет','gpu':'GPU'}
 return ' '.join(words.get(k,k) for k in z['title'].split())
def stills():
 for i in range(1,12):
  cols,keys=plan['pages'][str(i)]
  size={3:300,4:365,9:360}.get(i,425 if cols==4 else 540)
  w=48+(size+12)*cols
  canvas=head(i,w,152+math.ceil(len(keys)/cols)*(size+55)+(335 if i==11 else 0))
  for j,code in enumerate(keys):
   x=30+(j%cols)*(size+12);y=145+(j//cols)*(size+55)
   canvas.paste(pic(code).resize((size,size),Image.Resampling.LANCZOS),(x,y))
   label(canvas,x+3,y+size+5,caption(code),24,teal if j%2 else ink,True,size-8)
  if i==11:
   for j,code in enumerate(keys[4:]):
    im=pic(code)
    # Determine actual character height from the non-background scanlines.
    from PIL import ImageChops
    bounds=ImageChops.difference(im,Image.new('RGB',im.size,im.getpixel((0,0)))).getbbox()
    x=34+j*(size+12)
    for h in [256,128,64,32,16]:
     frame=im.crop(bounds)
     b=round(frame.width*h/frame.height)
     frame=frame.resize((b,h),Image.Resampling.LANCZOS)
     canvas.paste(frame,(x,canvas.height-59-h))
     label(canvas,x,canvas.height-49,str(h),16,muted)
     x+=max(b,25)+6
  canvas.save(out/files[i-1])
 canvas=head(12,1580,920)
 rows=list(csv.DictReader((out/'summary.csv').open()))
 for j,s in enumerate(['NPC','FPS до','FPS после','GPU до, мс','GPU после, мс','P95 после, мс']):
  label(canvas,36+j*248,156,s,24,teal,True)
 for j,n in enumerate([1,100,500,1000,2000,10000]):
  def avg(field,mode='after'):return statistics.mean(float(v[field]) for v in rows if v['series']=='technical' and int(v['n'])==n and v['mode']==mode)
  vals=[str(n)]+['%.2f'%v for v in [avg('fps','before'),avg('fps'),avg('gpu_ms','before'),avg('gpu_ms'),avg('p95')]]
  y=206+j*60
  for k,v in enumerate(vals):label(canvas,36+k*248,y,v,27,orange if k==2 and j in [3,4] else ink,True)
 for j,line in enumerate(['Повторная серия, три прогона. 10 000 — один контроль на LOD3. Около 120 FPS действует ограничение.',
 'При 1 000 и 2 000 NPC потери выше 5%. Количество групп при 1 000 NPC осталось равным 134.',
 'Общая таблица кистей +48 КиБ. BAT 878 688 байт. Дополнительных форм и костей нет.',
 'Blender: растяжение 39/39. Без пересечений пальцев 33/39. Отказы — кулак и 15 мм на A/B/C.',
 'Проверка креплений с допуском 0,2 мм не оценивает художественное качество.']):
  label(canvas,34,610+j*54,line,24,orange if j in (1,3) else muted,width=1510)
 canvas.save(out/files[11])
def videos():
 for n,seq in plan['movies'].items():
  i=int(n);width=1440 if i==17 else 1280;size=width//len(seq[0]);h=size+182
  path=out/files[i-1]
  proc=subprocess.Popen([ff,'-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{width}x{h}','-r','16','-i','-','-c:v','libx264','-threads','6','-pix_fmt','yuv420p','-crf','16','-movflags','+faststart',path],stdin=subprocess.PIPE)
  for j,ids in enumerate(seq):
   im=head(i,width,h)
   for col,code in enumerate(ids):
    im.paste(pic(code).resize((size,size),Image.Resampling.LANCZOS),(col*size,102))
    text=caption(code)
    if i==17 and col==0:text='Скелет · исходная сетка'
    if i==17 and col==2:text='16 NPC · разные фазы'
    label(im,18+col*size,h-77,text,24,teal,True)
   label(im,18,h-41,'Покадровая съёмка   /   16 кадров/с   /   монтаж диагностических клипов   /   кадр %03d из %03d'%(j+1,len(seq)),19,muted)
   proc.stdin.write(im.tobytes())
  proc.stdin.close()
  assert proc.wait()==0
  print(path,len(seq))
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def verify():
 meta={}
 for name in files[:-1]:
  f=out/name;z={'bytes':f.stat().st_size,'sha256':sha(f)}
  if f.suffix=='.png':
   with Image.open(f) as im:im.load();z['size']=im.size
  elif f.suffix=='.mp4':
   result=subprocess.check_output([ff,'-v','error','-xerror','-i',f,'-f','framemd5','-']).decode()
   frames=[v.split(',')[-1] for v in result.splitlines() if v and not v.startswith('#')]
   assert len(frames)==len(plan['movies'][str(int(name[:2]))]) and len(set(frames))>1
   z.update(decoded=len(frames),distinct=len(set(frames)),fps=16,seconds=len(frames)/16)
  elif f.suffix=='.json':assert json.loads(f.read_text(encoding='utf8'))
  else:
   rows=list(csv.DictReader(f.open()));assert len(rows)==64 and all(None not in x.values() for x in rows)
  meta[name]=z
 (out/files[-1]).write_text(json.dumps(dict(capture='Godot Compatibility, 640x640 orthographic tiles, frame-by-frame, not benchmark',files=meta),indent=2))
 assert set(files)=={x.name for x in out.iterdir()} and len(files)==23
 (t/'review_paths.txt').write_text(''.join(str((out/f).resolve())+'\n' for f in files))
 (t/'review.sha256').write_text(''.join(sha(out/f)+'  '+f+'\n' for f in files))
 assert all(Path(line).exists() for line in (t/'review_paths.txt').read_text().splitlines())
 for line in (t/'review.sha256').read_text().splitlines():
  digest,name=line.split('  ');assert digest==sha(out/name)
 print('Verified 23/23')
if __name__=='__main__':
 if 'still' in sys.argv:stills()
 if 'video' in sys.argv:videos()
 if 'verify' in sys.argv:verify()
