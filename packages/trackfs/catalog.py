import argparse
import base64
import hashlib
import json
from pathlib import Path

from mutagen.flac import FLAC, Picture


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


def prepare(library, downloads, album, image):
    from view import Music, render, tracks
    view = Music(library, downloads)
    folder = library / album
    if folder.resolve() != folder or not folder.is_relative_to(library) or len(album.parts) < 2:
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
    args = parser.parse_args()
    record = prepare(args.library.resolve(), args.downloads.resolve(), args.album, args.image)
    with args.output.open("x", encoding="utf-8") as handle:
        json.dump(record, handle, ensure_ascii=False)
