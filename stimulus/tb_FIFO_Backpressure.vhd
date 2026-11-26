library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_FIFO_Backpressure is
end tb_FIFO_Backpressure;

architecture sim of tb_FIFO_Backpressure is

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
    signal uC_interrupt : std_logic;
    signal case_number : integer range 0 to 2 := 0;
    signal records_sent : integer range 0 to 272 := 0;
    signal bytes_read : integer range 0 to 3072 := 0;
    signal bytes_checked : integer range 0 to 3072 := 0;
    signal accepted_words : integer range 0 to 1024 := 0;
    signal mismatch_count : integer range 0 to 3072 := 0;

    function make_record(n : natural) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(n, 16)) & x"11" & x"1234" & x"22" & x"5678";
    end function;

    function expected_byte(n_records : natural; index : natural) return std_logic_vector is
        variable offset : natural;
        variable rec : std_logic_vector(63 downto 0);
    begin
        if index < n_records * 8 then
            rec := make_record(index / 8);
            offset := index mod 8;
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

    count_writes : process(w_clk, reset)
    begin
        if reset = '1' then
            accepted_words <= 0;
        elsif rising_edge(w_clk) then
            if fifo_we = '1' and fifo_full = '0' then
                accepted_words <= accepted_words + 1;
            end if;
        end if;
    end process;

    stimulus : process
        procedure send_records(constant first_record : in natural; constant n_records : in natural) is
        begin
            for i in first_record to first_record + n_records - 1 loop
                wait until rising_edge(w_clk);
                ch_0_packet <= make_record(i);
                ch_0_new_data <= '1';
                wait until rising_edge(w_clk);
                ch_0_new_data <= '0';
                records_sent <= i + 1;
                for k in 1 to 7 loop
                    wait until rising_edge(w_clk);
                end loop;
            end loop;
        end procedure;

        procedure read_and_check(constant n_records : in natural; constant n_bytes : in natural; constant strict_check : in boolean) is
            variable expected : std_logic_vector(7 downto 0);
            variable errors : natural := 0;
            variable first_error : natural := 0;
            variable first_expected : natural := 0;
            variable first_received : natural := 0;
        begin
            wait until falling_edge(r_clk);
            fifo_re <= '0';

            for i in 0 to n_bytes - 1 loop
                wait until rising_edge(r_clk);
                assert fifo_empty = '0' report "Case " & integer'image(case_number) & ": FIFO became empty at read " & integer'image(i) severity failure;
                wait for 2 ns;

                if i > 0 then
                    expected := expected_byte(n_records, i - 1);
                    if fifo_data_out /= expected then
                        if errors = 0 then
                            first_error := i - 1;
                            first_expected := to_integer(unsigned(expected));
                            first_received := to_integer(unsigned(fifo_data_out));
                        end if;
                        errors := errors + 1;
                    end if;
                    bytes_checked <= i;
                end if;

                bytes_read <= i + 1;
            end loop;

            wait until falling_edge(r_clk);
            fifo_re <= '1';
            wait until rising_edge(r_clk);
            wait for 2 ns;
            expected := expected_byte(n_records, n_bytes - 1);
            if fifo_data_out /= expected then
                if errors = 0 then
                    first_error := n_bytes - 1;
                    first_expected := to_integer(unsigned(expected));
                    first_received := to_integer(unsigned(fifo_data_out));
                end if;
                errors := errors + 1;
            end if;
            bytes_checked <= n_bytes;
            mismatch_count <= errors;

            if errors = 0 then
                report "Case " & integer'image(case_number) & ": all " & integer'image(n_bytes) & " bytes match the expected stream" severity note;
            elsif strict_check then
                assert false report "Case " & integer'image(case_number) & ": DATA LOSS / CORRUPTION, " & integer'image(errors) & " mismatches; first at byte " & integer'image(first_error) & ", expected " & integer'image(first_expected) & ", received " & integer'image(first_received) severity failure;
            else
                report "Case " & integer'image(case_number) & ": OVERFLOW DATA LOSS DETECTED, " & integer'image(errors) & " mismatches; first at byte " & integer'image(first_error) & ", expected " & integer'image(first_expected) & ", received " & integer'image(first_received) severity warning;
            end if;
        end procedure;

    begin
        wait for 500 ns;
        wait until falling_edge(w_clk);
        reset <= '0';
        wait for 500 ns;

        case_number <= 1;
        en <= '1';
        wait for 150 ns;
        send_records(0, 240);
        for k in 1 to 12 loop
            wait until rising_edge(w_clk);
        end loop;
        en <= '0';
        science_drained <= '1';

        if fifo_full /= '1' then
            wait until fifo_full = '1' for 50 us;
        end if;
        assert fifo_full = '1' report "Case 1: FIFO never reached FULL" severity failure;
        assert fifo_afull = '1' report "Case 1: AFULL not asserted at FULL" severity failure;
        assert fifo_re = '1' report "Case 1: unexpected FIFO read during fill" severity failure;
        report "Case 1: FIFO reached FULL with MCU reads disabled" severity note;
        wait for 500 ns;
        assert accepted_words = 512 report "Case 1: expected exactly 512 accepted words" severity failure;

        read_and_check(240, 2048, true);
        wait for 500 ns;
        assert fifo_empty = '1' report "Case 1: FIFO not empty after 2048 reads" severity failure;
        assert fifo_full = '0' report "Case 1: FULL remained high after draining" severity failure;
        assert mismatch_count = 0 report "Case 1: unexpected data mismatch" severity failure;
        report "PASS: full FIFO can be drained without data loss when input stops before overflow" severity note;

        case_number <= 2;
        reset <= '1';
        en <= '0';
        science_drained <= '0';
        ch_0_new_data <= '0';
        fifo_re <= '1';
        records_sent <= 0;
        bytes_read <= 0;
        bytes_checked <= 0;
        mismatch_count <= 0;
        wait for 500 ns;
        wait until falling_edge(w_clk);
        reset <= '0';
        wait for 500 ns;

        en <= '1';
        wait for 150 ns;
        send_records(0, 256);
        if fifo_full /= '1' then
            wait until fifo_full = '1' for 50 us;
        end if;
        assert fifo_full = '1' report "Case 2: FIFO did not reach FULL after 256 records" severity failure;
        report "Case 2: FIFO is FULL; sending 16 additional science records without MCU reads" severity note;
        wait for 500 ns;

        send_records(256, 16);
        assert fifo_full = '1' report "Case 2: FIFO unexpectedly left FULL before MCU resumed" severity failure;
        for k in 1 to 12 loop
            wait until rising_edge(w_clk);
        end loop;
        en <= '0';
        science_drained <= '1';
        wait for 500 ns;

        read_and_check(272, 3072, false);
        wait for 500 ns;
        assert fifo_empty = '1' report "Case 2: FIFO not empty after the expected 3072 bytes" severity failure;

        if mismatch_count = 0 then
            report "PASS: all 272 science records survived the full-FIFO interval" severity note;
        else
            report "FAIL: Packet_Saver did not preserve all science records while FIFO was FULL; overflow handling is needed" severity warning;
        end if;
        report "Backpressure tests completed. Case 1 must pass; Case 2 reports whether the design loses data under sustained overflow." severity note;
        wait;
    end process;

end sim;
