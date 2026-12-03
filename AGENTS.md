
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

- manage.py: A CLI-tool (used by LLMs on my laptop) to inspect and manage the VPS fleet.
- gui.py: A TUI using `blessed` that allows the human to inspect the runtime "world state" of the VPS. good for debuggability.


### Ideology:

