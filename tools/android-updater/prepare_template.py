#!/usr/bin/env python3
"""Build a Godot non-Gradle Android export template with the in-app updater.
Stock engine templates and Android/JDK tools are local inputs. No network, state, signing, or keys.
"""
import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
from manifest_queries import add_queries


def digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as f:
        for buf in iter(lambda: f.read(1024 * 1024), b""):
            h.update(buf)
    return h.hexdigest()


def command(argv):
    subprocess.run([str(x) for x in argv], check=True)


def fixed(z, name, data):
    item = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))
    item.create_system = 3
    item.external_attr = 0o100644 << 16
    item.compress_type = zipfile.ZIP_DEFLATED
    z.writestr(item, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)


def make(args):
    stock = Path(args.stock).resolve(strict=True)
    out = Path(args.out).resolve()
    if stock == out or out.exists():
        raise ValueError("Choose a NEW output path; the stock template is never replaced")
    if stock.stat().st_size > 600 * 1024 * 1024:
        raise ValueError("Unexpected stock template size")
    suffix = ".exe" if os.name == "nt" else ""
    javac = Path(args.jdk) / "bin" / ("javac" + suffix)
    java = Path(args.jdk) / "bin" / ("java" + suffix)
    sdk = Path(args.sdk)
    platform = sdk / "platforms" / ("android-" + args.platform) / "android.jar"
    d8 = sdk / "build-tools" / args.build_tools / "lib" / "d8.jar"
    for required in (javac, java, platform, d8):
        if not required.is_file():
            raise ValueError("Missing build input: " + str(required))
    here = Path(__file__).resolve().parent
    sources = sorted((here / "src").rglob("*.java"))
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="pickaxe-update-", dir=out.parent) as tmp:
        tmp = Path(tmp)
        classes, dex, jar = tmp / "classes", tmp / "dex", tmp / "update.jar"
        classes.mkdir()
        dex.mkdir()
        command([javac, "-encoding", "UTF-8", "--release", "8", "-classpath", platform, "-g:none", "-d", classes, *sources])
        with zipfile.ZipFile(jar, "w") as archive:
            for c in sorted(classes.rglob("*.class")):
                fixed(archive, c.relative_to(classes).as_posix(), c.read_bytes())
        command([java, "-cp", d8, "com.android.tools.r8.D8", "--release", "--min-api", "24", "--lib", platform, "--output", dex, jar])
        if [p.name for p in dex.iterdir()] != ["classes.dex"]:
            raise ValueError("Unexpected updater DEX layout")
        built = tmp / "template.apk"
        with zipfile.ZipFile(stock) as src, zipfile.ZipFile(built, "w") as dst:
            names = set(src.namelist())
            if len(names) != len(src.infolist()) or not {"classes.dex", "AndroidManifest.xml"}.issubset(names):
                raise ValueError("Not a stock Android export template")
            if any(n in names for n in ("assets/_cl_", "assets/project.binary", "assets/project.godot", "assets/game.scn", "assets/game.tscn")):
                raise ValueError("Input appears to be an exported game, not a stock template")
            ds = sorted(1 if n == "classes.dex" else int(n[7:-4]) for n in names if re.fullmatch(r"classes(?:[2-9]|[1-9][0-9]+)?\.dex", n))
            if ds != list(range(1, len(ds)+1)):
                raise ValueError("Noncontiguous stock DEX layout")
            name = "classes%d.dex" % (ds[-1] + 1)
            for entry in src.infolist():
                n = entry.filename
                if re.fullmatch(r"META-INF/(?:MANIFEST\.MF|[^/]+\.(?:SF|RSA|DSA|EC))", n, re.I) or n == "stamp-cert-sha256":
                    continue
                if n == "AndroidManifest.xml":
                    dst.writestr(copy.copy(entry), add_queries(src.read(entry)))
                    continue
                dest = copy.copy(entry)
                with src.open(entry) as i, dst.open(dest, "w") as w:
                    shutil.copyfileobj(i, w, 1024*1024)
            fixed(dst, name, (dex / "classes.dex").read_bytes())
        # Final output contains no APK signature. Godot + the normal release signer sign the exported game, not this template.
        # Avoid replacing a destination created concurrently.
        with out.open("xb") as w, built.open("rb") as i:
            shutil.copyfileobj(i, w, 1024*1024)
        print(json.dumps({"input_sha256": digest(stock), "source_files": len(sources), "jar_sha256": digest(jar),
                          "added": name, "dex_sha256": digest(dex/"classes.dex"), "template_sha256": digest(out)}, sort_keys=True))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    for key in ("stock", "out", "jdk", "sdk"):
        p.add_argument("--"+key, required=True)
    p.add_argument("--platform", default="36")
    p.add_argument("--build-tools", default="36.1.0")
    make(p.parse_args())
