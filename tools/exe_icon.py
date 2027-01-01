#!/usr/bin/env python3
"""The game's icon on the Windows game (Godot on Linux leaves its own there).

  exe_icon.py GAME.exe ICON.png

Every size of the icon is replaced in place by ours, as many bytes as before,
so nothing else in the file moves. Needs the Python modules pefile and Pillow.
"""
import io, struct, sys
import pefile
from PIL import Image

exe, png = sys.argv[1:3]
pe = pefile.PE(exe, fast_load=True)
pe.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY['IMAGE_DIRECTORY_ENTRY_RESOURCE']])
art = Image.open(png).convert('RGBA')
todo = []
for kind in pe.DIRECTORY_ENTRY_RESOURCE.entries:
    if kind.id == pefile.RESOURCE_TYPE['RT_ICON']:
        for e in kind.directory.entries:
            d = e.directory.entries[0].data.struct
            old = pe.get_data(d.OffsetToData, d.Size)
            todo.append((pe.get_offset_from_rva(d.OffsetToData), d.Size, old))
pe.close()
if len(todo) < 4:
    sys.exit('no icon found in ' + exe)
with open(exe, 'r+b') as f:
    for at, size, old in todo:
        if old[:4] == b'\x89PNG':
            w = Image.open(io.BytesIO(old)).width
            small = art.resize((w, w), Image.LANCZOS)
            for colors in (None, 256, 128, 64, 32):
                b = io.BytesIO()
                (small if colors is None else small.quantize(colors, method=Image.FASTOCTREE)).save(b, 'PNG', optimize=True)
                new = b.getvalue()
                if len(new) <= size:
                    break
            new += b'\0' * (size - len(new))
        else:
            w = struct.unpack('<i', old[4:8])[0]
            im = art.resize((w, w), Image.LANCZOS).transpose(Image.FLIP_TOP_BOTTOM)
            r, g, b, a = im.split()
            new = old[:40] + Image.merge('RGBA', (b, g, r, a)).tobytes()
            new += b'\0' * (size - len(new))
        if len(new) != size:
            sys.exit('the icon is too big for size %d' % w)
        f.seek(at)
        f.write(new)
print('icon: %d sizes' % len(todo))
