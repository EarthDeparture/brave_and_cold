"""Compatibility entry point: route gate foley now uses the project's recorded door library."""
from pathlib import Path
import runpy
runpy.run_path(str(Path(__file__).with_name("import_recorded_doors.py")), run_name="__main__")
