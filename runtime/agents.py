import ex6
from ex6 import Context
from _ex6.agents import ASTRA, READ, WRITE, SHELL, SUBAGENTS
from _ex6.tools import handoff, ENV_PROMPT, AGENTS_MD
from _ex6.beads import BD_PROMPT
from _ex6.reminders import context_usage_reminder
from _ex6.agents_long_horizon import TASK_SYSTEM_PROMPT, MAIN_PROMPT


BEADS = ex6.Message(role="system", content=BD_PROMPT, overview="beads")


def main_agent(app, cwd):
    ctx = Context(app, **{**ASTRA, "name": "main"}, yolo=True, cwd=cwd, messages=[
        TASK_SYSTEM_PROMPT.with_tools(READ + WRITE + SHELL + SUBAGENTS + [handoff]),
        MAIN_PROMPT, BEADS, ENV_PROMPT, AGENTS_MD])
    ctx.after_tool_calls(context_usage_reminder())
    return ctx


def task_prompt(bead_id):
    return f"""\
Your task is bead `{bead_id}`: read `.beads/{bead_id}.md`.
Do the work. Don't commit or switch branches; the runtime commits and merges when you finish.
When done, set `status: closed` with a note. If it's too big, split it into sub-issues and do the first one."""


SIMPLIFY_PROMPT = """\
Simplify the code changed since the last cleanup: `git diff {base} HEAD`.
Every line costs future agents tokens to read. Look for:
- State: remove it (compute instead), else keep one source of truth.
- Bloat: redundant checks, comments, dead code, needless abstraction.
- Misplaced code: functions put where the author happened to be, not where they belong.
Keep behaviour the same. Small, safe edits. If it's already clean, change nothing."""


REF_PREPROCESS_SUBAGENT = ex6.Message(role="system", content="""
subagent for REF_AGENT that specializes in cutting videos
""")


REF_AGENT = ex6.Message(role="system", content="""
todo.
ref agents specialize in analyzing reference-frames from other games (youtube videos, or images.)
(animations, effects, visuals,)
any replicating them in our game.
""")


MODEL_AGENT = ex6.Message(role="system", content="""
todo

model agents specialize in making 3d-models.
NOTE: most of the tools for creating 3d-models will be unique to the project's style.
model agents MUST be image capable, and they must have an easy way of visualizing the model once done.
""")

# TODO: sol 5.6 for anything not needing frontier (like ref-preprocess).
