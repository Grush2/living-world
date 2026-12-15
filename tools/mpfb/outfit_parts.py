"""Визуальный состав единого комплекта. Параметр visible относится только к головному убору."""
def resolve(catalog,recipe,visible=True):
    item=catalog['sets'][recipe['outfit']]
    if (recipe['profile'] not in catalog['profiles'] or recipe['family']!=catalog['family']
        or recipe['contract']!=catalog['contract'] or recipe['versions']['palette'] not in catalog['palette']
        or recipe['shoes']!=item['shoes'] or recipe['versions']['outfit']!=1):
        raise ValueError(recipe)
    parts=[item.get('mask') or 'Fixed','Features','EyeMesh',item['main']]
    parts.extend(item[k] for k in ('shoe_mesh','belt') if k in item)
    cap=item.get('headgear',catalog['headgear']) if visible else None
    mode=item.get('hair',catalog['hair']) if cap else 'show'
    if cap:
        parts.append(cap)
    hair={'show':'Hair','hide':None,'short':item.get('short_mesh')}[mode]
    if mode=='short' and not hair:
        raise ValueError('Нет совместимой причёски')
    if hair:
        parts.append(hair)
    return parts
