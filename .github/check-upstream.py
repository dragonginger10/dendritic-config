#!/usr/bin/env python3
"""Check every package in packages/ for a newer upstream version.

Run by .github/workflows/check-upstream.yml. For each package it reads the
pinned version and source from Nix (through .github/update-packages.nix) and
asks upstream for the latest one:

  * a tag or release pin  -> newest GitHub release, else newest git tag
  * a commit pin          -> head of the repo's default branch
  * claude-desktop        -> Anthropic's apt repo
  * a PyPI sdist (fetchPypi) -> the project's latest version on PyPI
  * passthru.upstreamFollows = "<pkg>" -> skipped: its pin is set by that
    package's bump (prosody-snikket follows snikket-server)

With --issues it keeps one open GitHub issue per outdated package (label
`upstream-update`, assigned to the repo owner), comments when a still newer
version appears, and closes the issue once the pin catches up. GitHub emails
the assignee about each of those. Without it, it only prints a report.

Needs `nix` and, with --issues, `gh`. Uses GITHUB_TOKEN when set.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LABEL = "upstream-update"
APT_PACKAGES = (
    "https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages"
)

# Pinned version + source of every package, straight from the Nix files.
EVAL_EXPR = """
let pkgs = import ./.github/update-packages.nix { }; in
builtins.mapAttrs (name: p: {
  version = p.version or null;
  owner = p.src.owner or null;
  repo = p.src.repo or null;
  rev = p.src.rev or null;
  tag = p.src.tag or null;
  url = p.src.url or null;
  follows = p.upstreamFollows or null;
}) pkgs
"""


@dataclass
class Result:
    name: str
    kind: str  # release | branch | apt | follows
    current: str
    latest: str
    link: str
    error: str | None = None

    @property
    def outdated(self) -> bool:
        return self.error is None and self.latest != self.current


RETRIES = 3  # attempts per request
RETRY_STATUS = {429, 500, 502, 503, 504}


def http_get(url: str, api: bool = False) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "upstream-check"})
    if api:
        req.add_header("Accept", "application/vnd.github+json")
        token = os.environ.get("GITHUB_TOKEN")
        if token:
            req.add_header("Authorization", f"Bearer {token}")
    # Retry network blips (timeouts, TLS handshakes, resets) and server-side errors, so
    # one slow answer from PyPI or GitHub doesn't fail the whole run. A 404 or 403 fails
    # at once: retrying won't change it.
    for attempt in range(1, RETRIES + 1):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.read()
        except urllib.error.HTTPError as e:
            if e.code not in RETRY_STATUS or attempt == RETRIES:
                raise
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt == RETRIES:
                raise
        time.sleep(2**attempt)
    raise AssertionError("unreachable")


def gh_api(path: str):
    return json.loads(http_get(f"https://api.github.com/{path}", api=True))


def version_key(v: str):
    """Sort key: 1.10 > 1.9, 1.0 > 1.0rc5, 1.0.1 > 1.0."""
    key = []
    for part in re.findall(r"\d+|[A-Za-z]+", v):
        key.append((1, int(part), "") if part.isdigit() else (0, 0, part.lower()))
    key.append((0.5, 0, ""))  # end of version: above any rc/beta suffix
    return key


def is_prerelease(v: str) -> bool:
    return bool(re.search(r"(alpha|beta|rc|pre|dev)", v, re.I))


def strip_v(tag: str) -> str:
    tag = tag.removeprefix("refs/tags/")
    return tag[1:] if re.match(r"v\d", tag) else tag


def latest_tag(owner: str, repo: str, current: str) -> tuple[str, str]:
    """Newest release (or plain tag) as (version, link)."""
    allow_pre = is_prerelease(current)
    releases = gh_api(f"repos/{owner}/{repo}/releases?per_page=30")
    candidates = [
        (strip_v(r["tag_name"]), r["html_url"])
        for r in releases
        if not r["draft"] and (allow_pre or not r["prerelease"])
    ]
    if not candidates:
        out = subprocess.run(
            ["git", "ls-remote", "--tags", "--refs", f"https://github.com/{owner}/{repo}"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        for line in out.splitlines():
            tag = line.split("refs/tags/", 1)[1]
            if re.search(r"\d", tag):
                candidates.append(
                    (strip_v(tag), f"https://github.com/{owner}/{repo}/releases/tag/{tag}")
                )
        if not allow_pre:
            candidates = [c for c in candidates if not is_prerelease(c[0])] or candidates
    if not candidates:
        raise RuntimeError("no releases or tags upstream")
    return max(candidates, key=lambda c: version_key(c[0]))


def check_github(name: str, info: dict) -> Result:
    owner, repo, rev, version = info["owner"], info["repo"], info["rev"], info["version"]
    if not owner and info["url"]:
        # fetchurl of a GitHub release asset (AppImages)
        m = re.match(r"https://github\.com/([^/]+)/([^/]+)/releases/download/", info["url"])
        if m:
            owner, repo = m.groups()
    pinned_to_commit = bool(rev and re.fullmatch(r"[0-9a-f]{40}", rev))

    if pinned_to_commit:
        meta = gh_api(f"repos/{owner}/{repo}")
        head = gh_api(f"repos/{owner}/{repo}/commits/{meta['default_branch']}")
        sha = head["sha"]
        return Result(
            name,
            "branch",
            rev,
            sha,
            f"https://github.com/{owner}/{repo}/compare/{rev[:12]}...{sha[:12]}",
        )

    latest, link = latest_tag(owner, repo, version)
    # Never report an older upstream as "new".
    if version_key(latest) <= version_key(version):
        latest = version
    return Result(name, "release", version, latest, link)


def check_apt(name: str, info: dict) -> Result:
    text = http_get(APT_PACKAGES).decode()
    versions = [
        m.group(1)
        for stanza in text.split("\n\n")
        if re.search(r"^Package: claude-desktop$", stanza, re.M)
        for m in [re.search(r"^Version: (.+)$", stanza, re.M)]
        if m
    ]
    latest = max(versions, key=version_key)
    if version_key(latest) <= version_key(info["version"]):
        latest = info["version"]
    return Result(name, "apt", info["version"], latest, APT_PACKAGES)


PYPI_URL = re.compile(
    r"(?:mirror://pypi|https://files\.pythonhosted\.org/packages/source)/./([^/]+)/"
)


def check_pypi(name: str, info: dict) -> Result:
    project = PYPI_URL.match(info["url"]).group(1)
    data = json.loads(http_get(f"https://pypi.org/pypi/{project}/json"))
    latest = data["info"]["version"]
    if version_key(latest) <= version_key(info["version"]):
        latest = info["version"]
    return Result(name, "release", info["version"], latest, f"https://pypi.org/project/{project}/")


def check(name: str, info: dict) -> Result:
    if info.get("follows"):
        v = info.get("version") or "?"
        return Result(name, "follows", v, v, "")
    try:
        if info["url"] and "downloads.claude.ai" in info["url"]:
            return check_apt(name, info)
        if info["url"] and PYPI_URL.match(info["url"]):
            return check_pypi(name, info)
        if info["owner"] or (info["url"] and "github.com" in info["url"]):
            return check_github(name, info)
        raise RuntimeError("source is not on GitHub and has no custom check")
    except Exception as e:  # report and keep going with the others
        return Result(name, "?", info.get("version") or "?", "?", "", error=str(e))


def short(r: Result, v: str) -> str:
    return v[:12] if r.kind == "branch" else v


# --- GitHub issues -----------------------------------------------------------


def gh(*args: str) -> str:
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout


def marker(name: str) -> str:
    return f"<!-- upstream-check:{name} -->"


def latest_marker(v: str) -> str:
    return f"<!-- upstream-latest:{v} -->"


def issue_body(r: Result) -> str:
    what = {
        "branch": "New commits on the upstream default branch",
        "release": "New upstream release",
        "apt": "New version in Anthropic's apt repo",
    }[r.kind]
    how = (
        "Bump it by hand: see the comment at the top of `packages/claude.nix`."
        if r.kind == "apt"
        else "Run the **Update packages** workflow (or `nix-update -f .github/update-packages.nix "
        f"{r.name}{' --version=branch' if r.kind == 'branch' else ''}`), "
        "review the diff and merge it."
    )
    return (
        f"{marker(r.name)}\n{latest_marker(r.latest)}\n"
        f"{what} for `packages/{r.name}.nix`.\n\n"
        f"- Pinned: `{short(r, r.current)}`\n"
        f"- Upstream: `{short(r, r.latest)}`\n"
        f"- {r.link}\n\n"
        f"{how}\n\n"
        "This issue closes itself once the pin catches up."
    )


def sync_issues(results: list[Result], assignee: str) -> None:
    gh("label", "create", LABEL, "--color", "5319e7", "--force",
       "--description", "A custom package has a newer upstream version")
    open_issues = json.loads(
        gh("issue", "list", "--label", LABEL, "--state", "open", "--limit", "200",
           "--json", "number,body")
    )
    by_pkg = {}
    for i in open_issues:
        m = re.search(r"<!-- upstream-check:(\S+) -->", i["body"])
        if m:
            by_pkg[m.group(1)] = i

    for r in results:
        if r.error:
            continue
        issue = by_pkg.get(r.name)
        title = f"{r.name}: {short(r, r.current)} → {short(r, r.latest)}"
        if r.outdated and issue is None:
            gh("issue", "create", "--title", title, "--body", issue_body(r),
               "--label", LABEL, "--assignee", assignee)
            print(f"opened issue for {r.name}")
        elif r.outdated and latest_marker(r.latest) not in issue["body"]:
            n = str(issue["number"])
            gh("issue", "edit", n, "--title", title, "--body", issue_body(r))
            gh("issue", "comment", n, "--body",
               f"Upstream moved again: now `{short(r, r.latest)}`. {r.link}")
            print(f"updated issue #{n} for {r.name}")
        elif not r.outdated and issue is not None:
            n = str(issue["number"])
            gh("issue", "close", n, "--comment",
               f"`packages/{r.name}.nix` is now at `{short(r, r.current)}`, matching upstream.")
            print(f"closed issue #{n} for {r.name}")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--issues", action="store_true", help="open/update/close GitHub issues")
    ap.add_argument("--assignee", default=os.environ.get("GITHUB_REPOSITORY_OWNER", ""))
    ap.add_argument("packages", nargs="*", help="only check these packages")
    args = ap.parse_args()

    pinned = json.loads(
        subprocess.run(
            ["nix", "eval", "--json", "--impure", "--expr", EVAL_EXPR],
            cwd=ROOT, check=True, capture_output=True, text=True,
        ).stdout
    )
    names = args.packages or sorted(pinned)
    results = [check(n, pinned[n]) for n in names]

    for r in results:
        if r.error:
            status = f"ERROR  {r.error}"
        elif r.outdated:
            status = f"NEW    {short(r, r.current)} -> {short(r, r.latest)}"
        else:
            status = f"ok     {short(r, r.current)}"
        print(f"{r.name:20} {r.kind:8} {status}")

    if args.issues:
        if not args.assignee:
            sys.exit("--issues needs --assignee (or GITHUB_REPOSITORY_OWNER)")
        sync_issues(results, args.assignee)

    # Fail the run on check errors so GitHub emails about a broken checker too.
    return 1 if any(r.error for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
