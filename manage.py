"""py manage.py <cmd>: inspect/manage the factory on the VPS (/opt/factory). Shares the VPS with MEV_FLEET (/opt/mev); stay out of it.
  shell <cmd...>          run a shell command in /opt/factory (a single arg is passed raw, so pipes etc. work)
  status                  is the runtime up; per project: tasks done, open beads, unpushed commits, last commit
  log <project> [n]       last n (default 20) commits on a project's master
  beads <project> [args]  run beads.py in a project (default: ready). Read-only use: uncommitted bead files get wiped by the runtime.
  new <project>           create a project from templates/lovr, with a private GitHub repo
"""
import shlex
import subprocess
import sys
from pathlib import Path

SSH_SERVER = "root@2.31.118.160"
SSH = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=3", "-i", str(Path.home() / ".ssh/oli"), SSH_SERVER]
HOME = "/opt/factory"

STATUS = """
shopt -s nullglob
pgrep -f '[r]untime/runtime.py' >/dev/null && echo 'runtime: running' || echo 'runtime: STOPPED'
for p in projects/*/.git; do
  p=$(dirname $p); cd $p
  echo "$(basename $p): $(git rev-list --count --grep='^task(' master) tasks done, $(ls .beads/*.md 2>/dev/null | wc -l) open beads, $(git rev-list --count origin/master..master 2>/dev/null || echo '? (no origin)') unpushed, last: $(git log -1 --format='%cr: %s' master)"
  cd - >/dev/null
done
"""
BEADS = "python3 $(pwd)/.ex6-pinned/$(cut -d' ' -f2 ex6-revision.txt)/_ex6/beads.py"

COMMANDS = {
    "status": lambda: STATUS,
    "log": lambda p, n="20": f"git -C projects/{shlex.quote(p)} log --oneline -{int(n)} master",
    "beads": lambda p, *args: f"B=\"{BEADS}\"; cd projects/{shlex.quote(p)} && $B {shlex.join(args or ['ready'])}",
    "new": lambda p: f"python3 runtime/runtime.py new {shlex.quote(p)}",
}

if __name__ == "__main__":
    cmd, *args = sys.argv[1:] or ["help"]
    if cmd == "shell" and args:
        remote = args[0] if len(args) == 1 else shlex.join(args)
    elif cmd in COMMANDS:
        remote = COMMANDS[cmd](*args)
    else:
        raise SystemExit(__doc__)
    cmd = f"mkdir -p {HOME} && cd {HOME} && {remote}"
    sys.exit(subprocess.run([*SSH, cmd], stdin=subprocess.DEVNULL).returncode)  # Windows ssh waits for stdin EOF
