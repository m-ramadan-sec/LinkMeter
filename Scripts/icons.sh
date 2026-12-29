#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift Scripts/Icon.swift
iconutil -c icns Assets/LinkMeter.iconset
cp Assets/LinkMeter.iconset/icon_256x256.png docs/icon.png
python3 - <<'PY'
import struct,pathlib
root=pathlib.Path('Assets/LinkMeter.iconset')
sizes=[16,32,64,128,256]
raw=[(root/('icon_32x32@2x.png' if n==64 else f'icon_{n}x{n}.png')).read_bytes() for n in sizes]
ico=struct.pack('<HHH',0,1,len(sizes))
offset=6+16*len(sizes)
for n,png in zip(sizes,raw):
    ico+=struct.pack('<BBBBHHII',n%256,n%256,0,0,1,32,len(png),offset)
    offset+=len(png)
pathlib.Path('Windows/App/LinkMeter.ico').write_bytes(ico+b''.join(raw))
PY
