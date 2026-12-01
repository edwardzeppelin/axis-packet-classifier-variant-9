# Source after the simulation snapshot has been loaded (not before elaboration).
# Manual use: axis_lab_waves::setup classifier {C:/lab/manual.wcfg}
namespace eval axis_lab_waves {}

proc axis_lab_waves::add_signals {scope group names} {
    foreach name $names {
        set path $scope/$name
        if {[llength [get_objects -quiet $path]] != 1} {
            error "Wave signal not found: $path. Check simulation top and the selected TB."
        }
        set radix hex
        if {[regexp {(valid|ready|last)$|^(clk|rst_n)$} $name]} {set radix bin}
        add_wave -into $group -radix $radix $path
    }
}

proc axis_lab_waves::setup {module wavefile} {
    switch -- $module {
        classifier {
            set scope /tb_axis_packet_classifier
            set outputs {m_axis_0 m_axis_1 m_axis_2 m_axis_3}
            set auxiliary m_axis_event
        }
        integrity {
            set scope /tb_axis_integrity_engine
            set outputs {m_axis}
            set auxiliary m_axis_result
        }
        default {error "Unknown module: $module"}
    }
    if {![llength [get_objects -quiet $scope/clk]]} {
        error "No loaded simulation scope $scope. Launch the correct TB first."
    }
    set wavefile [file normalize $wavefile]
    if {[file isfile $wavefile]} {
        # Preserve a student's saved additions/order/radix on relaunch.
        open_wave_config $wavefile
    } else {
        create_wave_config
        set group [add_wave_group CLOCK_RESET]
        add_signals $scope $group {clk rst_n}
        set axi [add_wave_group AXI4_LITE]
        foreach {channel signals} {
            AW {s_axi_awvalid s_axi_awready s_axi_awaddr s_axi_awprot}
            W  {s_axi_wvalid s_axi_wready s_axi_wdata s_axi_wstrb}
            B  {s_axi_bvalid s_axi_bready s_axi_bresp}
            AR {s_axi_arvalid s_axi_arready s_axi_araddr s_axi_arprot}
            R  {s_axi_rvalid s_axi_rready s_axi_rdata s_axi_rresp}
        } {
            set group [add_wave_group -into $axi $channel]
            add_signals $scope $group $signals
        }
        foreach prefix [concat {s_axis} $outputs] {
            set group [add_wave_group [string toupper $prefix]]
            set signals {}
            foreach field {tvalid tready tdata tkeep tuser tlast} {
                lappend signals ${prefix}_${field}
            }
            add_signals $scope $group $signals
        }
        set group [add_wave_group [string toupper $auxiliary]]
        set signals {}
        foreach field {tvalid tready tdata tkeep tlast} {
            lappend signals ${auxiliary}_${field}
        }
        add_signals $scope $group $signals
        file mkdir [file dirname $wavefile]
        save_wave_config $wavefile
    }
    # Only TB-level objects, with no recursive traversal of the gate netlist.
    log_wave [get_objects $scope/*]
    puts "WAVE CONFIG: $wavefile"
}
