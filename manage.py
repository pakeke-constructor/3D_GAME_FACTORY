"""py manage.py <cmd...>: runs a shell command on the VPS, inside the factory's dir. Shares the VPS with MEV_FLEET (/opt/mev); stay out of it."""
import shlex
import subprocess
import sys
from pathlib import Path

SSH_SERVER = "root@2.31.118.160"
SSH = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=3", "-i", str(Path.home() / ".ssh/oli"), SSH_SERVER]
HOME = "/opt/slop"

if __name__ == "__main__":
    if not sys.argv[1:]:
        raise SystemExit(__doc__)
    cmd = f"mkdir -p {HOME} && cd {HOME} && {shlex.join(sys.argv[1:]) if len(sys.argv) > 2 else sys.argv[1]}"
    sys.exit(subprocess.run([*SSH, cmd], stdin=subprocess.DEVNULL).returncode)  # Windows ssh waits for stdin EOF
