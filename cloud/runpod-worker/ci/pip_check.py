"""`pip check` for the image's deps stage.

    python3 pip_check.py --save-baseline base.txt     # before installing the lock: record the base image's state
    python3 pip_check.py --baseline base.txt          # after: fail on any NEW problem

Problems the pytorch/pytorch base image already had (its dev tools) are not ours: they are recorded before the lock is
installed and only new lines fail. Anything missing and any version conflict fails the build.
Stdlib only.
"""

from __future__ import annotations

import argparse
import subprocess
import sys


def pip_check_lines() -> list[str]:
    proc = subprocess.run([sys.executable, "-m", "pip", "check"], capture_output=True, text=True)
    lines = [line.strip() for line in (proc.stdout + proc.stderr).splitlines() if line.strip()]
    return [line for line in lines if not line.startswith("No broken requirements")]


def new_problems(lines: list[str], baseline: set[str]) -> list[str]:
    return [line for line in lines if line not in baseline]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--save-baseline")
    group.add_argument("--baseline")
    args = parser.parse_args(argv)
    lines = pip_check_lines()
    if args.save_baseline:
        with open(args.save_baseline, "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + ("\n" if lines else ""))
        print(f"pip check baseline: {len(lines)} pre-existing line(s) in the base image")
        return 0
    with open(args.baseline, encoding="utf-8") as fh:
        baseline = {line.strip() for line in fh if line.strip()}
    problems = new_problems(lines, baseline)
    for line in problems:
        print(f"pip check: {line}", file=sys.stderr)
    print(f"pip check: {len(problems)} new problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
