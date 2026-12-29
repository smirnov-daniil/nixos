import argparse
import base64
import hashlib
import json
import subprocess
from pathlib import Path

from mutagen.flac import FLAC, Picture


DEFAULT_FOLDER = Path(__file__).with_name("default-folder").read_text(encoding="utf-8").removesuffix("\n")


def snapshot(audio):
    stream = audio.info
    if not stream.md5_signature:
        raise ValueError("Missing PCM digest")
    if any(b.code not in (0, 1, 3, 4, 6) for b in audio.metadata_blocks):
        raise ValueError("Unsupported metadata block")
    return {
        "pcm": [stream.sample_rate, stream.channels, stream.bits_per_sample, stream.total_samples,
                str(stream.md5_signature)],
        "tags": dict(audio),
        "pictures": [base64.b64encode(p.write()).decode() for p in audio.pictures],
    }


def restore(audio, data):
    if data["pcm"] != snapshot(audio)["pcm"]:
        raise ValueError("Incorrect audio for metadata")
    audio.clear()
    audio.update(data["tags"])
    audio.clear_pictures()
    for picture in data["pictures"]:
        audio.add_picture(Picture(base64.b64decode(picture, validate=True)))


def validate_album(album, folder):
    if album.is_absolute() or len(album.parts) != 2 or album.parts[0] == folder or any(
            part.startswith(".") or "\0" in part for part in album.parts):
        raise ValueError("Expected artist/album outside the CUE folder")


def validate_tracks(data, ranges):
    decoded = set()
    for row, (start, end, _) in zip(data["tracks"], ranges, strict=True):
        rate, channels, bits, samples, digest = row["pcm"]
        if not all(type(v) is int and v > 0 for v in (rate, channels, bits, samples)) or samples != end - start:
            raise ValueError("Invalid PCM parameters")
        if not isinstance(digest, str) or not digest.isdecimal() or not 0 < int(digest) < 2**128:
            raise ValueError("Invalid PCM digest")
        for key, values in row["tags"].items():
            if not key or not all(32 <= ord(ch) <= 125 and ch != "=" for ch in key):
                raise ValueError("Invalid FLAC tag")
            if not isinstance(values, list) or not all(isinstance(v, str) for v in values):
                raise ValueError("Invalid FLAC tag values")
        if not isinstance(row["pictures"], list):
            raise ValueError("Invalid picture list")
        for key in row["pictures"]:
            if key not in decoded:
                value = data["artwork"][key]
                if hashlib.sha256(value.encode()).hexdigest() != key:
                    raise ValueError("Invalid cover digest")
                Picture(base64.b64decode(value, validate=True))
                decoded.add(key)


def prepare(library, downloads, album, image, folder=DEFAULT_FOLDER):
    from view import Music, render, tracks
    view = Music(library, downloads, folder=folder)
    validate_album(album, view.folder)
    folder = library / album
    if folder.resolve() != folder:
        raise ValueError("Expected an album under the artist folder")
    if image.is_absolute() or ".." in image.parts or len(image.parts) < 2:
        raise ValueError("Expected an image inside a download")
    entries = view.entries("/" + view.folder + "/" + str(image.parent))
    sources = {src for src, i in entries.values() if i is not None and src.path == downloads / image}
    if len(sources) != 1:
        raise ValueError("Missing image or ambiguous CUE")
    source = sources.pop()
    files = sorted(p for p in folder.iterdir() if p.suffix.lower() == ".flac")
    if not files or len(files) != len(tracks(source)):
        raise ValueError("Track counts differ")
    rows = []
    artwork = {}
    for i, path in enumerate(files):
        if path.is_symlink() or not path.is_file():
            raise ValueError("Expected a regular FLAC")
        subprocess.run(["flac", "-s", "-t", path], check=True)
        data = snapshot(FLAC(path))
        stream = render(source, i)
        stream.seek(0)
        generated = FLAC(stream)
        restore(generated, data)
        if snapshot(generated) != data:
            raise ValueError("Incomplete metadata")
        pictures = []
        for image_data in data["pictures"]:
            digest = hashlib.sha256(image_data.encode()).hexdigest()
            artwork[digest] = image_data
            pictures.append(digest)
        rows.append(dict(data, name=path.name, pictures=pictures))
    return dict(album=str(album), image=str(image), tracks=rows, artwork=artwork)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    for name in ("library", "downloads", "album", "image", "output"):
        parser.add_argument(name, type=Path)
    parser.add_argument("--folder", default=DEFAULT_FOLDER)
    args = parser.parse_args()
    record = prepare(args.library.resolve(), args.downloads.resolve(), args.album, args.image, args.folder)
    with args.output.open("x", encoding="utf-8") as handle:
        json.dump(record, handle, ensure_ascii=False)
