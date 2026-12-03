

import time


while True:
    time.sleep(0.5)
    bd_t = pull_bead() # beads-style task

    invoke_agent(bd_t)




