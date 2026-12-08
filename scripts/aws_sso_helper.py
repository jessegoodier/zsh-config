#!/usr/bin/env python3
"""Sign in an AWS profile and open the SSO device page with the code filled in.

``creds login`` prints the device URL and the user code, then opens the URL
without the code. It calls ``/usr/bin/open`` by absolute path, so this runs
``creds`` under a seatbelt that blocks that binary and opens the page itself
with ``?user_code=`` added. Profiles that use ``sso_start_url`` or
``sso_session`` are handed to ``aws sso login``, which already opens that URL.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

VISIT_RE = re.compile(r"visit:\s+(https://\S+)")
CODE_RE = re.compile(r"Enter this code when prompted:\s+(\S+)")
CRED_RE = re.compile(r"creds\s+get\b.*--credential(?:\s+|=)(\S+)")

# Inherited by creds. Blocks only its browser open; the daemon socket stays allowed.
SANDBOX_PROFILE = """
(version 1)
(allow default)
(deny process-exec (literal "/usr/bin/open"))
""".strip()


@dataclass(frozen=True)
class CredsLogin:
    credential: str


@dataclass(frozen=True)
class AwsSsoLogin:
    profile: str


def parse_aws_config(text: str) -> dict[str, dict[str, str]]:
    """Profile sections only. ``[default]`` is included; ``[sso-session ...]`` is not."""
    profiles: dict[str, dict[str, str]] = {}
    current: dict[str, str] | None = None
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("[") and line.endswith("]"):
            header = line[1:-1].strip()
            if header == "default":
                current = profiles.setdefault("default", {})
            elif header.startswith("profile "):
                current = profiles.setdefault(
                    header.removeprefix("profile ").strip(), {}
                )
            else:
                current = None
            continue
        if current is None or "=" not in line:
            continue
        key, value = line.split("=", 1)
        current[key.strip()] = value.strip()
    return profiles


def resolve_login(
    profiles: dict[str, dict[str, str]], profile: str
) -> CredsLogin | AwsSsoLogin:
    """Follow ``source_profile`` until a credsd command or an Identity Center profile."""
    seen: set[str] = set()
    current = profile
    while True:
        if current in seen:
            raise ValueError(f"profile cycle involving {current}")
        seen.add(current)
        section = profiles.get(current)
        if section is None:
            raise ValueError(f"no AWS profile {current!r}")
        match = CRED_RE.search(section.get("credential_process", ""))
        if match:
            return CredsLogin(match.group(1))
        if section.get("sso_start_url") or section.get("sso_session"):
            return AwsSsoLogin(current)
        parent = section.get("source_profile")
        if parent:
            current = parent
            continue
        raise ValueError(f"{profile} does not use credsd or IAM Identity Center")


def with_user_code(url: str, code: str) -> str:
    """The verification URL AWS calls ``verificationUriComplete``."""
    if "user_code=" in url:
        return url
    if "#" in url:
        base, fragment = url.split("#", 1)
        joiner = "&" if "?" in fragment else "?"
        return f"{base}#{fragment}{joiner}user_code={code}"
    joiner = "&" if "?" in url else "?"
    return f"{url}{joiner}user_code={code}"


def device_url_from_text(text: str) -> str | None:
    visit = VISIT_RE.search(text)
    user = CODE_RE.search(text)
    if visit is None or user is None:
        return None
    return with_user_code(visit.group(1), user.group(1))


def _open_url(url: str) -> None:
    subprocess.Popen(
        ["/usr/bin/open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    )


def _relay_creds(proc: subprocess.Popen[bytes]) -> None:
    assert proc.stderr is not None
    fd = proc.stderr.fileno()
    pending = b""
    opened = False
    while True:
        # os.read returns what is available; BufferedReader.read(n) waits for n bytes.
        chunk = os.read(fd, 4096)
        if not chunk:
            break
        os.write(2, chunk)
        pending += chunk
        if opened:
            continue
        url = device_url_from_text(pending.decode("utf-8", errors="replace"))
        if url is None:
            continue
        _open_url(url)
        opened = True
        print("opened the device page with the code filled in", file=sys.stderr)


def run_creds_login(credential: str) -> int:
    creds = shutil.which("creds")
    if creds is None:
        raise SystemExit("creds is not on PATH")
    cmd = [creds, "login", "--credential", credential]
    sandbox = Path("/usr/bin/sandbox-exec")
    if sys.platform == "darwin" and sandbox.is_file():
        cmd = [str(sandbox), "-p", SANDBOX_PROFILE, *cmd]
    else:
        print(
            "could not block creds from opening the bare device page; a second tab may open",
            file=sys.stderr,
        )
    proc = subprocess.Popen(cmd, stdin=None, stdout=None, stderr=subprocess.PIPE)
    try:
        _relay_creds(proc)
    except KeyboardInterrupt:
        proc.terminate()
        proc.wait()
        return 130
    return proc.wait()


def run_aws_sso_login(profile: str) -> int:
    aws = shutil.which("aws")
    if aws is None:
        raise SystemExit("aws is not on PATH")
    return subprocess.run(
        [aws, "sso", "login", "--profile", profile], check=False
    ).returncode


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Sign in an AWS profile. For credsd SSO, open the device page with the "
            "user code already in the URL."
        )
    )
    parser.add_argument(
        "--profile",
        default=os.environ.get("AWS_PROFILE"),
        help="AWS profile (default: $AWS_PROFILE)",
    )
    parser.add_argument(
        "--config",
        type=Path,
        default=Path.home() / ".aws" / "config",
        help="AWS config file (default: ~/.aws/config)",
    )
    args = parser.parse_args(argv)
    if not args.profile:
        parser.error("pass --profile or set AWS_PROFILE")
    try:
        profiles = parse_aws_config(args.config.read_text())
        target = resolve_login(profiles, args.profile)
    except (OSError, ValueError) as exc:
        print(f"aws-sso-helper: {exc}", file=sys.stderr)
        return 1
    if isinstance(target, CredsLogin):
        print(
            f"signing in credsd credential {target.credential} for profile {args.profile}",
            file=sys.stderr,
        )
        return run_creds_login(target.credential)
    print(f"signing in IAM Identity Center profile {target.profile}", file=sys.stderr)
    return run_aws_sso_login(target.profile)


if __name__ == "__main__":
    raise SystemExit(main())
