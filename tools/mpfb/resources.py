"""Fetch only required CC0 files using the central directory and verified ZIP CRCs."""
import io, json, zipfile, subprocess, sys, hashlib
from pathlib import Path

url = 'https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip'
source = Path(sys.argv[1]) / 'source'
size = 280737770
data = io.BytesIO()
records = {}

def fetch(start, end):
    chunk = subprocess.check_output(['curl.exe', '-fsSL', '--range', f'{start}-{end}',
                                     '--max-filesize', str(end-start+1), url])
    assert len(chunk) == end-start+1
    records[str(start)] = [len(chunk), hashlib.sha256(chunk).hexdigest()]
    data.seek(start)
    data.write(chunk)

fetch(size-100000, size-1)
with zipfile.ZipFile(data) as archive:
    for folder, suffixes in [('eyes/low-poly/', ('.mhclo','.obj')),
                             ('eyes/materials/', ('/brown_eye.png',)),
                             ('proxymeshes/male1591/', ('.proxy','.obj')),
                             ('clothes/male_casualsuit01/', ('.mhclo','.obj'))]:
        for entry in archive.infolist():
            if entry.filename.startswith(folder) and entry.filename.endswith(suffixes):
                if entry.header_offset < size-100000:
                    fetch(entry.header_offset, entry.header_offset + entry.compress_size + 256)
                target = source / entry.filename
                assert source.resolve() in target.resolve().parents
                payload = archive.read(entry)
                target.parent.mkdir(parents=True, exist_ok=True)
                if target.exists():
                    assert target.read_bytes() == payload
                else:
                    target.write_bytes(payload)
(source/'ranges.json').write_text(json.dumps(dict(url=url, ranges=records), indent=2))

