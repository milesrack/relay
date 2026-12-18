"""Download, verify, load, and translate every pinned model in isolated storage."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HELPER = Path(__file__).resolve().parents[1] / "Resources" / "local_translate.py"
PACKAGES = json.loads(HELPER.with_name("argos_catalogue.json").read_text())
ENGLISH = "Good morning. The library is open today."
# Use a native fixture where the reverse model's output is unreliable.
SOURCE_FIXTURES = {
    "az": "Kitabxana bu gün açıqdır.",
    "sw": "Maktaba imefunguliwa leo.",
}


def run_helper(action, pair, directory, source=""):
    return subprocess.run(
        [sys.executable, "-IB", str(HELPER), action, pair, directory],
        input=source, text=True, capture_output=True, timeout=900,
    )


def probe(pair, source):
    with tempfile.TemporaryDirectory(prefix="relay-model-") as directory:
        for _ in range(2):
            result = run_helper("install", pair, directory)
            if result.returncode != 69:
                break
        if result.returncode:
            raise ValueError(f"install {result.returncode}: {result.stderr.strip()}")
        result = run_helper("translate", pair, directory, source)
        output = result.stdout.strip()
        if (result.returncode or len(output) < 3 or not any(c.isalpha() for c in output)
                or re.search(r"<unk>|\ufffd", output) or output.casefold() == source.casefold()):
            raise ValueError(f"translate {result.returncode}: {output!r} {result.stderr.strip()}")
        words = set(re.findall(r"[a-z]+", output.lower()))
        if pair.endswith("_en") and ("library" not in words or not words & {"open", "opens", "opened"}):
            raise ValueError(f"unexpected English smoke output: {output!r}")
        return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    samples = {"en": ENGLISH}
    passed, failed = {}, {}

    def check(task):
        pair, source = task
        if not source:
            return pair, None, "no working source-language sample"
        try:
            return pair, probe(pair, source), None
        except (ValueError, subprocess.TimeoutExpired) as error:
            return pair, None, str(error)

    with ThreadPoolExecutor(max_workers=args.jobs) as executor:
        groups = [[key for key in PACKAGES if key.startswith("en_")],
                  [key for key in PACKAGES if not key.startswith("en_")]]
        for group in groups:
            jobs = ((key, samples.get(key.split("_")[0])) for key in group)
            for pair, output, error in executor.map(check, jobs):
                print(f"{pair}: {error or output}", flush=True)
                if error:
                    failed[pair] = error
                else:
                    passed[pair] = output
                    if pair.startswith("en_"):
                        target = pair.split("_")[1]
                        samples[target] = SOURCE_FIXTURES.get(target, output)
    print(f"{len(passed)}/{len(PACKAGES)} models passed; failures: {', '.join(failed) or 'none'}")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
