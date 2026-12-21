"""Hand review plates and complete motion sequences from Godot frames."""
import json,sys,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageChops
r,ff=map(Path,sys.argv[1:])
out=r/'review'
old=r.parent.parent/'ART-PIPE-004.2/verified'
reg=json.loads((r/'registry.json').read_text())['clips']
def label(im,x,y,s,size=20):
    ImageDraw.Draw(im).text((x,y),s,font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',size),fill='white')
def load(tag):
    root=old if tag.startswith('old/') else r
    return Image.open(root/'frames'/(tag.removeprefix('old/')+'.png')).convert('RGB')
def row(title,tags,cols=3,width=384):
    im=Image.new('RGB',(cols*width,44+(width+40)*((len(tags)+cols-1)//cols)),'#182539')
    label(im,12,5,title,23)
    for i,(tag,s) in enumerate(tags):
        x,y=i%cols*width,44+i//cols*(width+40)
        im.paste(load(tag).resize((width,width),Image.Resampling.LANCZOS),(x,y))
        label(im,x+8,y+width+4,s,17)
    return im
poses=dict(relaxed='Расслабленная',fist='Кулак',power_grip='Силовой хват',precision_grip='Точный хват',open_palm='Открытая ладонь',spherical_grip='Округлый предмет')
props=dict(thin='Ø 28 мм',thick='Ø 46 мм',box='Брусок',orb='Шар Ø 64 мм')
row('01   /   Сверху 004.2 · снизу перенос CMU',[(prefix+'Bfitted_'+key+'side',key) for prefix in ['old/',''] for key in ['walk_6','run_2','down_12','pickup_24']],4,410).save(out/'01_motion_comparison.png')
row('09   /   Godot 45°/35° · сверху 004.2',[(prefix+'B'+name+'_walk_12',name) for prefix in ['old/',''] for name in ['fitted','tunic','skirt','cloak']],4,384).save(out/'09_godot.png')
row('03   /   Профиль B · правая кисть', [('demo_'+k+'0near',s) for k,s in poses.items()],3,450).save(out/'03_hand_poses.png')
props={'thin':'Ø28','check32':'Ø32*','medium':'Ø37','check42':'Ø42*','thick':'Ø46','box':'Брусок','orb':'Шар Ø64'}
views=[('near','Правая'),('palm','Правая · снизу'),('thumb','Правая · сверху'),('left','Левая'),('lpalm','Левая · снизу'),('lthumb','Левая · сверху')]
row('04   /   Профиль B · обе кисти', [('demo_'+k+'0'+side,l+' · '+v) for side,l in views for k,v in props.items()],7,300).save(out/'04_adaptive_grip.png')
row('05   /   Правая ведёт · левая поддерживает',[(k+'_12'+side,title+' · '+l) for k,title in [('bar','Сверху'),('under','Снизу'),('mixed','Смешанный')] for side,l in views],6,325).save(out/'05_twohand_grip.png')
for i,name,title,keys in [
    (6,'wrists','Запястье',['pickup_16near','pickup_24near','bar_12near','use_15near']),
    (2,'shoulders','Плечо',['Cfitted_armsR12','Cfitted_raise120','Bfitted_cross08','Afitted_elbow']),
    (7,'clothing','Ткань',['Bloose_walk_6side','Bloose_run_2side','Bloose_pickup_24side','Btunic_pickup_16side'])]:
    row(f'{i:02}   /   {title} · сверху 004.2, снизу 004.3',[(prefix+key,key) for prefix in ['old/',''] for key in keys],4,432).save(out/f'{i:02}_{name}.png')
row('08   /   A, B, C',[(p+'fitted_'+k+'front',p+' · '+k) for k in ['walk_6','run_2','pickup_16','bar_12','under_12','mixed_12'] for p in 'ABC'],3,350).save(out/'08_profiles.png')
im=Image.new('RGB',(1160,550),'#182539')
label(im,10,5,'10   /   Godot Compatibility · 45°/35° · смотреть при 100%')
for i,c in enumerate(['fitted','tunic','skirt','cloak']):
    pic=load('B'+c+'_walk_12')
    pic=pic.crop(ImageChops.difference(pic,Image.new('RGB',pic.size,pic.getpixel((0,0)))).getbbox())
    for y,h in [(40,64),(116,128),(256,256)]:
        tile=pic.resize((round(pic.width*h/pic.height),h),Image.Resampling.LANCZOS)
        im.paste(tile,(135+i*275-tile.width//2,y))
        label(im,4,y,str(h),16)
    label(im,70+i*275,515,['Жилет','Туника','Юбка','Плащ'][i])
im.save(out/'10_scale.png')
report={}
def seq(name):
    return reg[name]['keys'][:-1]
def video(name,title,keys,mode='body'):
    path=out/(name+'.mp4')
    args=[str(ff),'-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1280x404','-r','24','-i','-','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart',str(path)]
    proc=subprocess.Popen(args,stdin=subprocess.PIPE)
    for key in keys:
        if mode=='body':
            tags=[(prefix+'Bfitted_'+key+side,version+' · '+caption) for prefix,version in [('old/','004.2'),('','004.3')] for side,caption in [('front','фас'),('side','сбоку')]]
            if name in ('15_pickup','16_grips'):
                tags[1]=( 'old/'+key+'near','004.2 · кисть')
                tags[3]=(key+'near','004.3 · кисть')
        else:
            tags=[(prefix+'B'+c+'_'+key+'side',version+' · '+caption) for prefix,version in [('old/','004.2'),('','004.3')] for c,caption in [('loose','повязка'),('tunic','туника')]]
        proc.stdin.write(row(title+'   /   '+key,tags,4,320).tobytes())
    proc.stdin.close()
    assert proc.wait()==0
    decoded=subprocess.check_output([str(ff),'-v','error','-xerror','-i',str(path),'-f','framemd5','-'])
    rows=[s for s in decoded.splitlines() if not s.startswith(b'#')]
    assert len(rows)==len(keys) and len({s.split(b',')[-1] for s in rows})>5
    report[name]=dict(frames=len(keys),seconds=len(keys)/24,order=keys)
for name,k,title,n in [('11_idle','idle','Стойка',2),('12_walk','walk','Ходьба',5),('13_run','run','Бег',6),
                        ('14_crouch','down','Приседание и подъём',2)]:
    video(name,title,(seq(k) if k!='down' else seq(k)+seq('crouch')+seq('up'))*n)
video('15_pickup','Подбор без возврата',reg['pickup']['keys'])
video('16_grips','Действие · сверху · снизу · смешанный',seq('use')+seq('bar')+seq('under')+seq('mixed'))
video('17_clothing','Проверка одежды',seq('walk')*2+seq('run')*3+seq('down')+seq('up')+seq('pickup'),'layers')
keys=[]
for a,b in [('idle','walk'),('walk','run'),('run','walk'),('walk','idle')]:
    keys+=seq(a)[:-8]+seq(a+'To'+b)
video('18_transitions','Смена темпа',keys+seq('idle')[:24],'layers')
(r/'videos.json').write_text(json.dumps(report,indent=2))
