"""Runs sandbox scripts (skills/sandbox.md): one LOVR process per script, the first one hosts, the rest join.

python tools/sandbox/run.py .workspace/a.lua [b.lua ...] [--headless] [--resolution WxH] [--timeout S]
python tools/sandbox/run.py --model <name> out.png   # sectional sheet of a model, nothing else needed
python tools/sandbox/run.py --live .workspace/x.lua  # runs x.lua in the game started with `lovr . --live`
Prints each script's log; exits nonzero if any failed. Env LOVR = lovr executable (default: lovr on PATH).
"""
import argparse, os, shutil, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WS = ROOT / ".workspace"
PORT = 47777


def live(script, timeout):
    (WS / "live.done").unlink(missing_ok=True)
    shutil.copy(script, WS / "live.tmp")
    (WS / "live.tmp").replace(WS / "live.lua")  # atomic: the game never reads half a file
    deadline = time.monotonic() + timeout
    while not (WS / "live.done").exists():
        if time.monotonic() > deadline:
            print("no reply: is the game running with --live?")
            return 1
        time.sleep(0.1)
    out = (WS / "live.log").read_text(encoding="utf-8", errors="replace")
    print(out, end="")
    return 0 if out.rstrip().endswith("exit 0") else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("scripts", nargs="*")
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--resolution")
    ap.add_argument("--timeout", type=float, default=120)
    ap.add_argument("--model", nargs=2, metavar=("NAME", "OUT"))
    ap.add_argument("--live")
    args = ap.parse_args()
    WS.mkdir(exist_ok=True)
    if args.live:
        return live(args.live, args.timeout)
    if args.model:
        name, out = args.model
        script = WS / f"model_{name}.lua"
        script.write_text(f'screenshot_sectional({name!r}, {Path(out).resolve().as_posix()!r})\n')
        args.scripts, args.headless = [str(script)], True
    if not args.scripts:
        ap.error("no scripts")

    shutil.rmtree(WS / "barriers", ignore_errors=True)
    (WS / "barriers").mkdir()
    names = [Path(s).stem for s in args.scripts]
    lovr = os.environ.get("LOVR", "lovr")
    runs = []
    for i, (script, name) in enumerate(zip(args.scripts, names)):
        cmd = [lovr, str(ROOT), f"--sandbox={Path(script).resolve().as_posix()}", f"--peers={','.join(names)}"]
        if len(args.scripts) > 1:
            cmd.append(f"--host={PORT}" if i == 0 else f"--join=127.0.0.1:{PORT}")
        if args.headless:
            cmd.append("--headless")
        if args.resolution:
            cmd.append(f"--resolution={args.resolution}")
        (WS / f"{name}.log").unlink(missing_ok=True)
        out = open(WS / f"{name}.out.txt", "w")
        runs.append((name, subprocess.Popen(cmd, cwd=ROOT, stdout=out, stderr=subprocess.STDOUT)))
        if i == 0 and len(args.scripts) > 1:
            time.sleep(1)  # let the host listen first

    first_failure = ""
    deadline = time.monotonic() + args.timeout
    while time.monotonic() < deadline and any(p.poll() is None for _, p in runs):
        first_failure = next((n for n, p in runs if p.poll() not in (None, 0)), "")
        if first_failure:
            print(f"{first_failure} failed first; killing the other peers")
            break
        time.sleep(0.2)

    failed = bool(first_failure)
    for name, p in runs:
        print(f"===== {name} =====")
        log = WS / f"{name}.log"
        if log.exists():
            print(log.read_text(encoding="utf-8", errors="replace"), end="")
        else:
            print("(no sandbox log; LOVR output follows)")
            print((WS / f"{name}.out.txt").read_text(encoding="utf-8", errors="replace"), end="")
        if p.poll() is None:
            p.kill()
            print(f"KILLED: {first_failure} failed first" if first_failure else f"KILLED: still running after {args.timeout:g} s")
            failed = True
        elif p.returncode != 0:
            print(f"EXIT CODE: {p.returncode}")
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
