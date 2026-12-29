#!/usr/bin/env python3
"""Copy the ALEF how-to videos from Pleio to our own storage. Safe to repeat.

Usage: scripts/import-alef-videos.py [--work FOLDER] [address of the container]

Downloads the videos and subtitles, makes every video start before it has fully
loaded, and converts the subtitles to WebVTT. Without an address it stops there.
With one (videoBaseUrl in the output of deploy/azure/deploy.sh) it uploads what is
not there yet, as the user who is signed in to az.

Needs ffmpeg only for a video that cannot start early yet. The working folder takes
about 1 GB; delete it when you are done.
"""

import argparse
import base64
import concurrent.futures
import hashlib
import html
import json
import pathlib
import re
import shutil
import struct
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
SEED = ROOT / "docs/alef-videos-handoff/seed/alef-video-threads.json"  # not in git
SOURCE_HOST = "wendbarewetsuitvoering.pleio.nl"
CACHE = "public, max-age=31536000, immutable"
TYPES = {".mp4": "video/mp4", ".vtt": "text/vtt"}
CUE = re.compile(r"(?:\d+\n)?(\d+:\d\d:\d\d),(\d{3}) --> (\d+:\d\d:\d\d),(\d{3})\n(.+)", re.DOTALL)


class Problem(Exception):
    pass


def request(url, method="GET"):
    if urllib.parse.urlsplit(url).scheme != "https":
        raise Problem(f"{url} does not start with https://")
    # The scheme is checked above, so file:// and the like cannot get here.
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
    return urllib.request.urlopen(urllib.request.Request(url, method=method), timeout=60)


def download(url, target):
    """Download unless it is there. A file only gets its name once it is complete."""
    if target.exists():
        return
    if urllib.parse.urlsplit(url).hostname != SOURCE_HOST:
        raise Problem(f"{url} is not on {SOURCE_HOST}")
    part = target.with_name(target.name + ".part")
    with request(url) as response, part.open("wb") as file:
        shutil.copyfileobj(response, file, 1024 * 1024)
        expected = response.headers.get("Content-Length")
    if expected and part.stat().st_size != int(expected):
        raise Problem(f"{target.name}: the download is incomplete")
    part.replace(target)


def starts_early(path):
    """True if the index of the MP4 (moov) comes before the video data (mdat)."""
    size, position = path.stat().st_size, 0
    with path.open("rb") as file:
        while position + 8 <= size:
            file.seek(position)
            length, kind = struct.unpack(">I4s", file.read(8))
            if kind in (b"moov", b"mdat"):
                return kind == b"moov"
            if length == 1:  # the real length follows, in 64 bits
                length = struct.unpack(">Q", file.read(8))[0]
            if length < 8:
                break
            position += length
    raise Problem(f"{path.name} is not a usable MP4")


def prepare_video(source, target):
    if target.exists():
        return
    if starts_early(source):
        shutil.copyfile(source, target)
        return
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise Problem(f"{source.name} has its index at the end; install ffmpeg to move it")
    part = target.with_name(target.stem + ".part.mp4")
    # bitexact: a second run gives the same file, so the same checksum.
    subprocess.run([ffmpeg, "-v", "error", "-y", "-i", source, "-map", "0", "-c", "copy",
                    "-fflags", "+bitexact", "-movflags", "+faststart", part], check=True)
    if not starts_early(part):
        raise Problem(f"{source.name}: ffmpeg did not move the index")
    part.replace(target)


def to_webvtt(srt):
    srt = srt.replace("\r\n", "\n").strip()
    cues = []
    for block in re.split(r"\n\s*\n", srt):
        match = CUE.fullmatch(block)
        if not match:
            raise Problem(f"not a subtitle: {block!r}")
        start, start_ms, end, end_ms, text = match.groups()
        # Unescaped, WebVTT reads "<versienummer>" as markup and hides it.
        cues.append(f"{start}.{start_ms} --> {end}.{end_ms}\n{html.escape(text, quote=False)}\n")
    if len(cues) != srt.count("-->"):
        raise Problem(f"{srt.count('-->')} subtitles became {len(cues)}")
    return "WEBVTT\n\n" + "\n".join(cues)


def prepare(thread, work):
    """Return the video and the subtitles of a thread, ready to upload."""
    video, subtitles = thread["file"], thread["subtitles_file"]
    if not (re.fullmatch(r"\w+\.mp4", video) and subtitles == video[:-4] + ".vtt"):
        raise Problem(f"unexpected file names: {video}, {subtitles}")
    source_video = work / "source" / video
    source_subtitles = source_video.with_suffix(".srt")
    download(thread["source_video"], source_video)
    download(thread["source_subtitles"], source_subtitles)
    megabytes = source_video.stat().st_size / 1e6
    if abs(megabytes - thread["size_mb"]) > 0.1:
        raise Problem(f"{video} is {megabytes:.1f} MB instead of {thread['size_mb']}")

    ready = work / "upload" / video
    prepare_video(source_video, ready)
    try:
        text = to_webvtt(source_subtitles.read_text(encoding="utf-8-sig"))
    except (Problem, UnicodeDecodeError) as error:
        raise Problem(f"{source_subtitles.name}: {error}") from error
    ready.with_suffix(".vtt").write_text(text, encoding="utf-8", newline="\n")
    return [ready, ready.with_suffix(".vtt")]


def stored(url):
    """The headers a visitor gets for this file, or None if it is not there."""
    try:
        with request(url, "HEAD") as response:
            return response.headers
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise


def upload(path, base):
    with path.open("rb") as file:
        checksum = base64.b64encode(hashlib.file_digest(file, "md5").digest()).decode()
    kind, url = TYPES[path.suffix], f"{base}/{path.name}"
    headers, result = stored(url), "already there"
    if headers is None:
        address = urllib.parse.urlsplit(base)
        subprocess.run([shutil.which("az"), "storage", "blob", "upload", "--auth-mode", "login",
                        "--blob-endpoint", f"https://{address.hostname}", "--container-name", address.path.strip("/"),
                        "--name", path.name, "--file", path, "--content-type", kind, "--content-md5", checksum,
                        "--content-cache-control", CACHE, "--no-progress", "--only-show-errors", "--output", "none"],
                       check=True)
        headers, result = stored(url), "uploaded"
    if headers is None or headers["Content-MD5"] != checksum:
        # Browsers keep a file for a year, so replacing it would not reach everyone.
        raise Problem(f"{path.name}: the container has a different file with this name. Give the new one another name")
    if (headers["Content-Type"], headers["Cache-Control"]) != (kind, CACHE):
        raise Problem(f"{path.name}: wrong content type or cache header in the container")
    return f"{result}: {path.name}"


def every(function, items):
    """Run four at a time. Finish them all, then stop if one failed."""
    results, failed = [], False
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        for future in [pool.submit(function, item) for item in items]:
            try:
                results.append(future.result())
            except (Problem, OSError, subprocess.CalledProcessError) as error:
                print(f"Failed: {error}", file=sys.stderr)
                failed = True
    if failed:
        sys.exit(1)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("base", nargs="?", help="address of the container")
    parser.add_argument("--work", type=pathlib.Path, default=pathlib.Path.home() / "alef-videos",
                        help="working folder, outside the repository (default: %(default)s)")
    options = parser.parse_args()
    work = options.work.resolve()
    if work.is_relative_to(ROOT):
        sys.exit("The working folder must be outside the repository")
    base = (options.base or "").rstrip("/")
    if base and not re.fullmatch(r"https://[a-z0-9]+\.blob\.core\.windows\.net/[a-z0-9-]+", base):
        sys.exit("The address looks like https://<account>.blob.core.windows.net/alef-videos")
    if base and not shutil.which("az"):
        sys.exit("Uploading needs az")
    if not SEED.exists():
        sys.exit(f"{SEED} is missing: it is input that is not in git")

    threads = json.loads(SEED.read_text(encoding="utf-8"))
    for folder in ("source", "upload"):
        (work / folder).mkdir(parents=True, exist_ok=True)
    files = [path for pair in every(lambda thread: prepare(thread, work), threads) for path in pair]
    print(f"{len(files)} files are ready in {work / 'upload'}")
    if base:
        print("\n".join(every(lambda path: upload(path, base), files)))
        print(f"VIDEO_BASE={base}")


if __name__ == "__main__":
    main()
