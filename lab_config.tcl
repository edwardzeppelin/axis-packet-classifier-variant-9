# Edit this file, then run `make gui` or source scripts/create_project.tcl.
# Paths are relative to this kit, or absolute. Use forward slashes on Windows.
# Command-line options override these values.
set cfg(module) classifier

# Empty: netlist/<module>/dut_funcsim.vhd
set cfg(netlist) {}

# Empty: read the Device field in the Vivado netlist header.
# If that field is absent, enter the exact part supplied by the teacher.
# Example only: set cfg(part) xc7a200tsbg484-1
set cfg(part) xc7a200tsbg484-1

# A finite initial run; the supplied TB only generates clock and reset.
set cfg(runtime) 1000us

# Optional student packages/helpers, in dependency order, before the main TB.
# Example: set cfg(extra_tb) [list tb/my_model_pkg.vhd tb/my_drivers_pkg.vhd]
set cfg(extra_tb) {}
