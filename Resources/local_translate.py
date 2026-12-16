"""Offline inference over stdin. Only the explicit install command accesses the network."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile
import zipfile

import ctranslate2
import sentencepiece

HASHES = {
    "en_he": "f4b75e20bd51ccef54f2e09d684f40b7f70e3682a6f17ae42dc9d496bbce4d17",
    "he_en": "ff8ac0ce734a82f8508ff39eaa90c110f66a2df3a93f03cf6ca72c4a60093470",
}


def load(folder):
    return (sentencepiece.SentencePieceProcessor(model_file=str(folder / "sentencepiece.model")),
            ctranslate2.Translator(str(folder / "model"), device="cpu", intra_threads=3))


def install(pair, folder):
    import urllib.request
    version = "1_5" if {"he", "sv"}.intersection(pair.split("_")) else "1_9"
    stem = f"translate-{pair}-{version}"
    with tempfile.TemporaryDirectory(dir=folder.parent) as temp:
        archive = Path(temp) / "model.zip"
        if len(sys.argv) == 5 and pair in HASHES:
            archive = Path(sys.argv[4])
        else:
            url = f"https://argos-net.com/v1/{stem}.argosmodel"
            with urllib.request.urlopen(url, timeout=60) as remote, archive.open("wb") as out:
                while chunk := remote.read(1024 * 1024):
                    out.write(chunk)
                    if out.tell() > 400_000_000:
                        raise ValueError("oversized download")
        if pair in HASHES:
            with archive.open("rb") as stream:
                if hashlib.file_digest(stream, "sha256").hexdigest() != HASHES[pair]:
                    raise ValueError("incorrect checksum")
        root = Path(temp) / "install"
        (root / "model").mkdir(parents=True)
        with zipfile.ZipFile(archive) as package:
            if sum(i.file_size for i in package.infolist()) > 800_000_000:
                raise ValueError("oversized package")
            for item in package.infolist():
                relative = item.filename.partition("/")[2]
                if relative in {"metadata.json", "sentencepiece.model", "README.md", "LICENSE"} or re.fullmatch(
                    r"model/[a-zA-Z0-9_-]+[.](bin|json|txt)", relative
                ):
                    with package.open(item) as source, (root / relative).open("xb") as target:
                        shutil.copyfileobj(source, target)
        meta = json.loads((root / "metadata.json").read_text())
        if [meta["from_code"], meta["to_code"]] != pair.split("_"):
            raise ValueError("wrong model")
        load(root)
        if folder.exists():
            folder.rename(Path(temp) / "old")
        root.rename(folder)


def translate(folder, text):
    tokenizer, engine = load(folder)
    parts = re.split(r"(\s*\n\s*|(?<=[.!?])\s+)", text)
    indices = [i for i in range(0, len(parts), 2) if parts[i].strip()]
    batches = [tokenizer.encode(parts[i], out_type=str) for i in indices]
    if any(len(tokens) > 500 for tokens in batches):
        raise ValueError("sentence too long")
    results = engine.translate_batch(batches, beam_size=4, max_batch_size=8,
                                     max_input_length=0, max_decoding_length=1024)
    for i, result in zip(indices, results, strict=True):
        tokens = result.hypotheses[0]
        if not tokens or len(tokens) >= 1024:
            raise ValueError("incomplete translation")
        parts[i] = tokenizer.decode(tokens)
    return "".join(parts)


if __name__ == "__main__":
    command, pair, directory = sys.argv[1:4]
    if not re.fullmatch(r"en_(he|sv|da|fi|nb|ms)|(he|sv|da|fi|nb|ms)_en", pair):
        raise ValueError("unsupported pair")
    folder = Path(directory) / pair
    if command == "install":
        folder.parent.mkdir(parents=True, exist_ok=True)
        install(pair, folder)
    elif command == "translate":
        sys.stdout.write(translate(folder, sys.stdin.read()))
