"""
VPS task loop. Round-robins over `projects/*/`, doing one ready bead per project per pass:
1 bead = 1 agent = 1 branch, fast-forwarded into master. Master is the SSOT; anything uncommitted is discarded on reset.
Usage: python runtime/runtime.py [new <project_id>]. Uses the ex6 pinned in ex6-revision.txt; set EX6_DIR to use a local checkout.
"""
import os, sys, time, glob, shutil, subprocess, traceback
from collections import Counter
from pathlib import Path

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECTS = os.path.join(ROOT, "projects")


def pinned_ex6():
    url, rev = open(os.path.join(ROOT, "ex6-revision.txt")).read().split()
    path = os.path.join(ROOT, ".ex6-pinned", rev)
    if not os.path.isdir(path):
        shutil.rmtree(path + ".tmp", ignore_errors=True) # left over from an interrupted clone
        subprocess.run(["git", "clone", "-q", url, path + ".tmp"], check=True)
        subprocess.run(["git", "checkout", "-q", "--detach", rev], cwd=path + ".tmp", check=True)
        os.replace(path + ".tmp", path)
    return path


sys.path.insert(0, os.environ.get("EX6_DIR") or pinned_ex6())
import ex6
from _ex6 import beads, skills, provider_util

os.environ.setdefault("EX6_INVOKES_DB", str(ex6.get_folder("provider_util") / "invokes2.db"))
provider_util.configure_invoke_logging(True, path=os.environ["EX6_INVOKES_DB"])
from _ex6.agents_long_horizon import run
import agents

MAX_ATTEMPTS = 3 # per bead, per process. Stops a bead that never closes from burning tokens forever.
SIMPLIFY_LINES = 300


def log(*args):
    print(time.strftime("[%Y-%m-%d %H:%M:%S]"), *args, flush=True)


def git(proj, *args):
    try:
        return subprocess.run(["git", *args], cwd=proj, check=True, capture_output=True, text=True, encoding="utf-8").stdout.strip()
    except subprocess.CalledProcessError as e:
        raise RuntimeError(f"git {' '.join(args)}: {e.stderr.strip()}") from e


def reset(proj):
    git(proj, "checkout", "-f", "master")
    git(proj, "clean", "-fd")


def ready_beads():
    return [l.split()[0] for l in beads.run(["ready"]) if not l.startswith(("!", "(none)"))]


def lines_since_simplify(proj):
    base = git(proj, "log", "-1", "--format=%H", r"--grep=^\[simplify\]", "master") or git(proj, "rev-list", "--max-parents=0", "master")
    stat = git(proj, "diff", "--numstat", base, "master", "--", ".", ":!.beads", ":!notes", ":!*.md") # code only
    return base, sum(int(l.split("\t")[0]) for l in stat.splitlines() if not l.startswith("-"))


def next_task(proj, attempts):
    """(key, prompt, commit msg) of the next thing to do, or None."""
    base, n = lines_since_simplify(proj)
    if n > SIMPLIFY_LINES and attempts[proj, f"simplify@{base}"] < MAX_ATTEMPTS:
        return f"simplify@{base}", agents.SIMPLIFY_PROMPT.format(base=base), "[simplify]"
    for i in ready_beads():
        if attempts[proj, i] < MAX_ATTEMPTS:
            return i, agents.task_prompt(i), f"task({i})"


def step(app, proj, attempts):
    """Do one task in proj on a fresh branch, then fast-forward master. Returns False if there was nothing to do."""
    os.chdir(proj) # beads.py and some ex6 tools work on cwd
    reset(proj)
    skills._skills_dir = Path(proj, "skills") # ex6 fixes it at import; skills are per project
    skills.refresh_skill_doc()
    task = next_task(proj, attempts)
    if not task:
        if git(proj, "rev-list", "--count", "origin/master..master") != "0":
            git(proj, "push", "-q", "origin", "master") # retry backups even when no tasks remain
        return False
    key, prompt, msg = task
    attempts[proj, key] += 1
    log(os.path.basename(proj), key, f"(attempt {attempts[proj, key]})")
    git(proj, "checkout", "-B", "task")
    summary = run(agents.main_agent(app, proj), prompt)
    if not summary:
        raise RuntimeError("agent ended with no reply (provider error?)")
    git(proj, "add", "-A")
    git(proj, "commit", "--allow-empty", "-m", f"{msg}\n\n{summary}")
    git(proj, "checkout", "master")
    git(proj, "merge", "--ff-only", "task")
    git(proj, "push", "-q", "origin", "master")
    return True


def loop():
    app = ex6.App()
    app.long_horizon = True
    os.makedirs(PROJECTS, exist_ok=True)
    os.chdir(PROJECTS) # _load_plugins also loads cwd/_ex6; this repo's _ex6/ is for the TUI, so skip it
    ex6._load_plugins(app)
    attempts = Counter() # (proj, key) -> tries; in-memory on purpose: a restart retries everything.
    while True:
        worked = False
        for proj in sorted(os.path.dirname(p) for p in glob.glob(os.path.join(PROJECTS, "*", ".git"))):
            try:
                worked |= step(app, proj, attempts)
            except Exception: # the next reset() discards the attempt
                log(os.path.basename(proj), "failed:\n" + traceback.format_exc())
        if not worked:
            time.sleep(10)


def new_project(project_id):
    proj = os.path.join(PROJECTS, project_id)
    shutil.copytree(os.path.join(ROOT, "templates", "lovr"), proj)
    git(proj, "init", "-b", "master")
    git(proj, "add", "-A")
    git(proj, "commit", "-m", "init from template")
    subprocess.run(["gh", "repo", "create", project_id, "--private", "--source", proj, "--remote", "origin", "--push"], check=True)
    log(f"created {proj}")


if __name__ == "__main__":
    if sys.argv[1:2] == ["new"]:
        new_project(sys.argv[2])
    else:
        loop()
