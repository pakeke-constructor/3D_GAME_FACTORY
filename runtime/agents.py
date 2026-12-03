

import ex6



MAIN_AGENT = ex6.Message(role="system", content="""
todo
""")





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


## TODO: define actual agents here.
# use astra-6 for everything,
# and sol 5.6 for anything not needing frontier. (like ref-preprocess)

