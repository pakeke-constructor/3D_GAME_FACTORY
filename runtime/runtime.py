

import time


while True:
    time.sleep(0.5)
    proj = get_incomplete_project() # get a project whose beads are incomplete.

    bd_t = proj.pull_bead() # beads-style task

    result = invoke_agent(MAIN_AGENT, proj.get_cwd(), bd_t)
    if proj.lines_since_last_clean() > 300:
        invoke_agent(SIMPLIFICATION_AGENT, proj.get_cwd())


