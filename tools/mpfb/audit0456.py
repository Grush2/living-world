"""Run 004.5.4's unchanged BVH/stretch tests with a fourth index map."""
from pathlib import Path
import sys
q=Path(sys.argv[-1])
src=Path(__file__).with_name('audit0454.py').read_text(encoding='utf-8-sig')
src=src.replace('out=Path(sys.argv[-1])','out=q/"technical"').replace('out.parent/"individuality_review"','q.parent/"individuality_review"')
src=src.replace('for level in [1,2]:','for level in [1,2,3]:\n        source_dir=out if level==3 else q.parent/"lod_review"/"technical"').replace('out/(assets','source_dir/(assets')
src=src.replace('::3','::4').replace('range(3):','range(4):')
exec(compile(src,'audit0454.py','exec'))
old=json.loads((q.parent/'lod_review/technical/stress.json').read_text())
assert [r for r in rows if r[3]<3]==old
print('MATCH',len(old))
