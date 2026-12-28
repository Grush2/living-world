from poses_a3 import *
import csv
def protocol():
 link='https://github.com/microsoft/MixedRealityToolkit-Unity/blob/e7493cf545afce860356ecc6644c81340c3d5e8f/'
 poses=link+'Assets/MRTK/Core/Providers/InputSimulation/ArticulatedHandPoses/'
 refs=dict(source='Microsoft Corporation MRTK Unity 2.8.3, MIT',license_url=link+'LICENSE.md',notice=(out/'archive/LICENSE.md').read_text(),rights='MIT с сохранением уведомления для коммерческого использования, изменений и распространения в игре или публично. В репозитории нет копий входных JSON.',poses={q:dict(url=poses+'ArticulatedHandPose_'+q+'.json',sha256=sha((out/'archive'/(q+'.json')).read_bytes())) for q in ['Flat','Grab','Open']},scope='Симуляционные JSON с координатами суставов. Нет сетки, непрерывного движения или подтверждения mocap. Flat — раскрытие. Open исключена из переноса из-за сгиба трёх пальцев. Grab — ориентир захвата, не подтверждённый кулак. Покой, переходы и цилиндр 35 мм реконструированы. 15 направлений в локальной системе ладони. Перенос в Blender и Godot через собственную таблицу.',research={
 'sequence':'https://pubmed.ncbi.nlm.nih.gov/9888684/','index coupling':'https://pubmed.ncbi.nlm.nih.gov/8543884/','trajectory':'https://pubmed.ncbi.nlm.nih.gov/8770752/','cylinder 10/60/120 mm, no direct 35 mm measurement':'https://pmc.ncbi.nlm.nih.gov/articles/PMC6339738/','thumb':'https://yourhealth.leicestershospitals.nhs.uk/library/csi/therapies/occupational-therapy/666-rheumatology-general-hand-exercises/file'},
 alternatives=[
 ['MANO','MPI','https://mano.is.tue.mpg.de/license.html','Параметрическая модель, позы и сетка. Для коммерческой работы нужно отдельное разрешение. Цена по запросу. Не переносили.'],
 ['GRAB','Taheri et al.','https://github.com/otaheri/GRAB/blob/master/LICENSE','Mocap с предметами, NPZ. Исследовательские права на данные и код не позволяют использовать в коммерческой игре. Не загружали.'],
 ['Auto-Rig Pro Full','Artell','https://superhivemarket.com/products/auto-rig-pro/','50 USD, GPL, Blender Remap, FBX/glTF. Риг и перенос без гарантированной библиотеки поз или сетки. Права на входные модели отдельные.'],
 ['VR / FPS Cartoon Hands Pack','Gear Worx Productions','https://assetstore.unity.com/packages/3d/characters/vr-fps-cartoon-hands-pack-114114','15 USD, 1.1, Standard Unity Asset Store EULA, Extension Asset. Риг и анимации Fist/Grab. Экспорт из Unity и качество стилизованной сетки проверить. Не распространять исходники.'],
 ['Essential Handkey Motion Pack','Reallusion','https://www.reallusion.com/contentstore/pack/iclone/3d-animation/essential-handkey-motion-pack','202 rlMotion, 385 USD, в карточке также 231 USD. Наличие целевых хватов и права на экспорт и встраивание проверить отдельно. Не распространять исходники.']],
 policies=['https://unity.com/legal/as-terms','https://www.reallusion.com/ContentStore/Royalty_Free/'],limitations='Сторонние альтернативы не тестировались. Если версия, авторство или условия изменений не определены, допуск не выдан. Научные источники использованы для анализа, изображения и данные из статей не распространяются.')
 write(dest/'references.json',refs)
 d=json.loads((base/'manual_review/decision_matrix.json').read_text(encoding='utf8'))
 variants={'Исходная':d['variants']['old'],'A v3':d['variants']['v3'],'A2 A':d['variants']['A']}
 rows=list(csv.DictReader(open(dest/'resources.csv',encoding='utf-8-sig')))
 loss={}
 for n in ['1','100','500','1000','2000']:
  oldfps,fps=[np.mean([float(r['fps']) for r in rows if r['count']==n and r['tag']==key]) for key in ['old','X']]
  loss[n]=float((1-fps/oldfps)*100)
 for i,k in enumerate(['T','U','X']):
  scores=[[1,None,5,None,7,6],[3,None,5,None,6,6],[3,6 if max(loss.values())<5 else 4,5,7,6,6]][i]
  variants['A3 · '+str(i+1)]=dict(scores=scores,total=None if None in scores else round(sum(x*y for x,y in zip(scores,d['weights']))/10,2),
   basis=[['Глубокое проникновение','Ближе к ладони, потеря объёма','Меньше проникновение в конце, зазор до ладони'][i],'Сопоставимые серии только для третьей итерации','Единая карта направлений, проверена одна кисть','BAT испытан только для третьей итерации','Сетка сохранена, калибровка требует времени','Простой скелет, нужны профильные поправки'],
   gates=dict(license=True,anatomy=False,collision=False,smooth_coordinates=True,gpu=True if i==2 else None,scaling=None),eligible=False)
 write(dest/'decision_matrix.json',dict(criteria=d['criteria'],weights=d['weights'],variants=variants,approved=False,loss_pct=loss,production=None,comparison='Первые три оценки исторические. Неизмеренные критерии не заполнялись. A3 · 3 используется только для технического сравнения.'))

