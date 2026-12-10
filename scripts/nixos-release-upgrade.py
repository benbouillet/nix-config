#!/usr/bin/env python3
"""Check coordinated NixOS releases and optionally refresh the flake lock."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import tomllib
import urllib.error
import urllib.request
from html.parser import HTMLParser
from pathlib import Path


INPUTS = {
    "nixpkgs": ("NixOS", "nixpkgs", "nixos"),
    "home-manager": ("nix-community", "home-manager", "release"),
    "nixvim": ("nix-community", "nixvim", "nixos"),
    "stylix": ("danth", "stylix", "release"),
}
TIMEOUT = 15
MAX_RESPONSE = 2 * 1024 * 1024


class UpgradeError(Exception):
    pass


class ReleaseLinks(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.releases: set[str] = set()

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag != "a":
            return
        href = dict(attrs).get("href") or ""
        match = re.search(r"channels\.nixos\.org/nixos-(\d{2}\.\d{2})/latest-nixos-", href)
        if match:
            self.releases.add(match.group(1))


def fetch(url: str) -> bytes | None:
    request = urllib.request.Request(url, headers={"User-Agent": "nixos-release-upgrade/1"})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            if response.status != 200:
                raise UpgradeError(f"HTTP {response.status} fetching {url}")
            data = response.read(MAX_RESPONSE + 1)
    except urllib.error.HTTPError as exc:
        if exc.code == 404:
            return None
        raise UpgradeError(f"HTTP {exc.code} fetching {url}") from exc
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        raise UpgradeError(f"network error fetching {url}: {exc}") from exc
    if len(data) > MAX_RESPONSE:
        raise UpgradeError(f"response too large fetching {url}")
    return data


def stable_nixos_release() -> str:
    data = fetch("https://nixos.org/download/")
    if data is None:
        raise UpgradeError("NixOS download page unexpectedly returned 404")
    parser = ReleaseLinks()
    try:
        parser.feed(data.decode("utf-8", errors="strict"))
    except UnicodeDecodeError as exc:
        raise UpgradeError("NixOS download page is not valid UTF-8") from exc
    if len(parser.releases) != 1:
        raise UpgradeError(f"expected one official stable NixOS release, found {sorted(parser.releases)}")
    return next(iter(parser.releases))


def next_release(current: str) -> str:
    year, month = map(int, current.split("."))
    if month not in (5, 11):
        raise UpgradeError(f"unsupported current release calendar month: {current}")
    return f"{year + 1:02d}.05" if month == 11 else f"{year:02d}.11"


def check_metadata(release: str) -> list[str]:
    waiting: list[str] = []
    urls = {
        "nixpkgs": f"https://raw.githubusercontent.com/NixOS/nixpkgs/nixos-{release}/lib/.version",
        "home-manager": f"https://raw.githubusercontent.com/nix-community/home-manager/release-{release}/release.json",
        "nixvim": f"https://raw.githubusercontent.com/nix-community/nixvim/nixos-{release}/version-info.toml",
        "stylix": f"https://raw.githubusercontent.com/danth/stylix/release-{release}/stylix/release.nix",
    }
    for name, url in urls.items():
        data = fetch(url)
        if data is None:
            waiting.append(f"{name}: target branch metadata not published")
            continue
        try:
            text = data.decode("utf-8", errors="strict")
            if name == "nixpkgs":
                ready = text.strip() == release
            elif name == "home-manager":
                metadata = json.loads(text)
                if not isinstance(metadata, dict):
                    raise UpgradeError("malformed home-manager release metadata")
                ready = metadata.get("release") == release and metadata.get("isReleaseBranch") is True
            elif name == "nixvim":
                metadata = tomllib.loads(text)
                if not isinstance(metadata, dict) or not isinstance(metadata.get("versions", {}), dict):
                    raise UpgradeError("malformed nixvim release metadata")
                ready = (
                    metadata.get("release") == release
                    and metadata.get("versions", {}).get(release, {}).get("status") == "stable"
                )
            else:
                ready = bool(re.search(rf'\bdefault\s*=\s*["\']{re.escape(release)}["\']', text))
        except (UnicodeDecodeError, json.JSONDecodeError, tomllib.TOMLDecodeError) as exc:
            raise UpgradeError(f"malformed {name} release metadata") from exc
        if not ready:
            waiting.append(f"{name}: target release metadata is not stable/matching")
    return waiting


def read_inputs(flake_text: str) -> tuple[str, dict[str, str]]:
    references: dict[str, list[str]] = {}
    for name, (owner, repo, prefix) in INPUTS.items():
        pattern = rf'github:{re.escape(owner)}/{re.escape(repo)}/({prefix}-\d{{2}}\.\d{{2}})'
        references[name] = re.findall(pattern, flake_text)
    if any(len(refs) != 1 for refs in references.values()):
        raise UpgradeError("expected exactly one supported branch URL for each coordinated input")
    releases = {refs[0].split("-", 1)[1] for refs in references.values()}
    if len(releases) != 1:
        raise UpgradeError(f"coordinated inputs are not aligned: {references}")
    return next(iter(releases)), {name: refs[0] for name, refs in references.items()}


def replace_inputs(flake_text: str, target: str, refs: dict[str, str]) -> str:
    updated = flake_text
    for name, (owner, repo, prefix) in INPUTS.items():
        old_url = f"{owner}/{repo}/{refs[name]}"
        new_url = f"{owner}/{repo}/{prefix}-{target}"
        if updated.count(old_url) != 1:
            raise UpgradeError(f"expected one flake URL for {name}")
        updated = updated.replace(old_url, new_url)
    return updated


def translate(inputs: dict, names: dict[str, str]) -> None:
    for key, value in inputs.items():
        if isinstance(value, str):
            if value not in names:
                raise UpgradeError(f"candidate lock has unmapped input reference {value}")
            inputs[key] = names[value]


def merge_lock(original: dict, candidate: dict) -> dict:
    old_root = original["nodes"][original["root"]]
    new_root = candidate["nodes"][candidate["root"]]
    if not all(name in old_root["inputs"] and name in new_root["inputs"] for name in INPUTS):
        raise UpgradeError("lock root does not map all four coordinated inputs")

    names = {name: old_root["inputs"][name] for name in INPUTS}
    target_nodes = set(new_root["inputs"].values())
    allocated = set(original["nodes"])
    for node_name in candidate["nodes"]:
        if node_name == candidate["root"] or node_name in target_nodes:
            continue
        unique = node_name
        suffix = 2
        while unique in allocated:
            unique = f"{node_name}_{suffix}"
            suffix += 1
        names[node_name] = unique
        allocated.add(unique)
    for input_name in INPUTS:
        names[new_root["inputs"][input_name]] = old_root["inputs"][input_name]

    merged = json.loads(json.dumps(original))
    for input_name in INPUTS:
        candidate_ref = new_root["inputs"][input_name]
        node = json.loads(json.dumps(candidate["nodes"][candidate_ref]))
        translate(node.get("inputs", {}), names)
        merged["nodes"][names[candidate_ref]] = node
    for candidate_name, node in candidate["nodes"].items():
        if candidate_name == candidate["root"] or candidate_name in target_nodes:
            continue
        copied = json.loads(json.dumps(node))
        translate(copied.get("inputs", {}), names)
        merged["nodes"][names[candidate_name]] = copied
    merged_root = merged["nodes"][merged["root"]]
    for input_name in INPUTS:
        merged_root["inputs"][input_name] = names[new_root["inputs"][input_name]]
    return merged


def minimal_flake(target: str) -> str:
    entries = []
    for name, (owner, repo, prefix) in INPUTS.items():
        entries.append(f'    {name}.url = "github:{owner}/{repo}/{prefix}-{target}";')
    entries.extend(
        [
            '    home-manager.inputs.nixpkgs.follows = "nixpkgs";',
            '    nixvim.inputs.nixpkgs.follows = "nixpkgs";',
            '    stylix.inputs.nixpkgs.follows = "nixpkgs";',
        ]
    )
    return "{\n  inputs = {\n" + "\n".join(entries) + "\n  };\n  outputs = { ... }: {};\n}\n"


def verify_candidate(candidate: dict, target: str) -> None:
    root = candidate["nodes"][candidate["root"]]
    for name, (owner, repo, prefix) in INPUTS.items():
        ref = root["inputs"][name]
        node = candidate["nodes"][ref]
        original = node.get("original", {})
        locked = node.get("locked", {})
        if (original.get("owner"), original.get("repo"), original.get("ref")) != (
            owner,
            repo,
            f"{prefix}-{target}",
        ):
            raise UpgradeError(f"candidate lock does not pin requested {name} branch")
        if not locked.get("rev") or not locked.get("narHash"):
            raise UpgradeError(f"candidate lock lacks authoritative pin for {name}")


def write_pair(flake_path: Path, lock_path: Path, flake_text: str, lock_bytes: bytes) -> None:
    staged: list[tuple[Path, Path]] = []
    try:
        for destination, content in ((flake_path, flake_text.encode()), (lock_path, lock_bytes)):
            fd, temp_name = tempfile.mkstemp(prefix=f".{destination.name}.", dir=destination.parent)
            temp_path = Path(temp_name)
            os.chmod(temp_path, destination.stat().st_mode & 0o777)
            with os.fdopen(fd, "wb") as stream:
                stream.write(content)
            staged.append((temp_path, destination))
        for temp_path, destination in staged:
            os.replace(temp_path, destination)
    finally:
        for temp_path, _ in staged:
            temp_path.unlink(missing_ok=True)


def apply_update(root: Path, target: str, refs: dict[str, str]) -> None:
    flake_path, lock_path = root / "flake.nix", root / "flake.lock"
    original_flake = flake_path.read_text()
    original_lock_bytes = lock_path.read_bytes()
    original_lock = json.loads(original_lock_bytes)
    new_flake = replace_inputs(original_flake, target, refs)

    temp_base = Path("/tmp/opencode") if Path("/tmp/opencode").is_dir() else None
    with tempfile.TemporaryDirectory(prefix="nixos-release-", dir=temp_base) as temp_dir:
        work = Path(temp_dir)
        home = work / "home"
        home.mkdir()
        (work / "flake.nix").write_text(minimal_flake(target))
        env = os.environ.copy()
        env.update({"HOME": str(home), "NIX_CONFIG": "access-tokens =\n"})
        env["PWD"] = str(work)
        try:
            subprocess.run(["nix", "flake", "lock", f"path:{work}"], cwd=work, env=env, check=True, timeout=300)
        except (OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as exc:
            raise UpgradeError(f"isolated public flake lock generation failed: {exc}") from exc
        candidate = json.loads((work / "flake.lock").read_bytes())
        verify_candidate(candidate, target)
        merged = merge_lock(original_lock, candidate)
        lock_bytes = (json.dumps(merged, indent=2, sort_keys=True) + "\n").encode()
    write_pair(flake_path, lock_path, new_flake, lock_bytes)


def write_github_output(path: Path, ready: bool, current: str, target: str) -> None:
    with path.open("a", encoding="utf-8") as stream:
        stream.write(f"ready={'true' if ready else 'false'}\n")
        stream.write(f"current={current}\n")
        stream.write(f"target={target}\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="update only flake.nix and flake.lock")
    parser.add_argument("--github-output", type=Path, help="append readiness outputs for GitHub Actions")
    parser.add_argument("--repo", type=Path, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    root = args.repo.resolve() if args.repo else Path(__file__).resolve().parent.parent
    try:
        current, refs = read_inputs((root / "flake.nix").read_text())
        target = next_release(current)
        official = stable_nixos_release()
        if official != target:
            waiting = [f"NixOS: official stable release is {official}; waiting for {target}"]
        else:
            waiting = check_metadata(target)
        ready = not waiting
        print(f"Current coordinated release: {current}; next target: {target}")
        if waiting:
            print("Waiting:")
            for item in waiting:
                print(f"- {item}")
        else:
            print(f"Ready: all four projects report stable support for {target}")
        if args.github_output:
            write_github_output(args.github_output, ready, current, target)
        if args.apply:
            if not ready:
                raise UpgradeError("refusing --apply before all readiness checks pass")
            apply_update(root, target, refs)
            print(f"Updated flake.nix and flake.lock to {target}")
        return 0
    except (OSError, json.JSONDecodeError, UpgradeError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
