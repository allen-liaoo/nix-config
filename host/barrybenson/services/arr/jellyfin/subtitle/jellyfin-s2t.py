"""Write a Traditional Chinese copy (OpenCC) of Simplified Chinese subtitle sidecars in the given dirs.

`<video>.chi[.N].ass` (Jellyfin's name for downloaded subtitles; also zho/zh/zh-cn/zh-hans) gets a sibling
`<video>.<tag>.OpenCC[.N].ass`, which Jellyfin lists as a separate track, titled OpenCC (e.g. zh-TW: "Chinese
(Traditional)"). The OpenCC token marks generated copies: only those are ever overwritten or deleted.

Per video (sidecars without their video, e.g. left over from an upgrade, are ignored), going by the text, as tags
are unreliable (seen: Simplified tagged zh-TW, Traditional tagged zh or chi, non-Chinese tagged chi):
- if it already has a real Traditional subtitle, no copies are made, and existing ones are deleted
- otherwise every Simplified one gets a copy, except for duplicates (the same text)
- copies whose source is gone are deleted, outdated ones are rewritten
Changes are reported to Jellyfin, so they show up without a library scan.

Usage: jellyfin-s2t.py --config s2twp --tag zh-TW [--jellyfin-url URL] DIR...
The API key is read from $CREDENTIALS_DIRECTORY/api-key (systemd LoadCredential).
"""

import argparse
import codecs
import json
import os
import re
import sys
import tempfile
import urllib.request
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path

import opencc
from charset_normalizer import from_bytes

MARKER = "OpenCC"
SOURCE_LANGS = {"chi", "zho", "zh", "zh-cn", "zh-hans"}
TRADITIONAL_LANGS = {"zh-tw", "zh-hk", "zh-hant", "cht", "zt"}
EXTENSIONS = {".srt", ".ass", ".ssa", ".vtt"}
# files written by the SubsyncStarter plugin's sidecar next to a subtitle it syncs (`Movie.chi_synced_temp.ass`):
# not subtitles (`Movie.zh-TW.OpenCC_synced_temp.ass` would otherwise count as a real Traditional one)
SUBSYNC_FILES = ("_synced_temp", "_original_backup")
VIDEO_EXTENSIONS = {".mkv", ".mp4", ".m4v", ".avi", ".mov", ".wmv", ".ts", ".m2ts", ".webm", ".mpg", ".mpeg", ".iso"}
# override blocks in ASS ({\fnFont\pos(..)}), tags in SRT/VTT (<font face="..">, <i>): not text
TAG = re.compile(r"(\{[^}]*\}|<[^>]*>)")
S2T = opencc.OpenCC("s2t")


@dataclass
class Sidecar:
    path: Path
    video: str  # the name before the language token (the video's file name without extension)
    lang: str  # lowercase
    rest: list[str]  # tokens between the language and the extension (Jellyfin's duplicate counter, hi, forced)

    def is_generated(self, tag: str) -> bool:
        return self.lang == tag.lower() and self.rest[:1] == [MARKER]

    def target(self, tag: str) -> Path:
        return self.path.with_name(".".join([self.video, tag, MARKER, *self.rest]) + self.path.suffix)


def parse(path: Path) -> Sidecar | None:
    """The last Chinese language token before the extension, as Jellyfin parses it"""
    if path.suffix.lower() not in EXTENSIONS or path.stem.lower().endswith(SUBSYNC_FILES):
        return None
    parts = path.name.split(".")
    for i in range(len(parts) - 2, 0, -1):
        if parts[i].lower() in SOURCE_LANGS | TRADITIONAL_LANGS:
            return Sidecar(path, ".".join(parts[:i]), parts[i].lower(), parts[i + 1 : -1])
    return None


def decode(data: bytes) -> str | None:
    # UTF-16 (Windows-made subtitles) only with a BOM; GB18030 (GBK) vs Big5 is a guess.
    # A BOM is trusted over stray bytes (seen: a UTF-16 file with a single "\n" byte appended)
    for bom, encoding in ((codecs.BOM_UTF8, "utf-8-sig"), (codecs.BOM_UTF16_LE, "utf-16"), (codecs.BOM_UTF16_BE, "utf-16")):
        if data.startswith(bom):
            return data.decode(encoding, errors="replace")
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        best = from_bytes(data, cp_isolation=["gb18030", "big5"]).best()
        return None if best is None else str(best)


def script_of(text: str) -> str | None:
    """"simplified", "traditional", or None (no Chinese: mislabeled). By the share of Han characters that plain
    character conversion (s2t) changes: ~30% for Simplified subtitles, <0.5% for Traditional ones (variants).
    Converting Traditional text with a vocabulary config (s2twp) would only make a near-duplicate with odd word
    swaps (發佈會 -> 釋出會)"""
    han = [i for i, c in enumerate(text) if "一" <= c <= "鿿"]
    if not han:
        return None
    converted = S2T.convert(text)  # 1:1 in length
    return "simplified" if sum(text[i] != converted[i] for i in han) / len(han) > 0.05 else "traditional"


def convert(text: str, ext: str, cc: opencc.OpenCC) -> str:
    def convert_text(s: str) -> str:
        return "".join(p if i % 2 else cc.convert(p) for i, p in enumerate(TAG.split(s)))

    if ext not in (".ass", ".ssa"):
        return "".join(convert_text(line) for line in text.splitlines(keepends=True))
    # only the Text field of Dialogue lines: style and font names (in [V4+ Styles], and the Style field) must
    # stay as they are, or lines lose their style and fonts (embedded in the video) aren't found
    out = []
    for line in text.splitlines(keepends=True):
        if line.startswith("Dialogue:"):
            fields = line.split(",", 9)  # Layer, Start, End, Style, Name, MarginL/R/V, Effect, Text
            if len(fields) == 10:
                line = ",".join(fields[:9] + [convert_text(fields[9])])
        out.append(line)
    return "".join(out)


def write(target: Path, text: str) -> None:
    # hidden temp file (ignored by Jellyfin), renamed into place
    fd, tmp = tempfile.mkstemp(dir=target.parent, prefix=f".{target.name}.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        os.chmod(tmp, 0o644)
        os.replace(tmp, target)
    except BaseException:
        os.unlink(tmp)
        raise


def process_video(subs: list[Sidecar], tag: str, cc: opencc.OpenCC) -> tuple[list[Path], list[Path], bool]:
    """-> (written, deleted, failed)"""
    generated = {s.path for s in subs if s.is_generated(tag)}
    sources, has_traditional, failed = {}, False, False  # sources: text -> sidecar (first of duplicates)
    for s in sorted(subs, key=lambda s: s.path.name):
        if s.path in generated:
            continue
        try:
            text = decode(s.path.read_bytes())
            if text is None:
                raise ValueError("unknown encoding")
        except (OSError, ValueError) as e:
            print(f"skipping {s.path}: {e}", file=sys.stderr)
            failed = True
            continue
        script = script_of(text)
        if script == "traditional":
            has_traditional = True
        elif script == "simplified":
            sources.setdefault(text, s)

    wanted = {} if has_traditional else {s.target(tag): (s, text) for text, s in sources.items()}
    written, deleted = [], []
    for path in generated - wanted.keys():
        path.unlink()
        deleted.append(path)
    for target, (s, text) in wanted.items():
        if target.exists() and target.stat().st_mtime >= s.path.stat().st_mtime:
            continue
        try:
            write(target, convert(text, s.path.suffix.lower(), cc))
            written.append(target)
        except OSError as e:
            print(f"couldn't write {target}: {e}", file=sys.stderr)
            failed = True
    return written, deleted, failed


def notify(url: str, written: list[Path], deleted: list[Path]) -> None:
    key = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "api-key").read_text().strip()
    updates = [{"Path": str(p), "UpdateType": "Created"} for p in written]
    updates += [{"Path": str(p), "UpdateType": "Deleted"} for p in deleted]
    request = urllib.request.Request(
        f"{url}/Library/Media/Updated",
        data=json.dumps({"Updates": updates}).encode(),
        headers={"Content-Type": "application/json", "Authorization": f'MediaBrowser Token="{key}"'},
    )
    urllib.request.urlopen(request, timeout=30).close()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True, help="OpenCC config, e.g. s2twp, s2hk")
    parser.add_argument("--tag", required=True, help="language tag of the copies, e.g. zh-TW, zh-HK")
    parser.add_argument("--jellyfin-url")
    parser.add_argument("dirs", nargs="+", type=Path)
    args = parser.parse_args()
    if args.tag.lower() not in TRADITIONAL_LANGS:
        parser.error(f"--tag must be one of {sorted(TRADITIONAL_LANGS)}")

    # sidecars per video (directory + video name)
    videos: dict[tuple[Path, str], list[Sidecar]] = defaultdict(list)
    existing = set()  # (directory, name without extension) of video files
    for root in args.dirs:
        for path in root.rglob("*"):
            if path.suffix.lower() in VIDEO_EXTENSIONS:
                existing.add((path.parent, path.stem))
            elif (s := parse(path)) is not None and path.is_file():
                videos[(path.parent, s.video)].append(s)

    cc = opencc.OpenCC(args.config)
    written, deleted, failed = [], [], False
    for key in sorted(videos):
        if key not in existing:  # the video is gone: only its copies are ours to delete
            for s in videos[key]:
                if s.is_generated(args.tag):
                    s.path.unlink()
                    deleted.append(s.path)
            continue
        w, d, f = process_video(videos[key], args.tag, cc)
        written += w
        deleted += d
        failed |= f
    for p in written:
        print(f"wrote {p}")
    for p in deleted:
        print(f"deleted {p}")

    if (written or deleted) and args.jellyfin_url:
        try:
            notify(args.jellyfin_url, written, deleted)
        except Exception as e:  # the changes still show up on the next library scan
            print(f"couldn't notify Jellyfin: {e}", file=sys.stderr)
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
