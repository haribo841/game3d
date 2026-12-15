"""Download only the Godot export templates this project needs.

The official templates file (Godot_v4.7.2-stable_export_templates.tpz) is a
1.3 GB zip with every platform inside. This script reads it with HTTP range
requests and pulls out just the Windows and Linux templates (about 160 MB)
into Godot's template folder, so that

    godot --headless --path . --export-release "Windows Desktop" build/windows/Game3D.exe

works on a Linux build machine without the editor.

On your own PC you don't need this: in the Godot editor use
Editor > Manage Export Templates > Download and Install.

Usage:
    python3 tools/get_export_templates.py             # install the templates
    python3 tools/get_export_templates.py --list      # only list the zip
    python3 tools/get_export_templates.py --dest DIR  # under the working directory

For a custom installation, run from a trusted directory and pass a relative
path, e.g. --dest build/templates. Use --dest . to install in that directory.
"""
import argparse
import io
import os
from pathlib import Path
import shutil
import ssl
import sys
import tempfile
import urllib.request
import zipfile

VERSION = "4.7.2"
STATUS = "stable"
URL = ("https://github.com/godotengine/godot/releases/download/"
       "%s-%s/Godot_v%s-%s_export_templates.tpz" % (VERSION, STATUS, VERSION, STATUS))
WANTED = [
    "windows_release_x86_64.exe", "windows_debug_x86_64.exe",
    "windows_release_x86_64_console.exe", "windows_debug_x86_64_console.exe",
    "linux_release.x86_64", "linux_debug.x86_64",
    "icudt_godot.dat", "version.txt",
]

# Honour a custom CA bundle (corporate proxies) if one is configured.
CTX = ssl.create_default_context(cafile=os.environ.get("SSL_CERT_FILE") or None)


def default_dest():
    folder = "%s.%s" % (VERSION, STATUS)
    if sys.platform.startswith("win"):
        base = os.path.join(os.environ["APPDATA"], "Godot")
    elif sys.platform == "darwin":
        base = os.path.expanduser("~/Library/Application Support/Godot")
    else:
        data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
        base = os.path.join(data, "godot")
    return os.path.join(base, "export_templates", folder)


class RangeFile(io.RawIOBase):
    """A read-only, seekable file over HTTP that fetches 4 MB blocks on demand."""
    BLOCK = 4 * 1024 * 1024

    def __init__(self, url):
        self.url = url
        req = urllib.request.Request(url, headers={"Range": "bytes=0-0"})
        with urllib.request.urlopen(req, context=CTX, timeout=120) as r:
            content_range = r.headers.get("Content-Range")
            if not content_range:
                raise SystemExit("The server does not support range requests.")
            self.size = int(content_range.split("/")[1])
        self.pos = 0
        self.cache = {}
        self.fetched = 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        if whence == 0:
            self.pos = off
        elif whence == 1:
            self.pos += off
        else:
            self.pos = self.size + off
        return self.pos

    def _block(self, b):
        if b not in self.cache:
            start = b * self.BLOCK
            end = min(self.size, start + self.BLOCK) - 1
            # The GitHub link redirects to a short-lived signed URL; urllib follows
            # it (keeping the Range header) on every request, so it never expires.
            req = urllib.request.Request(self.url, headers={"Range": "bytes=%d-%d" % (start, end)})
            data = b""
            for _ in range(5):
                try:
                    with urllib.request.urlopen(req, context=CTX, timeout=300) as r:
                        data = r.read()
                    if len(data) == end - start + 1:
                        break
                except Exception as e:  # network hiccup: try again
                    print("retrying block %d: %s" % (b, e), file=sys.stderr)
            if len(data) != end - start + 1:
                raise SystemExit("Download failed at block %d." % b)
            self.fetched += len(data)
            if len(self.cache) > 64:
                self.cache.clear()
            self.cache[b] = data
        return self.cache[b]

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.size - self.pos
        n = max(0, min(n, self.size - self.pos))
        out = bytearray()
        while n > 0:
            b = self.pos // self.BLOCK
            data = self._block(b)
            off = self.pos - b * self.BLOCK
            take = min(n, len(data) - off)
            out += data[off:off + take]
            self.pos += take
            n -= take
        return bytes(out)

    def readinto(self, buf):
        data = self.read(len(buf))
        buf[:len(data)] = data
        return len(data)


def local_destination(value):
    """Keep custom installs in the working directory, including through links."""
    root = Path.cwd().resolve()
    path = Path(value)
    if not value.strip() or path.anchor or ".." in path.parts or ":" in value:
        raise argparse.ArgumentTypeError("Use a relative directory without parent references.")
    dest = (root / path).resolve()
    if dest != root and root not in dest.parents:
        raise argparse.ArgumentTypeError("Destination must stay inside the working directory.")
    return dest


def install_template(archive, member, target):
    # Stage privately on the same filesystem. Only replace a complete file.
    mode = 0o700 if target.suffix in (".exe", ".x86_64") else 0o600
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0)
    with tempfile.TemporaryDirectory(dir=target.parent) as temp:
        staged = Path(temp) / target.name
        with archive.open(member) as src, os.fdopen(os.open(staged, flags, mode), "wb") as dst:
            shutil.copyfileobj(src, dst, length=1 << 20)
        staged.replace(target)


def install_templates(archive, dest):
    by_name = {os.path.basename(i.filename): i for i in archive.infolist() if not i.is_dir()}
    missing = [w for w in WANTED if w not in by_name]
    if missing:
        raise SystemExit("Not in the templates file: %s" % ", ".join(missing))
    dest.mkdir(parents=True, exist_ok=True)
    for name in WANTED:
        target = dest / name
        install_template(archive, by_name[name], target)
        print("got %-40s %6.1f MB" % (name, os.path.getsize(target) / 1e6))


def main(args):
    parser = argparse.ArgumentParser(description="Download Game3D export templates.", allow_abbrev=False)
    parser.add_argument("--dest", type=local_destination, metavar="DIR",
                        help="install under the working directory instead of the Godot directory")
    parser.add_argument("--list", action="store_true", help="list archive contents without installing")
    options = parser.parse_args(args)
    with RangeFile(URL) as remote, zipfile.ZipFile(remote) as archive:
        if options.list:
            for info in archive.infolist():
                print("%-48s %12d" % (info.filename, info.file_size))
            return
        dest = options.dest or Path(default_dest())
        install_templates(archive, dest)
        print("Installed in %s (downloaded %.0f MB)" % (dest, remote.fetched / 1e6))


if __name__ == "__main__":
    main(sys.argv[1:])
