quietly set ACTELLIBNAME ProASIC3
quietly set PROJECT_DIR "C:/Users/Utente/Desktop/ROMEO_FPGA/LP-Software-FPGA"

if {[file exists presynth/_info]} {
   echo "INFO: Simulation library presynth already exists"
} else {
   file delete -force presynth 
   vlib presynth
}
vmap presynth presynth
vmap proasic3 "C:/Microsemi/Libero_SoC_v11.9/Designer/lib/modelsim/precompiled/vhdl/proasic3"

vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/Data_Hub_Packets.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/Interrupt_Generator.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/Packet_Saver.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/smartgen/FPGA_Buffer/FPGA_Buffer.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/component/work/Data_Saving/Data_Saving.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/Dummy_Pins.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/General_Controller.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/I2C_Master.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/LSM303AGR_I2C_Interface.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/component/work/Accelerometer/Accelerometer.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/L3GD20H_Interface.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/component/work/Gyro/Gyro.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/component/work/Sensors/Sensors.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/smartgen/SweepTable/SweepTable.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/TableSelect.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/Timekeeper.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/Timing.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/UART.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/ADC_Data_Packer.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/ADC_READ.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/ADC_RESET.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/DAC_SET.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/SET_LP_GAIN.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/hdl/SWEEP_ROMEO.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/component/work/Science/Science.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/component/work/Toplevel/Toplevel.vhd"
vcom -2008 -explicit  -work presynth "${PROJECT_DIR}/stimulus/tb_Science_Nominal.vhd"

vsim -L proasic3 -L presynth  -t 1ps presynth.tb_Science_Nominal
add wave /tb_Science_Nominal/*
run 5000ns
