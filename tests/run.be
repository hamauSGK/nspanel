# Runs one test file against nspanel_custom.be, see run.sh
import global
import os
compile("mock.be", "file")()
# Do not declare globals of the script here, that would hide "undeclared" errors
compile("nspanel_custom.be", "file")()
compile(_argv[1], "file")()
print("Fehler:", global.fails)
os.exit(global.fails ? 1 : 0)
