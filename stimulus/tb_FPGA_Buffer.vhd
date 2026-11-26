library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_FPGA_Buffer is
end tb_FPGA_Buffer;

architecture sim of tb_FPGA_Buffer is
    signal data_in  : std_logic_vector(31 downto 0) := (others => '0');
    signal data_out : std_logic_vector(7 downto 0);
    signal we       : std_logic := '0';
    signal re       : std_logic := '1';
    signal w_clk    : std_logic := '0';
    signal r_clk    : std_logic := '0';
    signal full     : std_logic;
    signal empty    : std_logic;
    signal reset    : std_logic := '1';
    signal afull    : std_logic;
    signal read_count : integer range 0 to 1024 := 0;
begin
    w_clk <= not w_clk after 15625 ps;
    r_clk <= not r_clk after 13889 ps;

    dut : entity work.FPGA_Buffer
        port map(
            data_in => data_in,
            data_out => data_out,
            we => we,
            re => re,
            w_clk => w_clk,
            r_clk => r_clk,
            full => full,
            empty => empty,
            reset => reset,
            afull => afull
        );

    stimulus : process
    begin
        wait for 200 ns;
        wait until falling_edge(w_clk);
        reset <= '0';
        wait for 200 ns;

        for i in 0 to 254 loop
            if i = 0 then
                data_in <= x"11223344";
            elsif i = 1 then
                data_in <= x"55667788";
            else
                data_in <= std_logic_vector(to_unsigned(i, 32));
            end if;
            we <= '1';
            wait until rising_edge(w_clk);
            wait until falling_edge(w_clk);
        end loop;
        we <= '0';
        wait for 200 ns;
        assert afull = '0' report "AFULL active after only 255 words: threshold has an off-by-one or flag-semantic difference" severity warning;

        wait until falling_edge(w_clk);
        data_in <= x"99AABBCC";
        we <= '1';
        wait until rising_edge(w_clk);
        wait until falling_edge(w_clk);
        we <= '0';
        wait for 200 ns;
        assert afull = '1' report "AFULL not active after 256 words: inspect actual threshold" severity warning;

        wait until falling_edge(r_clk);
        for i in 0 to 1023 loop
            re <= '0';
            wait until rising_edge(r_clk);
            wait until falling_edge(r_clk);
            read_count <= i + 1;
        end loop;
        re <= '1';
        wait for 300 ns;
        assert empty = '1' report "FIFO not empty after 1024 read cycles" severity warning;
        report "FIFO test stimulus complete; inspect data_out during the first eight read cycles" severity note;
        wait;
    end process;
end sim;
