"""Offline inference over stdin. Only the explicit install command accesses the network."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile
import zipfile

# Explicitly pinned models. The publisher's ETags detect transfer corruption;
# the Hebrew packs additionally use SHA-256 pins.
PACKAGES = json.loads(Path(__file__).with_name("argos_catalogue.json").read_text())


class BPETokenizer:
    def __init__(self, path, source, target):
        from sacremoses import MosesDetokenizer, MosesPunctNormalizer, MosesTokenizer
        from subword_nmt.apply_bpe import BPE

        self.normalizer = MosesPunctNormalizer(lang=source)
        self.tokenizer = MosesTokenizer(lang=source)
        self.detokenizer = MosesDetokenizer(lang=target)
        with path.open(encoding="utf-8") as codes:
            self.bpe = BPE(codes)

    def encode(self, text):
        words = self.tokenizer.tokenize(self.normalizer.normalize(text))
        return self.bpe.segment_tokens(words)

    def decode(self, tokens):
        return self.detokenizer.detokenize(" ".join(tokens).replace("@@ ", "").split())


def load(folder):
    import ctranslate2

    sentencepiece_path = folder / "sentencepiece.model"
    bpe_path = folder / "bpe.model"
    if sentencepiece_path.is_file():
        import sentencepiece

        tokenizer = sentencepiece.SentencePieceProcessor(model_file=str(sentencepiece_path))
    elif bpe_path.is_file():
        meta = json.loads((folder / "metadata.json").read_text())
        tokenizer = BPETokenizer(bpe_path, meta["from_code"], meta["to_code"])
    else:
        raise ValueError("missing tokenizer")
    return tokenizer, ctranslate2.Translator(str(folder / "model"), device="cpu", intra_threads=3)


def download(pair, archive):
    import urllib.request

    version, size, checksum = PACKAGES[pair]
    digest = hashlib.sha256() if len(checksum) == 64 else hashlib.md5(usedforsecurity=False)
    url = f"https://argos-net.com/v1/translate-{pair}-{version}.argosmodel"
    request = urllib.request.Request(url, headers={"User-Agent": "Relay/1.0"})
    with urllib.request.urlopen(request, timeout=60) as remote, archive.open("xb") as out:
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
                if relative in {"metadata.json", "sentencepiece.model", "bpe.model", "README.md", "LICENSE"} or re.fullmatch(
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
    if isinstance(tokenizer, BPETokenizer):
        batches = [tokenizer.encode(parts[i]) for i in indices]
    else:
        batches = tokenizer.encode([parts[i] for i in indices], out_type=str)
    if any(len(tokens) > 500 for tokens in batches):
        raise OverflowError("sentence too long")
    results = engine.translate_batch(batches, beam_size=4, max_batch_size=8,
                                     max_input_length=0, max_decoding_length=1024)
    for i, result in zip(indices, results, strict=True):
        tokens = result.hypotheses[0]
        if not tokens or len(tokens) >= 1024:
            raise RuntimeError("incomplete translation")
        parts[i] = tokenizer.decode(tokens).replace("\u2581", " ").strip()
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
    except ImportError:
        return 78
    except RuntimeError:
        return 70
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
