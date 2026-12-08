"""Initialize private profiles or run the Flutter app / Go API from a profile."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parents[1]
PROFILES = ("local", "test", "prod")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("init", "app", "api"))
    parser.add_argument("profile", choices=PROFILES, nargs="?")
    parser.add_argument("--listen", default="127.0.0.1:8090", help="Go API listen address")
    args = parser.parse_args()
    if args.action == "init":
        for name in PROFILES:
            target = ROOT / f".env.{name}"
            try:
                with target.open("x", encoding="utf-8") as file:
                    file.write((ROOT / "deploy/profiles" / f"{name}.env.example").read_text(encoding="utf-8"))
            except FileExistsError:
                continue
        return 0
    if not args.profile:
        parser.error("Choose local, test or prod.")
    profile = ROOT / f".env.{args.profile}"
    if not profile.is_file():
        parser.error("Run the init action first.")
    if args.action == "api":
        env = dict(os.environ, STUDY_PROFILE_FILE=str(profile))
        return subprocess.call(["go", "run", ".", "serve", f"--http={args.listen}",
                                f"--dir=./pb_data/{args.profile}"], cwd=ROOT / "api", env=env)
    # Pass only the public API origin to Flutter. Never compile backend secrets.
    lines = profile.read_text(encoding="utf-8-sig").splitlines()
    urls = [line.partition("=")[2].strip().strip("\"'") for line in lines if line.startswith("API_BASE_URL=")]
    if len(urls) != 1:
        parser.error("Set API_BASE_URL once in the profile.")
    # Flutter on Windows is a batch launcher. Accept only origin characters.
    if not re.fullmatch(r"https?://(?:[A-Za-z0-9.-]+|\[[0-9A-Fa-f:]+\])(?::[0-9]+)?/?", urls[0]):
        parser.error("Set API_BASE_URL to an HTTP(S) origin.")
    try:
        origin = urlsplit(urls[0])
        port = origin.port
    except ValueError:
        parser.error("Invalid host or port in API_BASE_URL.")
    if port == 0 or (args.profile != "local" and origin.scheme != "https"):
        parser.error("Set a valid API origin; test and prod require HTTPS.")
    flutter = shutil.which("flutter")
    if not flutter:
        parser.error("Flutter is missing from PATH.")
    return subprocess.call([flutter, "run", f"--dart-define=API_BASE_URL={urls[0]}"], cwd=ROOT)


if __name__ == "__main__":
    raise SystemExit(main())
