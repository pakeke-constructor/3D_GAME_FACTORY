

notice the 3 new projects in `projects/`.
You are an orchestrator.

I want you to create a huge assortment of beads for each of these projects.
Use 1 subagent per project. The goal is to have my agents run for the whole weekend when I am away, so we need many tasks.


For mowing-bois: There is a `map_layout.png`. This is the map layout, HUGE SCALE. 1 pixel = 3 meters.
Color is elevation: white = highest, black = lowest. Each step up is a cliff.
Blue is rivers.
The game is an incremental game: mowing all the grass on one level unlocks the next by removing the sky-barrier, so players can place ladders to climb up.
Eventually, players get access to proper equipment: grass cutters, lawnmowers, ride-on mowers, and eventually drones. Include grass-processers, composters, and money-earning machines. Factory-builder style.
Theme is Frutiger Aero. Choose a palette up front and snap to it.


for deepsea-bois: There is a ship_layout.png, representing ship layout. The core goal of the game is to fish stuff, earn money, unlock more things, prevent leaks, weather storms, and fight sea-monsters.
Players play as fish-people, with huge eyes and boots. (Use fish-model from online and scale it up. Give players huge boots.)
Theme should be grainy, dark, and pixelated. Choose a palette once and stick to it.


For greensteps:
You should take a TONNE of inspiration from the game vholume.
Find youtube video of gameplay, and try to *perfect* the game feel, and try to replicate the awesome cities and level-design programmatically (proc-gen.)
Then, basically just spam moss, plants, vines, and stuff everywhere.
Theme is sunny, but textures should be grainy and post-apololyptic.


(Clarification)
your job will be generating ALL the beads for these projects, and you must ensure tasks are self-contained and simple.
So you, as a subagent, will need to work out exactly what's needed in terms of systems.
Eg: for mowing-bois, and deepsea-bois: We will need to have a well-defined holding-item system BEFORE you implement scissors or anything. So generate a bead for that.
Likewise, generate player-characters and cameras before doing held-item system.
You get the idea: We don't want to just vibe-code, we want this to be well-structured, and planned.
Go ahead and generate the tasks.

