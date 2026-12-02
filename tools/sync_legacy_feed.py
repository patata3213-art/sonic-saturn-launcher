#!/usr/bin/env python3
"""Sync game/ to sandbox/ in a Pages checkout before committing both feeds together.

Run with Python 3 and Godot 4.3. Set SATURN_RELEASE_PASSWORD in the release
environment, then run: python tools/sync_legacy_feed.py PATH_TO_PAGES --godot GODOT
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

BLOCK_SIZE = 2 * 1024 * 1024
HELPER = Path(__file__).with_name("legacy_resource.gd").resolve()


def version(value):
    if not isinstance(value, str) or not re.fullmatch(r"[0-9]+(?:\.[0-9]+)*", value):
        raise ValueError(f"Invalid version {value!r}")
    parts = [int(n) for n in value.split(".")]
    while len(parts) > 1 and parts[-1] == 0:
        parts.pop()
    return tuple(parts)


def resources(manifest):
    """Match logical versions even when a publisher reuses a filename across releases."""
    base = version(manifest["base"])
    runtime = manifest["runtime"]
    if type(runtime) is not int or runtime < 0:
        raise ValueError("Invalid runtime")
    files = {("runtime", runtime): manifest["exe"], ("base", base): manifest["pck"]}
    last = base
    for patch in manifest["patches"]:
        release = version(patch["version"])
        if release <= last:
            raise ValueError("Patches must follow the base in ascending order")
        files[("patch", base, release)] = patch["file"]
        last = release
    if last != version(manifest["version"]):
        raise ValueError("The base and patches must reach the announced version")
    if len(set(files.values())) != len(files):
        raise ValueError("Each resource must have its own filename")
    for filename in files.values():
        for part in filename.split("/"):
            if not re.fullmatch(r"[A-Za-z0-9_.-]+", part) or part in (".", ".."):
                raise ValueError(f"Unsupported resource name {filename!r}")
    return files


def read_blocks(root, entries):
    output = bytearray()
    for entry in entries:
        name = entry["hash"]
        if not re.fullmatch(r"[0-9a-f]{64}", name):
            raise ValueError("Invalid block identifier")
        block = (root / "parts" / name).read_bytes()
        if len(block) != entry["bytes"] or hashlib.sha256(block).hexdigest() != name:
            raise ValueError(f"Incomplete or corrupt block {name}")
        output.extend(block)
    if not output:
        raise ValueError("Expected a non-empty, chunked resource")
    return output


def sync(pages, godot):
    if not os.environ.get("SATURN_RELEASE_PASSWORD"):
        raise ValueError("Set SATURN_RELEASE_PASSWORD in the release environment")
    modern, legacy = pages / "sandbox", pages / "game"
    old_path = legacy / "version.json"
    source_path = modern / "version.json"
    old_bytes = old_path.read_bytes()
    source_bytes = source_path.read_bytes()
    old = json.loads(old_bytes)
    new = json.loads(source_bytes)
    if version(new["version"]) < version(old["version"]):
        raise ValueError("Refusing to downgrade the legacy feed")
    source_files, old_files = resources(new), resources(old)
    if any(n.endswith(".k4") for n in source_files.values()):
        raise ValueError("Expected an unencrypted sandbox channel")
    if any(not n.endswith(".k4") for n in old_files.values()):
        raise ValueError("Expected an encrypted legacy channel")
    if version(new["version"]) == version(old["version"]) and source_files.keys() != old_files.keys():
        raise ValueError("Bump the game version before changing the base, runtime, or patches")
    manifest = dict(new, exe=new["exe"] + ".k4", pck=new["pck"] + ".k4",
                    patches=[dict(patch, file=patch["file"] + ".k4") for patch in new["patches"]],
                    launcher={"version": "1.1.0"}, chunks={})
    # Stage on the destination filesystem. Only publish the manifest after every
    # referenced block is in place and the full release has passed round-trip checks.
    with tempfile.TemporaryDirectory(dir=legacy, prefix=".sync-") as directory:
        stage = Path(directory)
        clear = stage / "source.data"
        cipher = stage / "resource.k4"
        pending = stage / "parts"
        pending.mkdir()
        for identity, name in source_files.items():
            clear.write_bytes(read_blocks(modern, new["chunks"][name]))
            reuse = identity in old_files
            if reuse:
                entries = old["chunks"][old_files[identity]]
                cipher.write_bytes(read_blocks(legacy, entries))
            subprocess.run([godot, "--headless", "--path", str(stage), "--script", str(HELPER),
                            "--", str(legacy / "controllo.k4"), "verify" if reuse else "encode",
                            str(clear), str(cipher)], check=True)
            if not reuse:
                entries = []
                with cipher.open("rb") as stream:
                    while block := stream.read(BLOCK_SIZE):
                        digest = hashlib.sha256(block).hexdigest()
                        entries.append({"hash": digest, "bytes": len(block)})
                        target = legacy / "parts" / digest
                        if not target.exists():
                            (pending / digest).write_bytes(block)
                        elif target.read_bytes() != block:
                            raise ValueError(f"Corrupt saved block {digest}")
            manifest["chunks"][name + ".k4"] = entries
        if old_path.read_bytes() != old_bytes or source_path.read_bytes() != source_bytes:
            raise RuntimeError("Release manifests changed during staging. Retry with a fresh checkout.")
        if manifest == old:
            print(f"Both feeds already serve {new['version']}.")
            return
        output = stage / "version.json"
        output.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        for part in pending.iterdir():
            part.replace(legacy / "parts" / part.name)
        output.replace(old_path)
    print(f"Legacy feed staged for {new['version']}. Commit game/ and sandbox/ together.")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("pages", type=Path, help="Checkout containing sandbox/ and game/")
    cli.add_argument("--godot", default="godot", help="Path to Godot 4.3")
    args = cli.parse_args()
    sync(args.pages.resolve(), args.godot)
