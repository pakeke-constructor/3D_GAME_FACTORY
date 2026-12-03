

import ex6



MAIN_AGENT = ex6.Message(role="system", content="""
todo
""")



REF_AGENT = ex6.Message(role="system", content="""
todo

ref agents specialize in analyzing reference-frames from other games
(animations, effects, visuals,)
any replicating them in our game.
""")



MODEL_AGENT = ex6.Message(role="system", content="""
todo

model agents specialize in making 3d-models.
NOTE: most of the tools for creating 3d-models will be unique to the project's style.
model agents MUST be image capable, and they must have an easy way of visualizing the model once done.
""")

