import os, sys
import ex6
from _ex6.agents import auto_setup

sys.path.append(os.path.join(os.path.dirname(__file__), "..", ".."))
from lovr_tools.lovr_docs.lovr_docs import lovr_docs


def setup(app: ex6.App):
    auto_setup(app, [lovr_docs])
