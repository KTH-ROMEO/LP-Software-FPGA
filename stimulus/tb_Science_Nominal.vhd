library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_Science_Nominal is
end tb_Science_Nominal;

architecture sim of tb_Science_Nominal is

    constant END_A : std_logic_vector(63 downto 0) := x"FFFFA55AC33C9669";
    constant END_B : std_logic_vector(63 downto 0) := x"FFFF5AA53CC36996";
    constant ADC_CH4 : std_logic_vector(17 downto 0) := std_logic_vector(to_unsigned(1024, 18));
    constant ADC_CH5 : std_logic_vector(17 downto 0) := std_logic_vector(to_unsigned(2048, 18));

    signal w_clk : std_logic := '0';
    signal r_clk : std_logic := '0';
    signal slow_clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal cb_en : std_logic := '0';
    signal sw_pulse : std_logic := '0';
    signal sweep_active : std_logic;
    signal sweep_end : std_logic;
    signal step_end : std_logic;
    signal table_ren : std_logic;
    signal table_addr : std_logic_vector(7 downto 0);
    signal dac_set : std_logic;
    signal dac1 : std_logic_vector(15 downto 0);
    signal dac2 : std_logic_vector(15 downto 0);
    signal aa : std_logic := '0';
    signal ab : std_logic := '0';
    signal absy : std_logic := '0';
    signal acs : std_logic;
    signal aclk : std_logic;
    signal acst : std_logic;
    signal chan0 : std_logic_vector(17 downto 0);
    signal chan4 : std_logic_vector(17 downto 0);
    signal exp_new_data : std_logic;
    signal adc_busy : std_logic;
    signal gain1 : std_logic_vector(1 downto 0);
    signal gain2 : std_logic_vector(1 downto 0);
    signal sc_packet : std_logic_vector(63 downto 0);
    signal new_sc_packet : std_logic;
    signal science_drained : std_logic;
    signal fifo_data_in : std_logic_vector(31 downto 0);
    signal fifo_data_out : std_logic_vector(7 downto 0);
    signal fifo_we : std_logic;
    signal fifo_re : std_logic := '1';
    signal fifo_afull : std_logic;
    signal fifo_full : std_logic;
    signal fifo_empty : std_logic;
    signal case_number : integer range 0 to 2 := 0;
    signal record_count : integer range 0 to 125 := 0;
    signal conversion_count : integer range 0 to 1023 := 0;
    signal step_requests : integer range 0 to 255 := 0;
    signal bytes_checked : integer range 0 to 1024 := 0;
    signal table_ren_prev : std_logic := '0';
    signal science_en : std_logic;
    signal finished : std_logic := '0';
    signal samples_per_point : std_logic_vector(15 downto 0) := x"0002";
    signal skipped_samples : std_logic_vector(15 downto 0) := x"0001";

    function expected_record(n : natural; sample_count : natural) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(n, 16)) & std_logic_vector(to_unsigned(sample_count, 24)) & std_logic_vector(to_unsigned(sample_count * 2, 24));
    end function;

    function expected_byte(n_records : natural; index : natural; sample_count : natural) return std_logic_vector is
        variable rec : std_logic_vector(63 downto 0);
        variable offset : natural;
    begin
        if index < n_records * 8 then
            rec := expected_record(index / 8, sample_count);
            offset := index mod 8;
        elsif index < n_records * 8 + 8 then
            rec := END_A;
            offset := (index - n_records * 8) mod 8;
        elsif index < n_records * 8 + 16 then
            rec := END_B;
            offset := (index - n_records * 8 - 8) mod 8;
        else
            return x"00";
        end if;
        return rec(63 - offset * 8 downto 56 - offset * 8);
    end function;

begin

    w_clk <= not w_clk after 15625 ps;
    r_clk <= not r_clk after 13889 ps;
    slow_clk <= not slow_clk after 15625 ns;
    science_en <= sweep_active or cb_en;

    sweep : entity work.SWEEP_ROMEO
        port map(
            RESET => reset,
            CLK => w_clk,
            CLK_SLOW => slow_clk,
            SW_ENABLE => sw_pulse,
            CB_ENABLE => cb_en,
            RD0 => x"1111",
            RD1 => x"2222",
            N_STEPS => x"01",
            N_SWEEPS => x"02",
            N_SAMPLES_SW => x"0004",
            N_SAMPLES_CB => x"0004",
            CBIASV0 => x"3333",
            CBIASV1 => x"4444",
            REN => table_ren,
            RADDR => table_addr,
            SET => dac_set,
            DAC1 => dac1,
            DAC2 => dac2,
            STEP_END => step_end,
            SWEEP_ACTIVE => sweep_active,
            SW_END => sweep_end
        );

    adc : entity work.ADC_READ
        port map(
            RESET => reset,
            CLK => w_clk,
            AA => aa,
            AB => ab,
            ABSY => absy,
            CNV => slow_clk,
            SW_EN => sweep_active,
            CB_EN => cb_en,
            ACS => acs,
            ACLK => aclk,
            ACST => acst,
            DATA_c4 => chan0,
            DATA_c5 => chan4,
            exp_new_data => exp_new_data,
            ADC_BUSY => adc_busy
        );

    packer : entity work.ADC_Data_Packer
        port map(
            CLK => w_clk,
            RESET => reset,
            SW_EN => sweep_active,
            CB_EN => cb_en,
            STEP_END => step_end,
            CHAN0 => chan0,
            CHAN4 => chan4,
            exp_new_data => exp_new_data,
            ADC_BUSY => adc_busy,
            N_SAMPLES_POINT => samples_per_point,
            N_SKIPPED_SAMPLES => skipped_samples,
            N_POINT_STEP => x"0001",
            G1 => gain1,
            G2 => gain2,
            SC_packet => sc_packet,
            new_SC_packet => new_sc_packet,
            SCIENCE_DRAINED => science_drained
        );

    saver : entity work.Packet_Saver
        port map(
            clk => w_clk,
            reset => reset,
            en => science_en,
            sync => '0',
            afull => fifo_afull,
            science_drained => science_drained,
            fifo_full => fifo_full,
            ch_0_packet => sc_packet,
            ch_0_new_data => new_sc_packet,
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

    adc_serial_model : process
        variable adc_word : std_logic_vector(17 downto 0);
    begin
        ab <= '0';
        aa <= '0';
        absy <= '0';
        loop
            wait until falling_edge(acs);
            for channel_index in 0 to 1 loop
                if channel_index = 0 then
                    adc_word := ADC_CH4;
                else
                    adc_word := ADC_CH5;
                end if;
                for bit_index in 17 downto 0 loop
                    ab <= adc_word(bit_index);
                    wait until falling_edge(aclk);
                    wait until rising_edge(aclk);
                end loop;
            end loop;
            ab <= '0';
            wait until rising_edge(acs);
        end loop;
    end process;

    monitor : process(w_clk, reset)
    begin
        if reset = '1' then
            record_count <= 0;
            conversion_count <= 0;
            step_requests <= 0;
            table_ren_prev <= '0';
        elsif rising_edge(w_clk) then
            table_ren_prev <= table_ren;
            if table_ren = '1' and table_ren_prev = '0' then
                step_requests <= step_requests + 1;
            end if;
            if exp_new_data = '1' then
                conversion_count <= conversion_count + 1;
            end if;
            if new_sc_packet = '1' then
                assert record_count < 125 report "Too many science records for one FIFO block" severity failure;
                if case_number = 1 then
                    assert sc_packet = expected_record(record_count, 2) report "CB: invalid science record " & integer'image(record_count) severity failure;
                else
                    assert sc_packet = expected_record(record_count, 1) report "Science record " & integer'image(record_count) & ": unexpected counter, gain or ADC data" severity failure;
                end if;
                record_count <= record_count + 1;
            end if;
        end if;
    end process;

    stimulus : process
        procedure read_block(constant n_records : in natural; constant id : in natural; constant sample_count : in natural) is
            variable expected : std_logic_vector(7 downto 0);
        begin
            assert n_records <= 125 report "The selected nominal case would overflow one 1024-byte block" severity failure;
            if fifo_afull /= '1' then
                wait until fifo_afull = '1' for 100 us;
            end if;
            assert fifo_afull = '1' report "Case " & integer'image(id) & ": missing complete FIFO block" severity failure;
            wait for 500 ns;
            assert fifo_full = '0' report "Case " & integer'image(id) & ": unexpected full FIFO" severity failure;
            wait until falling_edge(r_clk);
            fifo_re <= '0';
            for i in 0 to 1023 loop
                wait until rising_edge(r_clk);
                assert fifo_empty = '0' report "Case " & integer'image(id) & ": empty before 1024 reads, byte " & integer'image(i) severity failure;
                wait for 2 ns;
                if i > 0 then
                    expected := expected_byte(n_records, i - 1, sample_count);
                    assert fifo_data_out = expected report "Case " & integer'image(id) & ", byte " & integer'image(i - 1) & ": expected " & integer'image(to_integer(unsigned(expected))) & ", received " & integer'image(to_integer(unsigned(fifo_data_out))) severity failure;
                end if;
                bytes_checked <= i + 1;
            end loop;
            wait until falling_edge(r_clk);
            fifo_re <= '1';
            wait until rising_edge(r_clk);
            wait for 2 ns;
            expected := expected_byte(n_records, 1023, sample_count);
            assert fifo_data_out = expected report "Case " & integer'image(id) & ": final byte mismatch" severity failure;
            wait for 500 ns;
            assert fifo_empty = '1' report "Case " & integer'image(id) & ": FIFO not empty after 1024 reads" severity failure;
            assert fifo_afull = '0' report "Case " & integer'image(id) & ": AFULL remained asserted" severity failure;
            report "PASS: case " & integer'image(id) & " verified " & integer'image(n_records) & " science records, both END markers, and 1024 bytes of FIFO output" severity note;
        end procedure;
    begin
        wait for 2 us;
        wait until falling_edge(w_clk);
        reset <= '0';
        wait for 2 us;

        case_number <= 1;
        cb_en <= '1';
        wait until record_count = 2 for 500 us;
        assert record_count = 2 report "CB: timeout waiting for first two valid science records" severity failure;
        if conversion_count /= 8 then
            wait until conversion_count = 8 for 200 us;
        end if;
        assert conversion_count = 8 report "CB: skip/accumulation stimulus did not reach the eighth conversion" severity failure;
        wait until adc_busy = '1' for 100 us;
        assert adc_busy = '1' report "CB: third ADC conversion did not start" severity failure;
        wait for 500 ns;
        cb_en <= '0';
        wait for 1 ns;
        assert science_drained = '0' report "CB: premature SCIENCE_DRAINED during ADC conversion" severity failure;
        wait until record_count = 3 for 50 us;
        assert record_count = 3 report "CB: final in-flight conversion was lost" severity failure;
        wait until science_drained = '1' for 50 us;
        assert science_drained = '1' report "CB: SCIENCE_DRAINED did not assert" severity failure;
        assert conversion_count = 9 report "CB: expected 9 ADC conversions for 3 points with one skipped and two accumulated samples each" severity failure;
        read_block(3, 1, 2);
        report "PASS: constant bias, one skipped sample, two-sample accumulation, and in-flight conversion drain" severity note;

        case_number <= 2;
        reset <= '1';
        bytes_checked <= 0;
        samples_per_point <= x"0001";
        skipped_samples <= x"0000";
        wait for 1 us;
        wait until falling_edge(w_clk);
        reset <= '0';
        wait for 3 us;
        sw_pulse <= '1';
        wait until rising_edge(w_clk);
        wait until falling_edge(w_clk);
        sw_pulse <= '0';
        if sweep_active /= '1' then
            wait until sweep_active = '1' for 20 us;
        end if;
        assert sweep_active = '1' report "Sweep: SWEEP_ACTIVE never asserted" severity failure;
        wait until sweep_end = '1' for 1500 us;
        assert sweep_end = '1' report "Sweep: timeout waiting for SW_END after two sweeps" severity failure;
        if sweep_active /= '0' then
            wait until sweep_active = '0' for 100 us;
        end if;
        assert sweep_active = '0' report "Sweep: SWEEP_ACTIVE never deasserted" severity failure;
        if science_drained /= '1' then
            wait until science_drained = '1' for 100 us;
        end if;
        assert science_drained = '1' report "Sweep: SCIENCE_DRAINED did not assert" severity failure;
        wait for 1 us;
        assert step_requests = 4 report "Sweep: expected 4 step table requests for 2 sweeps x 2 steps, got " & integer'image(step_requests) severity failure;
        assert record_count >= 2 report "Sweep: insufficient science records" severity failure;
        assert record_count <= 125 report "Sweep: unexpectedly more than 125 records" severity failure;
        report "Sweep completed: 2 sweeps, " & integer'image(step_requests) & " table requests, " & integer'image(record_count) & " science records" severity note;
        read_block(record_count, 2, 1);
        report "PASS: nominal ADC_READ, ADC_Data_Packer, SWEEP_ROMEO, Packet_Saver and FPGA_Buffer integration" severity note;
        finished <= '1';
        wait;
    end process;

    watchdog : process
    begin
        wait for 2800 us;
        assert finished = '1' report "Nominal integration test did not finish within 2800 us" severity failure;
        wait;
    end process;

end sim;
