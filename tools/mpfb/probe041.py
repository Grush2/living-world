"""Dry run over immutable 004 assets before rebuilding dependent panels."""
import sys,json
from pathlib import Path
import bpy
from mathutils import Matrix
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
import clips004,contacts041

base,old,out=map(Path,sys.argv[-3:])
bpy.ops.wm.open_mainfile(filepath=str(base/'loose/dropBbase.blend'),use_scripts=False)
rig=bpy.data.objects['Human.rig']
frames={}
contract=contacts041.read(old/'contract.json')
reg=clips004.build(rig,Matrix.Rotation(-1.57079632679,4,'X'),frames,{},contract,True)
for name,data in [('registry',reg),('motion',dict(frames=frames)),('contract',contract)]:
    (out/(name+'.json')).write_text(json.dumps(data))
contacts041.inspect(out,out,'C',old)
