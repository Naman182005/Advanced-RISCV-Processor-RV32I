import os
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import regress

if __name__ == "__main__":
    sys.exit(regress.main(["--tool", "interp"] + sys.argv[1:]))
