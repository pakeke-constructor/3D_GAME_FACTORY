
## 3D GAME FACTORY

Situation: I have a $200 openAI subscription that I won from a hackathon that is unused.

I am also an experienced engineer, and I deeply care about smart, concise, elegant systems. I believe that simple, concise code is even more important in the age of LLMs, since context windows are so small.
My background is in gamedev.


## PROJECT AND GOAL:
Create a highly opinionated "software factory" for multiplayer 3d games.
Runs on a VPS.
Game shouldn't just be "vibe coded", we should have a very well-defined structure. Be opinionated for stuff like UI, multiplayer-infra, rendering/shaders, and ECS stuff. This should be pre-defined for the agents, don't let them trip up.

Additionally, different agents have specialized roles:
- ORCHESTRATOR AGENT: Works through tasks 1 at a time. 1 branch, 1 agent. No complex merges.
- Modelling agents: Create 3d models using python scripts
- Sound agents: agents that are specialized in making/finding sounds
- Content agents: agents that are specifically meant for creating content


### Tech stack:
Using LOVR as rendering framewokr. (LOVR was originally for VR; but in modern day it's a feature-complete 3d library).
ENet for networking.
Reuses a tonne of abstractions from other projects.


### Architecture:
```
runtime/**: The agent runtime in python. This is what runs on the VPS.
templates/**: opinionated template projects. shared tools.
projects/<project_id>/**: projects. Each one gets a git-repo.

manage.py: A CLI-tool (used by LLMs on my laptop) to inspect and manage the VPS fleet.
gui.py: A TUI using `blessed`, allowing human to view the runtime of the VPS.
```
note: skullx11 is a love2d project that we take some ideas from. 

## Principles:

Less code. Every line costs future agents tokens to read. Code nobody owns piles up and becomes a permanent tax. Don't add checks for things that can't happen. Don't add tools without clear evidence they'll be used. Before adding a feature, ask whether it is worth its size.

Idempotency and auto-recovery.
With networking, it's easy for stuff to get desynced or fragile. Always try to make operations idempotent. Add automatic-recovery in when possible. Prefer SSOTs.

State. Bad state causes most bugs. In order of preference:
1. Remove the state (compute it instead).
2. Keep one source of truth (SSOT).
3. If it must be duplicated, keep the copy short-lived or recompute it often.
4. Otherwise make it invalidatable, or make its consumers aware it may be stale.
Test: if someone randomly corrupted memory or state, behaviour may change, but nothing may stay broken.

Resumable and robust: We should be able to start (or stop) the system AT ANY POINT, and nothing should EVER break. It's okay to lose in-progress tasks. Git is the SSOT for task-completion within a project.


