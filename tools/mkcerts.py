#!/usr/bin/env python3
"""mkcerts.py OUT FILE.crt... : packs PEM certificates (Mozilla's list of trusted authorities) as [length][DER]..."""
import base64, re, struct, sys
out = b""; n = 0
for f in sorted(sys.argv[2:]):
    for m in re.findall(r"-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----", open(f).read(), re.S): d = base64.b64decode(m); out += struct.pack("<I", len(d)) + d; n += 1
open(sys.argv[1], "wb").write(out); print(n, "certificates,", len(out), "bytes")
