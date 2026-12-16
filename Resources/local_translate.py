"""Offline inference over stdin. Only the explicit install command accesses the network."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile
import zipfile

# Exact versions and byte counts from argos-net.com/v1. The index provides no
# SHA-256 list. For packages without a local SHA-256, check content against
# the pinned origin ETag (MD5 for corruption detection, HTTPS for authenticity).
PACKAGES = {
    "en_he": ("1_5", 125594693, "f4b75e20bd51ccef54f2e09d684f40b7f70e3682a6f17ae42dc9d496bbce4d17"),
    "he_en": ("1_5", 115704948, "ff8ac0ce734a82f8508ff39eaa90c110f66a2df3a93f03cf6ca72c4a60093470"),
    "en_sv": ("1_5", 107585048, "08145a822c3cfdf39a2085c01fef9522"),
    "sv_en": ("1_5", 94928329, "c2995c3ccc63701d443a2a0a7fdea63f"),
    "en_da": ("1_9", 67523692, "949e202d9055b41d578432a04001829f"),
    "da_en": ("1_9", 69084740, "1f0d531daa5aa2936fd913a3c3aeec9d"),
    "en_fi": ("1_9", 69132412, "9df3762c37d077cff793042731ec3c8c"),
    "fi_en": ("1_9", 69019776, "c338623a55620dfad77e94fd7a10679e"),
    "en_ms": ("1_9", 69068181, "d5689dd11842a3f19839685a2b846f95"),
    "ms_en": ("1_9", 68979493, "16b286552a87ff4d9a324ff6719e7e4f"),
    "en_nb": ("1_9", 66218935, "b35cb534bbc9d5a04a7f6d6591110466"),
    "nb_en": ("1_9", 67407741, "def182ee410092a38049b0393a108bdc"),
}


def load(folder):
    import ctranslate2
    import sentencepiece

    return (sentencepiece.SentencePieceProcessor(model_file=str(folder / "sentencepiece.model")),
            ctranslate2.Translator(str(folder / "model"), device="cpu", intra_threads=3))


def download(pair, archive):
    import urllib.request

    version, size, checksum = PACKAGES[pair]
    digest = hashlib.sha256() if len(checksum) == 64 else hashlib.md5(usedforsecurity=False)
    url = f"https://argos-net.com/v1/translate-{pair}-{version}.argosmodel"
    with urllib.request.urlopen(url, timeout=60) as remote, archive.open("xb") as out:
        if remote.url != url:
            raise ValueError("unexpected model origin")
        while chunk := remote.read(1024 * 1024):
            if out.tell() + len(chunk) > size:
                raise ValueError("oversized download")
            digest.update(chunk)
            out.write(chunk)
        if out.tell() != size or digest.hexdigest() != checksum:
            raise ValueError("incorrect model checksum")


def publish(root, folder):
    if not folder.exists():
        root.rename(folder)
        return

    # macOS RENAME_SWAP atomically leaves the previous model in the temporary
    # directory. A failed swap or interruption cannot remove the working model.
    import ctypes
    import os

    swap = ctypes.CDLL(None, use_errno=True).renamex_np
    if swap(os.fsencode(root), os.fsencode(folder), 0x00000002):
        raise OSError(ctypes.get_errno(), "model replacement failed")


def install(pair, folder):
    folder.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=folder.parent) as temp:
        archive = Path(temp) / "model.zip"
        download(pair, archive)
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
        publish(root, folder)


def translate(folder, text):
    tokenizer, engine = load(folder)
    parts = re.split(r"(\s*\n\s*|(?<=[.!?])\s+)", text)
    indices = [i for i in range(0, len(parts), 2) if parts[i].strip()]
    batches = [tokenizer.encode(parts[i], out_type=str) for i in indices]
    if any(len(tokens) > 500 for tokens in batches):
        raise OverflowError("sentence too long")
    results = engine.translate_batch(batches, beam_size=4, max_batch_size=8,
                                     max_input_length=0, max_decoding_length=1024)
    for i, result in zip(indices, results, strict=True):
        tokens = result.hypotheses[0]
        if not tokens or len(tokens) >= 1024:
            raise RuntimeError("incomplete translation")
        parts[i] = tokenizer.decode(tokens)
    return "".join(parts)


def main(args):
    from urllib.error import URLError
    from http.client import HTTPException

    if len(args) != 3 or args[0] not in {"install", "translate"} or args[1] not in PACKAGES:
        return 64
    command, pair, directory = args
    folder = Path(directory) / pair
    try:
        if command == "install":
            install(pair, folder)
        else:
            sys.stdout.write(translate(folder, sys.stdin.read()))
    except (URLError, HTTPException, ConnectionError, TimeoutError):
        return 69
    except (ValueError, KeyError, zipfile.BadZipFile):
        return 65 if command == "install" else 66
    except OSError:
        return 73 if command == "install" else 66
    except OverflowError:
        return 75
    except (ImportError, RuntimeError):
        return 70
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
