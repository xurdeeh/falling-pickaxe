"""Append only three package-visibility query intents to a stock binary Android manifest.

Non-Gradle Godot exports supply a compiled AXML template. Keep the existing string indices,
resource IDs and XML nodes intact; do not reconstruct the manifest from a textual dump.
Fail on unknown formats or conflicting existing queries rather than widening visibility.
"""
import struct

NONE = 0xffffffff
NS = "http://schemas.android.com/apk/res/android"
A = "android.intent.action."
Q = ((A + "INSTALL_PACKAGE", "content", "application/vnd.android.package-archive"),
     (A + "VIEW", "content", "application/vnd.android.package-archive"),
     ("android.settings.MANAGE_UNKNOWN_APP_SOURCES", "package", None))
IDS = {"name": 0x01010003, "mimeType": 0x01010026, "scheme": 0x01010027}


def _chunks(data):
    pos = 8
    while pos < len(data):
        kind, head, size = struct.unpack_from("<HHI", data, pos)
        if head < 8 or size < head or size % 4 or pos + size > len(data):
            raise ValueError("Malformed Android manifest chunk")
        yield kind, data[pos:pos+size]
        pos += size
    if pos != len(data):
        raise ValueError("Truncated Android manifest")


def add_queries(data):
    if struct.unpack_from("<HHI", data, 0) != (3, 8, len(data)):
        raise ValueError("Not a binary XML document")
    chunks = list(_chunks(data))
    if [x[0] for x in chunks[:2]] != [1, 0x180]:
        raise ValueError("Unsupported Android string/resource map")
    pool = chunks[0][1]
    head = struct.unpack_from("<H", pool, 2)[0]
    count, styles, flags, strings_at, styles_at = struct.unpack_from("<IIIII", pool, 8)
    if head != 28 or styles or styles_at or strings_at != 28 + 4*count:
        raise ValueError("Unsupported styled or extended manifest strings")
    offsets = list(struct.unpack_from("<%dI" % count, pool, head))
    blob = bytearray(pool[strings_at:])
    utf8 = bool(flags & 0x100)

    def decode(off):
        if utf8:
            def length(i):
                n = blob[i]
                return (((n & 127) << 8) | blob[i+1], i+2) if n & 128 else (n,i+1)
            _, pos = length(off)
            n, pos = length(pos)
            return bytes(blob[pos:pos+n]).decode("utf8")
        n = struct.unpack_from("<H", blob, off)[0]; pos = off + 2
        if n & 0x8000:
            n = ((n & 0x7fff) << 16) | struct.unpack_from("<H", blob, pos)[0]; pos += 2
        return bytes(blob[pos:pos+2*n]).decode("utf-16le")

    names = [decode(i) for i in offsets]
    res = chunks[1][1]
    ids = list(struct.unpack_from("<%dI" % ((len(res)-8)//4), res, 8))
    if len(ids) > len(names):
        raise ValueError("Resource map exceeds string pool")
    ids.extend([0] * (len(names)-len(ids)))

    def intern(s, rid=0):
        for i, n in enumerate(names):
            if n==s and (not rid or ids[i]==rid):
                return i
        raw = s.encode("ascii")
        if len(raw) >= 128: raise ValueError("Unexpected new Android string")
        idx = len(names); names.append(s);ids.append(rid);offsets.append(len(blob))
        blob.extend(bytes((len(raw),len(raw))) + raw + b"\x00" if utf8 else
                    struct.pack("<H",len(raw))+s.encode("utf-16le")+b"\x00\x00")
        return idx

    ns = intern(NS)
    def start(tag, attrs=()):
        tag_idx=intern(tag)
        records=[]
        for key,val in sorted(attrs, key=lambda a: IDS[a[0]]):
            ki,vi=intern(key,IDS[key]),intern(val)
            records.append(struct.pack("<IIIHBBI",ns,ki,vi,8,0,3,vi))
        size=36+len(records)*20
        return struct.pack("<HHIIII I HHHHHH",0x102,16,size,0,NONE,NONE,tag_idx,20,20,len(records),0,0,0)+b"".join(records)

    def end(tag):
        return struct.pack("<HHIIIII",0x103,16,24,0,NONE,NONE,intern(tag))

    if "manifest" not in names:
        raise ValueError("Missing manifest root")
    insertion=None
    for i,(kind,raw) in enumerate(chunks):
        if kind in (0x102,0x103):
            idx=struct.unpack_from("<I",raw,20)[0]
            if names[idx]=="queries":raise ValueError("Stock manifest already has queries; inspect before merging")
            if kind==0x103 and names[idx]=="manifest":insertion=i
    if insertion is None:raise ValueError("No manifest root end")
    nodes=[start("queries")]
    for action,scheme,mime in Q:
        attrs=[("scheme",scheme)] + ([("mimeType",mime)] if mime else [])
        nodes += [start("intent"),start("action",[("name",action)]),end("action"),start("data",attrs),end("data"),end("intent")]
    nodes.append(end("queries"))

    while len(blob)%4:blob.append(0)
    count=len(names); strings_at=28+4*count
    pool=struct.pack("<HHIIIIII",1,28,strings_at+len(blob),count,0,flags & ~1,strings_at,0)+struct.pack("<%dI"%count,*offsets)+blob
    while ids and ids[-1]==0:ids.pop()
    res=struct.pack("<HHI",0x180,8,8+4*len(ids))+struct.pack("<%dI"%len(ids),*ids)
    data=b"".join([pool,res]+[raw for _,raw in chunks[2:insertion]]+nodes+[raw for _,raw in chunks[insertion:]])
    return struct.pack("<HHI",3,8,len(data)+8)+data
