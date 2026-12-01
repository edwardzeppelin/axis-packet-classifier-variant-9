# GNU Make + Bash. Windows: MSYS2/Git Bash with GNU Make installed.
# Run from this directory. Configure lab_config.tcl or use the variables below.
SHELL := bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

ifeq ($(OS),Windows_NT)
VIVADO ?= vivado.bat
else
VIVADO ?= vivado
endif

# Empty values retain lab_config.tcl settings.
MODULE ?=
NETLIST ?=
PART ?=
RUNTIME ?=

# Pass values as environment data, not interpolated shell or Tcl program text.
export VIVADO MODULE NETLIST PART RUNTIME
# Native Vivado on Windows expects C:/... paths; suppress MSYS argument rewriting.
export MSYS2_ARG_CONV_EXCL := *

.PHONY: help gui project
help:
	@printf '%s\n' \
	  'make gui      Create a new project, launch XSim in Vivado GUI, show wave groups.' \
	  'make project  Create a new .xpr without launching simulation.' \
	  'Settings: lab_config.tcl; optional MODULE, NETLIST, PART, RUNTIME, VIVADO.' \
	  'Example: make gui MODULE=integrity RUNTIME=2us' \
	  'Windows: make gui VIVADO=C:/Xilinx/2025.1/Vivado/bin/vivado.bat' \
	  'See docs/vivado_gui_guide.md for preparation and manual GUI steps.'

gui project:
	@action=gui; mode=gui; \
	if [ "$@" = project ]; then action=project; mode=batch; fi; \
	args=(-action "$$action"); \
	for key in MODULE NETLIST PART RUNTIME; do \
	  value=$${!key}; \
	  if [ -n "$$value" ]; then \
	    option=$$(printf '%s' "$$key" | tr '[:upper:]' '[:lower:]'); \
	    args+=("-$$option" "$$value"); \
	  fi; \
	done; \
	mkdir -p build/launcher; \
	stamp=$$(date +%Y%m%d_%H%M%S)_$$$$; \
	"$$VIVADO" -mode "$$mode" \
	  -log "build/launcher/$$stamp.log" \
	  -journal "build/launcher/$$stamp.jou" \
	  -source scripts/create_project.tcl -tclargs "$${args[@]}"
