"""One animated GLB donor, shared local tracks used by every profile."""
import struct,json,sys,hashlib
from pathlib import Path
from mathutils import Matrix

root=Path(sys.argv[-1])
def read(k):
    return json.loads((root/(k+'.json')).read_text())

bones=read('contract')['bones']
reg=read('registry')
frames=read('motion')['frames']
raw=(root/'godot/Bfitted.glb').read_bytes()
length=struct.unpack_from('<I',raw,12)[0]
doc=json.loads(raw[20:20+length])
buf=bytearray(raw[28+length:])
nodes={n['name']:i for i,n in enumerate(doc['nodes']) if 'name' in n}
doc['animations']=[]
conv=Matrix.Rotation(-1.57079632679,4,'X')
rest={n:conv@Matrix(b['rest']) for n,b in bones.items()}

def add(values,kind):
    flat=[x for v in values for x in v]
    data=struct.pack('<%df'%len(flat),*flat)
    doc['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=len(data)))
    buf.extend(data)
    acc=dict(bufferView=len(doc['bufferViews'])-1,componentType=5126,count=len(values),type=kind)
    if kind=='SCALAR':
        acc.update(min=[min(flat)],max=[max(flat)])
    doc['accessors'].append(acc)
    return len(doc['accessors'])-1

for name,spec in reg['clips'].items():
    poses=[{n:Matrix(c).transposed()@rest[n] for n,c in frames[k]['transforms'].items()} for k in spec['keys']]
    channels=[]
    samplers=[]
    clock=add([[i/reg['fps']] for i in range(len(poses))],'SCALAR')
    for n,b in bones.items():
        p=b['parent']
        mats=[m[p].inverted()@m[n] if p else m[n] for m in poses]
        qs=[]
        for m in mats:
            q=m.to_quaternion()
            if qs and qs[-1].dot(q)<0:
                q.negate()
            qs.append(q)
        for channel,values,kind in [('rotation',[[q.x,q.y,q.z,q.w] for q in qs],'VEC4'),
                                   ('translation',[m.translation for m in mats],'VEC3')]:
            if channel=='translation' and n!='pelvis':
                assert all((v-values[0]).length<1e-5 for v in values),(name,n,max((v-values[0]).length for v in values))
                continue
            channels.append(dict(sampler=len(samplers),target=dict(node=nodes[n],path=channel)))
            samplers.append(dict(input=clock,output=add(values,kind),interpolation='LINEAR'))
    doc['animations'].append(dict(name=name,channels=channels,samplers=samplers))
doc['buffers'][0]['byteLength']=len(buf)
meta=json.dumps(doc,separators=(',',':')).encode()
meta+=b' '*(-len(meta)%4)
out=struct.pack('<4sIII4s',b'glTF',2,28+len(buf)+len(meta),len(meta),b'JSON')+meta+struct.pack('<I4s',len(buf),b'BIN')+buf
(root/'godot/Library.glb').write_bytes(out)
print(len(out),hashlib.sha256(out).hexdigest())
