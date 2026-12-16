"""Материалы ручной проверки посадки и слоёв 003.5."""
import json,struct,hashlib

def geometry(file):
    buf=file.read_bytes()
    end=20+struct.unpack_from('<I',buf,12)[0]
    doc=json.loads(buf[20:end])
    def digest(index):
        accessor=doc['accessors'][index]
        view=doc['bufferViews'][accessor['bufferView']]
        start=end+8+view.get('byteOffset',0)
        return hashlib.sha256(buf[start:start+view['byteLength']]).hexdigest()
    result={}
    for node in doc['nodes']:
        if 'mesh' in node:
            p=doc['meshes'][node['mesh']]['primitives'][0]
            result[node['name']]=[digest(p['indices'])]+[digest(p['attributes'][k]) for k in ('POSITION','JOINTS_0','WEIGHTS_0')]
    return result

def regression_checks(root,base,tests):
    for p in 'ABC':
        for outfit in ('01','04'):
            name=p+outfit+'.glb'
            tests[name+' archive']=(base/'build'/name).read_bytes()==(root.parent/'MPFB-003.1/build'/name).read_bytes()
        for k in ('fitted','loose','skirt','tunic','cloak','hat'):
            name=p+k+'.glb'
            a,b=[geometry(folder/name) for folder in (root/'backup',root/'godot')]
            for part in ('Fixed','Leather','Hair','Vest','Wrap','Cord','Cap'):
                if part in a:
                    tests[name+' unchanged '+part]=a[part]==b.get(part)

def sheets(sheet,pic,cats,poses,pair):
    versions=[('old','До'),('','После')]
    clothes=('tunic','skirt','cloak')
    for name,title,parts in [('02_waist_fit','Талия',('skirt','tunic')),('03_cloak_shoulders','Плечи',('cloak',))]:
        sheet(name,title+' / B / слева 003.4, справа 003.5',[
            (cats[k]+' · '+v+' · '+side,pic(pre+'B'+k+'_referencezone'+str(a)))
            for k in parts for a,side in [(0,'Спереди'),(90,'Сбоку'),(180,'Сзади'),(270,'Сверху')]
            for pre,v in versions],4,390)
    for i,k in enumerate(clothes,4):
        sheet('0%d_%s_before_after'%(i,k),cats[k]+' / B',sum([pair(k,key) for key in ('reference','walk00','rise06','knee_up5')],[]),2,415)
    sheet('07_layering','Один плащ / B / нижние слои',[
        (t+' · '+v,pic('Bcloak_'+key+part)) for key,t in [('reference','Покой'),('rise06','Присед'),('walk00','Шаг'),('novel018','Контроль')]
        for part,v in [('wrap','Повязка'),('tunic','Туника'),('skirt','Верх и юбка')]],3,385)
    hair=[('hat','Пряди'),('crop','Короткая')]
    sheet('08_hairstyles','Причёски без головного убора / B',[
        (h+' · '+v+' · '+poses[key],pic(pre+'B'+k+'_'+key+'off'))
        for key in ('reference','head') for k,h in hair for pre,v in versions],4,365)
    sheet('09_headwear','Мягкая шапка / B / видимость и восстановление',[
        (h+' · '+v+' · '+t,pic(pre+'B'+k+'_reference'+mode)) for k,h in hair for pre,v in versions
        for mode,t in [('short','Часть'),('hide','Скрыты'),('off','Снято')]],3,400)
    sheet('10_profiles','Посадка / A, B, C',[(p+' · '+cats[k]+' · '+poses[key],pic(p+k+'_'+key))
        for key in ('reference','rise06') for k in clothes for p in 'ABC'],3,315)
    sheet('11_holdout','Контроль / B / смешанные движения вне базиса',[
        (cats[k]+' · '+str(i)+' · '+view,pic('B'+k+'_novel%03d'%i+s))
        for i in [6,14,22,30] for s,view in [('','Диагональ'),('alt','Сбоку')] for k in clothes],3,310)
