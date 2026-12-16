"""Fetch pinned voice assets or check an offline iPhone bundle. Never runs Core ML."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess
from tempfile import NamedTemporaryFile

SOURCE = Path(__file__).resolve().parents[1] / "Resources" / "LumiVoice"
DIGESTS = {
    "manifest.json": "2efa995e1995bf0ed4b7498f9906f215a0c44def7932c4197d44aab8340e4635",
    "LICENSE.txt": "0d944a9110fed9a9602d60e0423a272903e7bd21ab060490774efc77c2275e9f",
}


def check(condition, message):
    if not condition:
        raise SystemExit("Voice assets: " + message)


def digest(path):
    value = sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 512), b""):
            value.update(block)
    return value.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--bundle", type=Path, help="verify this LumiVoice directory without downloads")
    args = parser.parse_args()
    base = args.bundle or SOURCE
    for name, expected in DIGESTS.items():
        check(digest(base / name) == expected, name)
    check(digest(base / "NOTICE.txt") == digest(SOURCE / "NOTICE.txt"), "attribution")
    manifest = json.loads((base / "manifest.json").read_text())
    url = "https://huggingface.co/{source}/resolve/{revision}/".format(**manifest)
    root = base / "Data"
    check(not root.is_symlink(), "unexpected Data symlink")
    files = manifest["files"]
    check(len(files) == len({row["path"] for row in files}) == 28, "manifest")

    def ensure(row):
        path = root / row["path"]
        check(root.resolve() in path.resolve().parents and not path.is_symlink(), "unsafe path")
        if not path.exists():
            check(not args.verify_only and not args.bundle, "missing " + row["path"])
            path.parent.mkdir(parents=True, exist_ok=True)
            with NamedTemporaryFile(dir=path.parent, delete=False) as handle:
                tmp = Path(handle.name)
            try:
                subprocess.run([
                    "curl", "--fail", "--location", "--silent", "--show-error", "--retry", "3",
                    "--proto", "=https", "--proto-redir", "=https", "--max-time", "600",
                    # curl applies this limit to intermediate redirect bodies as well.
                    # Some are larger than the smallest Core ML metadata files.
                    "--max-filesize", str(max(16384, row["bytes"])), "--output", str(tmp), url + row["path"]
                ], check=True)
                check(tmp.stat().st_size == row["bytes"] and digest(tmp) == row["sha256"], row["path"])
                tmp.chmod(0o644)
                os.link(tmp, path)
            finally:
                tmp.unlink(missing_ok=True)
        check(path.stat().st_size == row["bytes"] and digest(path) == row["sha256"], row["path"])

    with ThreadPoolExecutor(max_workers=4) as executor:
        list(executor.map(ensure, files))
    actual = {p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file()}
    check(actual == {i["path"] for i in files}, "unexpected files")
    # Keep the hand-written Swift bindings in sync with each static MIL signature.
    for model, result, inputs in [
        ("DurationPredictor_v2", "duration", ["style_dp", "text_ids", "text_mask"]),
        ("TextEncoder_v2", "text_emb", ["style_ttl", "text_ids", "text_mask"]),
        ("VectorEstimator_v2", "denoised_latent", ["current_step", "latent_mask", "noisy_latent",
                                                  "style_ttl", "text_emb", "text_mask", "total_step"]),
        ("Vocoder", "wav", ["latent"]),
    ]:
        graph = (root / (model + ".mlmodelc") / "model.mil").read_text()
        main_sig = next(line for line in graph.splitlines() if "func main<" in line).split(")", 1)[0]
        check(all("> " + name in main_sig for name in inputs) and "} -> (" + result + ");" in graph, model)
    config = json.loads((root / "tts.json").read_text())
    ae, ttl = config["ae"], config["ttl"]
    check((ae["sample_rate"], ae["base_chunk_size"], ttl["latent_dim"], ttl["chunk_compress_factor"])
          == (44100, 512, 24, 6), "model dimensions")
    for profile in (root / "voice_styles").glob("*.json"):
        style = json.loads(profile.read_text())
        check(style["style_ttl"]["dims"] == [1, 50, 256] and style["style_dp"]["dims"] == [1, 8, 16], profile.name)
    print("Supertonic 3 · 28 verified files · 4 static interfaces · 10 profiles")


if __name__ == "__main__":
    main()
