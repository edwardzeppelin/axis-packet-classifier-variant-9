# Vivado project-mode entry point. Uses public Tcl APIs available since 2021.
# Example: vivado -mode gui -source scripts/create_project.tcl \
#          -tclargs -module classifier -action gui
# In an already open, empty GUI: set axis_lab_args {}; source {.../create_project.tcl}

namespace eval axis_lab {}

proc axis_lab::absolute_path {root path} {
    if {[file pathtype $path] eq "relative"} {
        set path [file join $root $path]
    }
    return [file normalize $path]
}

proc axis_lab::required_property {object name value} {
    set_property $name $value $object
}

proc axis_lab::main {root options} {
    if {![llength [info commands create_project]]} {
        error "Run this script inside Vivado, not standalone tclsh."
    }
    array set cfg {module classifier netlist {} part {} runtime 1us extra_tb {} action gui}
    source [file join $root lab_config.tcl]
    if {[llength $options] % 2} {
        error "Options require pairs: -module NAME -netlist FILE -part PART -runtime TIME -action gui|project"
    }
    foreach {key value} $options {
        switch -- $key {
            -module  {set cfg(module) $value}
            -netlist {set cfg(netlist) $value}
            -part    {set cfg(part) $value}
            -runtime {set cfg(runtime) $value}
            -action  {set cfg(action) $value}
            default  {error "Unknown option: $key"}
        }
    }
    switch -- $cfg(module) {
        classifier {set top tb_axis_packet_classifier}
        integrity  {set top tb_axis_integrity_engine}
        default    {error "Module must be classifier or integrity."}
    }
    if {$cfg(action) ni {gui project}} {error "Action must be gui or project."}
    # One token, non-negative, finite. Never run all with the clock-only template.
    if {![regexp {^[0-9]+(\.[0-9]+)?(fs|ps|ns|us|ms|s)$} $cfg(runtime)]} {
        error "Runtime must be finite, for example 1us or 1000ns (no spaces)."
    }
    if {[llength [current_project -quiet]]} {
        error "A project is already open. Save it and use File > Close Project before running this script."
    }
    if {$cfg(netlist) eq ""} {
        set cfg(netlist) [file join netlist $cfg(module) dut_funcsim.vhd]
    }
    set netlist [absolute_path $root $cfg(netlist)]
    if {![file isfile $netlist] || [file size $netlist] == 0} {
        error "Missing or empty netlist: $netlist. Place the teacher's functional VHDL netlist there or set NETLIST."
    }
    if {[string tolower [file extension $netlist]] ni {.vhd .vhdl}} {
        error "This kit expects a functional HDL netlist, top entity dut_dcp."
    }
    if {![regexp {^[A-Za-z0-9_-]+$} $cfg(part)] ||
        [llength [get_parts -quiet $cfg(part)]] != 1} {
        error "Unknown or uninstalled FPGA part '$cfg(part)'. Check the name and installed device support."
    }
    set tb [file join $root tb ${top}.vhd]
    set sources [list $netlist]
    foreach extra $cfg(extra_tb) {
        lappend sources [absolute_path $root $extra]
    }
    lappend sources $tb
    foreach source_file $sources {
        if {![file isfile $source_file]} {error "Source file not found: $source_file"}
    }
    set release [version -short]
    regsub -all {[^A-Za-z0-9_.-]} $release _ release_dir
    if {![regexp {^202[1-6]\.} $release]} {
        puts "INFO: Script targets Vivado 2021.x through 2026.x; installed release is $release."
    }
    # A new directory for every invocation. Existing projects are never overwritten.
    set run_id [format "%s_%s_%s" [clock format [clock seconds] -format %Y%m%d_%H%M%S] [pid] [clock clicks]]
    set project_dir [file join $root build $release_dir $cfg(module) $run_id]
    set project_name axis_$cfg(module)
    create_project $project_name $project_dir -part $cfg(part)
    set_property target_language VHDL [current_project]
    set_property simulator_language Mixed [current_project]
    set_property target_simulator XSim [current_project]
    set_property default_lib xil_defaultlib [current_project]
    set simset [get_filesets sim_1]
    add_files -fileset $simset -norecurse $sources
    set source_objects [get_files -of_objects $simset]
    set_property file_type VHDL $source_objects
    set_property library xil_defaultlib $source_objects
    set_property top $top $simset
    set_property top_lib xil_defaultlib $simset
    required_property $simset xsim.elaborate.debug_level typical
    required_property $simset xsim.simulate.runtime 0ns
    required_property $simset xsim.simulate.log_all_signals false

    
    # Custom startup script configures/logs interfaces before advancing time.
    # Tcl list serialization keeps spaces and metacharacters in paths as data.
    set startup [file join $project_dir simulate.tcl]
    set wavefile [file join $project_dir interfaces.wcfg]
    set f [open $startup w]
    puts $f [list source [file join $root scripts waves.tcl]]
    puts $f [list axis_lab_waves::setup $cfg(module) $wavefile]
    puts $f [list run $cfg(runtime)]
    puts $f [list puts "Initial run finished ($cfg(runtime)). Clock/reset template: this is not a verification PASS."]
    close $f
    required_property $simset xsim.simulate.custom_tcl $startup
    update_compile_order -fileset sim_1

    set f [open [file join $project_dir run_info.txt] w]
    foreach {key value} [list module $cfg(module) top $top netlist $netlist part $cfg(part) vivado $release runtime $cfg(runtime) tb $tb] {
        puts $f "$key=$value"
    }
    close $f
    puts "PROJECT: [file join $project_dir ${project_name}.xpr]"
    puts "NETLIST: $netlist"
    puts "TB: $tb"
    puts "STARTUP: $startup"
    if {$cfg(action) eq "gui"} {
        launch_simulation -simset sim_1 -mode behavioral
    }
}

set axis_lab_root [file dirname [file dirname [file normalize [info script]]]]
if {[info exists ::axis_lab_args]} {
    set axis_lab_options $::axis_lab_args
    unset ::axis_lab_args
} elseif {[info exists ::argv]} {
    set axis_lab_options $::argv
} else {
    set axis_lab_options {}
}
axis_lab::main $axis_lab_root $axis_lab_options
unset axis_lab_root axis_lab_options
