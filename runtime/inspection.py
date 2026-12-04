"""One inspection: stop the fleet, let the inspector agent check and fix the factory, restart the fleet.
Usage: python runtime/inspection.py. Scheduled for the first hours of a run (see runtime/factory.service).
"""
import os, subprocess
from pathlib import Path
from runtime import ROOT, PROJECTS, ex6, run, agents, log

subprocess.run(["systemctl", "stop", "factory"], check=True)
try:
    os.environ["EX6_DIR"] = os.path.dirname(ex6.__file__)
    os.environ["EX6_INVOKES_DB"] = str(Path.home() / "ex6" / "provider_util" / "invokes2.db")
    app = ex6.App()
    app.long_horizon = True
    os.chdir(PROJECTS) # see runtime.loop
    ex6._load_plugins(app)
    os.chdir(ROOT)
    log("inspection:\n" + run(agents.inspector_agent(app, ROOT), "Inspect the factory now."))
finally:
    subprocess.run(["systemctl", "start", "factory"], check=True)
