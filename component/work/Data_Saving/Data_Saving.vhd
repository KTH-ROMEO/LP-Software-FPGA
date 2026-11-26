----------------------------------------------------------------------
-- Created by SmartDesign Mon Nov 23 13:39:18 2026
-- Version: v11.9 SP6 11.9.6.7
----------------------------------------------------------------------

----------------------------------------------------------------------
-- Libraries
----------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

library proasic3;
use proasic3.all;
----------------------------------------------------------------------
-- Data_Saving entity declaration
----------------------------------------------------------------------
entity Data_Saving is
    -- Port list
    port(
        -- Inputs
        FIFO_CLEAR      : in  std_logic;
        SW_EN           : in  std_logic;
        ch_0_new_data   : in  std_logic;
        clk             : in  std_logic;
        exp_SC_packet   : in  std_logic_vector(63 downto 0);
        fmc_clk         : in  std_logic;
        fmc_noe         : in  std_logic;
        reset           : in  std_logic;
        science_drained : in  std_logic;
        sync            : in  std_logic;
        -- Outputs
        fmc_da          : out std_logic_vector(7 downto 0);
        uC_interrupt    : out std_logic
        );
end Data_Saving;
----------------------------------------------------------------------
-- Data_Saving architecture body
----------------------------------------------------------------------
architecture RTL of Data_Saving is
----------------------------------------------------------------------
-- Component declarations
----------------------------------------------------------------------
-- FPGA_Buffer
component FPGA_Buffer
    -- Port list
    port(
        -- Inputs
        data_in  : in  std_logic_vector(31 downto 0);
        r_clk    : in  std_logic;
        re       : in  std_logic;
        reset    : in  std_logic;
        w_clk    : in  std_logic;
        we       : in  std_logic;
        -- Outputs
        afull    : out std_logic;
        data_out : out std_logic_vector(7 downto 0);
        empty    : out std_logic;
        full     : out std_logic
        );
end component;
-- Interrupt_Generator
component Interrupt_Generator
    -- Port list
    port(
        -- Inputs
        afull        : in  std_logic;
        clk          : in  std_logic;
        reset        : in  std_logic;
        -- Outputs
        uC_interrupt : out std_logic
        );
end component;
-- OR2
component OR2
    -- Port list
    port(
        -- Inputs
        A : in  std_logic;
        B : in  std_logic;
        -- Outputs
        Y : out std_logic
        );
end component;
-- Packet_Saver
component Packet_Saver
    -- Port list
    port(
        -- Inputs
        afull           : in  std_logic;
        ch_0_new_data   : in  std_logic;
        ch_0_packet     : in  std_logic_vector(63 downto 0);
        clk             : in  std_logic;
        en              : in  std_logic;
        fifo_full       : in  std_logic;
        reset           : in  std_logic;
        science_drained : in  std_logic;
        sync            : in  std_logic;
        -- Outputs
        data_out        : out std_logic_vector(31 downto 0);
        we              : out std_logic
        );
end component;
----------------------------------------------------------------------
-- Signal declarations
----------------------------------------------------------------------
signal fmc_da_net_0              : std_logic_vector(7 downto 0);
signal FPGA_Buffer_0_afull       : std_logic;
signal FPGA_Buffer_0_full        : std_logic;
signal OR2_0_Y                   : std_logic;
signal Packet_Saver_0_data_out_1 : std_logic_vector(31 downto 0);
signal Packet_Saver_0_we         : std_logic;
signal uC_interrupt_net_0        : std_logic;
signal uC_interrupt_net_1        : std_logic;
signal fmc_da_net_1              : std_logic_vector(7 downto 0);

begin
----------------------------------------------------------------------
-- Top level output port assignments
----------------------------------------------------------------------
 uC_interrupt_net_1 <= uC_interrupt_net_0;
 uC_interrupt       <= uC_interrupt_net_1;
 fmc_da_net_1       <= fmc_da_net_0;
 fmc_da(7 downto 0) <= fmc_da_net_1;
----------------------------------------------------------------------
-- Component instances
----------------------------------------------------------------------
-- FPGA_Buffer_0
FPGA_Buffer_0 : FPGA_Buffer
    port map( 
        -- Inputs
        we       => Packet_Saver_0_we,
        re       => fmc_noe,
        w_clk    => clk,
        r_clk    => fmc_clk,
        reset    => OR2_0_Y,
        data_in  => Packet_Saver_0_data_out_1,
        -- Outputs
        full     => FPGA_Buffer_0_full,
        empty    => OPEN,
        afull    => FPGA_Buffer_0_afull,
        data_out => fmc_da_net_0 
        );
-- Interrupt_Generator_0
Interrupt_Generator_0 : Interrupt_Generator
    port map( 
        -- Inputs
        clk          => clk,
        reset        => OR2_0_Y,
        afull        => FPGA_Buffer_0_afull,
        -- Outputs
        uC_interrupt => uC_interrupt_net_0 
        );
-- OR2_0
OR2_0 : OR2
    port map( 
        -- Inputs
        A => reset,
        B => FIFO_CLEAR,
        -- Outputs
        Y => OR2_0_Y 
        );
-- Packet_Saver_0
Packet_Saver_0 : Packet_Saver
    port map( 
        -- Inputs
        clk             => clk,
        reset           => OR2_0_Y,
        en              => SW_EN,
        sync            => sync,
        afull           => FPGA_Buffer_0_afull,
        ch_0_new_data   => ch_0_new_data,
        science_drained => science_drained,
        fifo_full       => FPGA_Buffer_0_full,
        ch_0_packet     => exp_SC_packet,
        -- Outputs
        we              => Packet_Saver_0_we,
        data_out        => Packet_Saver_0_data_out_1 
        );

end RTL;
