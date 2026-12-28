#!/usr/bin/env python3
"""Adapt the unmodified AOSP java.lang sources (framework/aosp) to the SansasOS virtual machine.
Usage: patch.py OUTDIR  - writes the adapted copies there."""
import os, re, shutil, sys
here = os.path.dirname(os.path.abspath(__file__)); out = sys.argv[1]
shutil.rmtree(out, ignore_errors=True); shutil.copytree(os.path.join(here, "aosp"), out)
for d, _, fs in os.walk(os.path.join(here, "src")):                       # our own classes win
    for f in fs:
        t = os.path.join(out, os.path.relpath(os.path.join(d, f), os.path.join(here, "src"))); os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy(os.path.join(d, f), t)
def edit(name, fn):
    p = os.path.join(out, name); s = open(p, encoding="utf8").read(); n = fn(s); assert n != s, name; open(p, "w", encoding="utf8").write(n)
def body(s, head, new):                                                    # replace the body of the method that starts with `head`
    i = s.index(head); j = s.index("{", i + len(head) - 1 if head.endswith("{") else i); d = 0; k = j
    while True:
        d += {"{": 1, "}": -1}.get(s[k], 0); k += 1
        if d == 0: return s[:j] + new + s[k:]
def string(s):
    s = s.replace("    private final int count;\n", "    private final char[] value;\n    private final int count;\n", 1)
    own = "{ String s = %s; value = s.value; count = s.count; }"
    for head, e in [("public String() {", 'StringFactory.newEmptyString()'), ("public String(byte[] data) {", "StringFactory.newStringFromBytes(data)"), ("public String(byte[] data, int high) {", "StringFactory.newStringFromBytes(data, high)"),
                    ("public String(byte[] data, int offset, int byteCount) {", "StringFactory.newStringFromBytes(data, offset, byteCount)"), ("public String(byte[] data, int high, int offset, int byteCount) {", "StringFactory.newStringFromBytes(data, high, offset, byteCount)"),
                    ("public String(byte[] data, int offset, int byteCount, String charsetName) throws UnsupportedEncodingException {", "StringFactory.newStringFromBytes(data, offset, byteCount, charsetName)"), ("public String(byte[] data, String charsetName) throws UnsupportedEncodingException {", "StringFactory.newStringFromBytes(data, charsetName)"),
                    ("public String(byte[] data, int offset, int byteCount, Charset charset) {", "StringFactory.newStringFromBytes(data, offset, byteCount, charset)"), ("public String(byte[] data, Charset charset) {", "StringFactory.newStringFromBytes(data, charset)"),
                    ("public String(char[] data) {", "StringFactory.newStringFromChars(data)"), ("public String(char[] data, int offset, int charCount) {", "StringFactory.newStringFromChars(data, offset, charCount)"), ("String(int offset, int charCount, char[] chars) {", "StringFactory.newStringFromChars(offset, charCount, chars)"),
                    ("public String(StringBuffer stringBuffer) {", "StringFactory.newStringFromStringBuffer(stringBuffer)"), ("public String(int[] codePoints, int offset, int count) {", "StringFactory.newStringFromCodePoints(codePoints, offset, count)"), ("public String(StringBuilder stringBuilder) {", "StringFactory.newStringFromStringBuilder(stringBuilder)")]:
        s = body(s, head, (own % e).replace("; count = s.count", "; this.count = s.count") if "int count)" in head else own % e)
    s = body(s, "public String(String toCopy) {", "{ value = toCopy.value; count = toCopy.count; hashCode = toCopy.hashCode; }")
    s = re.sub(r"@Override public boolean equals\(Object other\) \{", "@Override public native boolean equals(Object other);\n    private boolean equalsOld(Object other) {", s, count=1)
    s = re.sub(r"@Override public int hashCode\(\) \{", "@Override public native int hashCode();\n    private int hashOld() {", s, count=1)
    return s
edit("java/lang/String.java", string)
edit("java/lang/Package.java", lambda s: re.sub(r"public static Package getPackage\(String packageName\) \{.*?\n    \}\n", "public static Package getPackage(String packageName) { return ClassLoader.getSystemClassLoader().packageFor(packageName); }\n", re.sub(r"public static Package\[\] getPackages\(\) \{.*?\n    \}\n", "public static Package[] getPackages() { return new Package[0]; }\n", s, count=1, flags=re.S), count=1, flags=re.S).replace("import dalvik.system.VMStack;\n", ""))
