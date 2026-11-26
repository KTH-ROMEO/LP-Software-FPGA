library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_Packet_Saver_FIFO is
end tb_Packet_Saver_FIFO;

architecture sim of tb_Packet_Saver_FIFO is

    constant END_A : std_logic_vector(63 downto 0) := x"FFFFA55AC33C9669";
    constant END_B : std_logic_vector(63 downto 0) := x"FFFF5AA53CC36996";

    signal w_clk : std_logic := '0';
    signal r_clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal en : std_logic := '0';
    signal sync : std_logic := '0';
    signal science_drained : std_logic := '0';
    signal ch_0_new_data : std_logic := '0';
    signal ch_0_packet : std_logic_vector(63 downto 0) := (others => '0');
    signal fifo_data_in : std_logic_vector(31 downto 0);
    signal fifo_data_out : std_logic_vector(7 downto 0);
    signal fifo_we : std_logic;
    signal fifo_re : std_logic := '1';
    signal fifo_full : std_logic;
    signal fifo_empty : std_logic;
    signal fifo_afull : std_logic;
    signal read_count : integer range 0 to 2048 := 0;
    signal case_number : integer range 0 to 3 := 0;

    function make_record(n : natural) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(n, 16)) & x"11" & x"1234" & x"22" & x"5678";
    end function;

    function expected_byte(n_records : natural; index : natural) return std_logic_vector is
        variable record_index : natural;
        variable offset : natural;
        variable rec : std_logic_vector(63 downto 0);
    begin
        if index < n_records * 8 then
            record_index := index / 8;
            offset := index mod 8;
            rec := make_record(record_index);
            return rec(63 - offset * 8 downto 56 - offset * 8);
        elsif index < n_records * 8 + 8 then
            offset := (index - n_records * 8) mod 8;
            return END_A(63 - offset * 8 downto 56 - offset * 8);
        elsif index < n_records * 8 + 16 then
            offset := (index - n_records * 8 - 8) mod 8;
            return END_B(63 - offset * 8 downto 56 - offset * 8);
        else
            return x"00";
        end if;
    end function;

begin

    w_clk <= not w_clk after 15625 ps;
    r_clk <= not r_clk after 13889 ps;

    saver : entity work.Packet_Saver
        port map(
            clk => w_clk,
            reset => reset,
            en => en,
            sync => sync,
            afull => fifo_afull,
            science_drained => science_drained,
            fifo_full => fifo_full,
            ch_0_packet => ch_0_packet,
            ch_0_new_data => ch_0_new_data,
            data_out => fifo_data_in,
            we => fifo_we
        );

    fifo : entity work.FPGA_Buffer
        port map(
            data_in => fifo_data_in,
            data_out => fifo_data_out,
            we => fifo_we,
            re => fifo_re,
            w_clk => w_clk,
            r_clk => r_clk,
            full => fifo_full,
            empty => fifo_empty,
            reset => reset,
            afull => fifo_afull
        );

    stimulus : process
        procedure run_case(constant n_records : in natural; constant n_blocks : in natural; constant id : in natural) is
            variable expected : std_logic_vector(7 downto 0);
        begin
            case_number <= id;
            reset <= '1';
            en <= '0';
            science_drained <= '0';
            ch_0_new_data <= '0';
            fifo_re <= '1';
            read_count <= 0;
            wait for 500 ns;
            wait until rising_edge(w_clk);
            reset <= '0';
            wait for 400 ns;
            en <= '1';
            wait for 150 ns;

            for i in 0 to n_records - 1 loop
                wait until rising_edge(w_clk);
                ch_0_packet <= make_record(i);
                ch_0_new_data <= '1';
                wait until rising_edge(w_clk);
                ch_0_new_data <= '0';
                for k in 1 to 7 loop
                    wait until rising_edge(w_clk);
                end loop;
            end loop;

            for k in 1 to 10 loop
                wait until rising_edge(w_clk);
            end loop;
            en <= '0';
            science_drained <= '1';
            wait for 12000 ns;

            assert fifo_afull = '1' report "Case " & integer'image(id) & ": AFULL not asserted after completed output" severity failure;
            assert fifo_full = '1' or n_blocks = 1 report "Case " & integer'image(id) & ": expected a full FIFO for two blocks" severity warning;
            wait until falling_edge(r_clk);
            fifo_re <= '0';

            for i in 0 to n_blocks * 1024 - 1 loop
                wait until rising_edge(r_clk);
                wait for 2 ns;

                if i > 0 then
                    expected := expected_byte(n_records, i - 1);
                    assert fifo_data_out = expected report "Case " & integer'image(id) & ", byte " & integer'image(i - 1) & ": expected " & integer'image(to_integer(unsigned(expected))) & ", received " & integer'image(to_integer(unsigned(fifo_data_out))) severity failure;
                end if;

                read_count <= i + 1;
            end loop;

            wait until falling_edge(r_clk);
            fifo_re <= '1';

            wait until rising_edge(r_clk);
            wait for 2 ns;

            expected := expected_byte(n_records, n_blocks * 1024 - 1);
            assert fifo_data_out = expected report "Case " & integer'image(id) & ": final byte mismatch" severity failure;
            wait for 500 ns;
            assert fifo_empty = '1' report "Case " & integer'image(id) & ": FIFO not empty after the expected blocks" severity failure;
            report "Case " & integer'image(id) & " passed data-check loop: " & integer'image(n_records) & " science records, " & integer'image(n_blocks) & " x 1024-byte blocks" severity note;
        end procedure;

    begin
        run_case(1, 1, 1);
        run_case(126, 1, 2);
        run_case(127, 2, 3);
        report "All three integrated FIFO cases finished. Review any earlier Error or Warning messages." severity note;
        wait;
    end process;

end sim;
