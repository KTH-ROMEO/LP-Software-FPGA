library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_FIFO_CLEAR is
end tb_FIFO_CLEAR;

architecture sim of tb_FIFO_CLEAR is

    constant END_A : std_logic_vector(63 downto 0) := x"FFFFA55AC33C9669";
    constant END_B : std_logic_vector(63 downto 0) := x"FFFF5AA53CC36996";

    signal w_clk : std_logic := '0';
    signal r_clk : std_logic := '0';
    signal system_reset : std_logic := '1';
    signal fifo_clear : std_logic := '0';
    signal reset : std_logic;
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
    signal uC_interrupt : std_logic;
    signal phase : integer range 0 to 5 := 0;
    signal first_bytes_read : integer range 0 to 24 := 0;
    signal second_bytes_read : integer range 0 to 1024 := 0;

    function make_record(n : natural) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(n, 16)) & x"11" & x"1234" & x"22" & x"5678";
    end function;

    function expected_byte(n_records : natural; index : natural; record_start : natural) return std_logic_vector is
        variable record_index : natural;
        variable offset : natural;
        variable rec : std_logic_vector(63 downto 0);
    begin
        if index < n_records * 8 then
            record_index := index / 8;
            offset := index mod 8;
            rec := make_record(record_start + record_index);
            return rec(63 - offset * 8 downto 56 - offset * 8);
        elsif index < n_records * 8 + 8 then
            offset := index - n_records * 8;
            return END_A(63 - offset * 8 downto 56 - offset * 8);
        elsif index < n_records * 8 + 16 then
            offset := index - n_records * 8 - 8;
            return END_B(63 - offset * 8 downto 56 - offset * 8);
        else
            return x"00";
        end if;
    end function;

begin

    w_clk <= not w_clk after 15625 ps;
    r_clk <= not r_clk after 13889 ps;
    reset <= system_reset or fifo_clear;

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

    irq : entity work.Interrupt_Generator
        port map(
            clk => w_clk,
            reset => reset,
            afull => fifo_afull,
            uC_interrupt => uC_interrupt
        );

    stimulus : process
        procedure send_records(constant n_records : in natural; constant record_start : in natural) is
        begin
            science_drained <= '0';
            wait until rising_edge(w_clk);
            en <= '1';
            wait for 150 ns;

            for i in 0 to n_records - 1 loop
                wait until rising_edge(w_clk);
                ch_0_packet <= make_record(record_start + i);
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

            wait until fifo_afull = '1' for 50 us;
            assert fifo_afull = '1' report "Timeout: Packet_Saver did not produce a complete 1024-byte block" severity failure;
            wait for 500 ns;
            assert fifo_full = '0' report "Unexpected FIFO full while producing one block" severity failure;
        end procedure;

        procedure read_bytes(constant n_records : in natural; constant n_bytes : in natural; constant stage : in natural; constant record_start : in natural) is
            variable expected : std_logic_vector(7 downto 0);
        begin
            wait until falling_edge(r_clk);
            fifo_re <= '0';

            for i in 0 to n_bytes - 1 loop
                wait until rising_edge(r_clk);
                assert fifo_empty = '0' report "FIFO empty during read, phase " & integer'image(stage) & ", byte " & integer'image(i) severity failure;
                wait for 2 ns;

                if i > 0 then
                    expected := expected_byte(n_records, i - 1, record_start);
                    assert fifo_data_out = expected report "Data mismatch in phase " & integer'image(stage) & ", byte " & integer'image(i - 1) & ": expected " & integer'image(to_integer(unsigned(expected))) & ", received " & integer'image(to_integer(unsigned(fifo_data_out))) severity failure;
                end if;

                if stage = 1 then
                    first_bytes_read <= i + 1;
                else
                    second_bytes_read <= i + 1;
                end if;
            end loop;

            wait until falling_edge(r_clk);
            fifo_re <= '1';
            wait until rising_edge(r_clk);
            wait for 2 ns;
            expected := expected_byte(n_records, n_bytes - 1, record_start);
            assert fifo_data_out = expected report "Final byte mismatch in phase " & integer'image(stage) & ": expected " & integer'image(to_integer(unsigned(expected))) & ", received " & integer'image(to_integer(unsigned(fifo_data_out))) severity failure;
        end procedure;

    begin
        wait for 500 ns;
        wait until falling_edge(w_clk);
        system_reset <= '0';
        wait for 500 ns;

        phase <= 1;
        send_records(1, 0);
        wait until rising_edge(uC_interrupt) for 50 us;
        assert uC_interrupt = '1' report "Missing interrupt for first burst" severity failure;
        read_bytes(1, 24, 1, 0);
        wait for 500 ns;
        assert first_bytes_read = 24 report "First burst did not complete 24 reads" severity failure;
        assert fifo_empty = '0' report "No residual bytes before FIFO_CLEAR" severity failure;
        assert fifo_afull = '0' report "AFULL unexpectedly high after 24 reads" severity failure;
        report "PASS: first burst science record and both end markers verified; unread padding remains" severity note;

        phase <= 2;
        science_drained <= '0';
        wait until falling_edge(w_clk);
        fifo_clear <= '1';
        for i in 1 to 32 loop
            wait until rising_edge(w_clk);
        end loop;
        wait until falling_edge(w_clk);
        wait for 500 ns;
        assert fifo_empty = '1' report "FIFO_CLEAR did not empty the FIFO" severity failure;
        assert fifo_afull = '0' report "AFULL remained asserted during FIFO_CLEAR" severity failure;
        assert fifo_full = '0' report "FULL remained asserted during FIFO_CLEAR" severity failure;
        assert fifo_we = '0' report "Packet_Saver WE remained asserted during FIFO_CLEAR" severity failure;
        assert uC_interrupt = '0' report "Interrupt remained asserted during FIFO_CLEAR" severity failure;
        report "PASS: FIFO_CLEAR flushed residual bytes and reset FIFO, Packet_Saver and IRQ" severity note;

        phase <= 3;
        fifo_clear <= '0';
        for i in 1 to 32 loop
            wait until rising_edge(w_clk);
        end loop;
        wait for 500 ns;
        assert fifo_empty = '1' report "FIFO no longer empty after reset release" severity failure;
        assert fifo_afull = '0' report "AFULL unexpectedly asserted after reset release" severity failure;
        assert uC_interrupt = '0' report "Interrupt unexpectedly asserted after reset release" severity failure;
        wait until rising_edge(uC_interrupt) for 36 us;
        assert uC_interrupt = '0' report "Spurious interrupt with empty FIFO after reset" severity failure;
        report "PASS: no stale interrupt across an interrupt-generator period" severity note;

        phase <= 4;
        send_records(2, 100);
        wait until rising_edge(uC_interrupt) for 50 us;
        assert uC_interrupt = '1' report "Missing interrupt for second burst" severity failure;
        read_bytes(2, 1024, 2, 100);
        wait for 500 ns;
        assert second_bytes_read = 1024 report "Second burst did not complete 1024 reads" severity failure;
        assert fifo_empty = '1' report "FIFO not empty after second burst" severity failure;
        assert fifo_afull = '0' report "AFULL remained asserted after second burst" severity failure;
        assert fifo_full = '0' report "FULL remained asserted after second burst" severity failure;
        report "PASS: second burst delivered 1024 expected bytes, with no data from the previous burst" severity note;

        phase <= 5;
        report "PASS: FIFO_CLEAR between consecutive science bursts" severity note;
        wait;
    end process;

end sim;
