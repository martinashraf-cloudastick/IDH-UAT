#!/usr/bin/env python3
"""Deprecated wrapper — runs generate_phase3_idh_plan.py."""

import runpy
from pathlib import Path

runpy.run_path(str(Path(__file__).with_name("generate_phase3_idh_plan.py")), run_name="__main__")
