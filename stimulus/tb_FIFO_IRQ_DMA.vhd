library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_FIFO_IRQ_DMA is
end tb_FIFO_IRQ_DMA;

architecture sim of tb_FIFO_IRQ_DMA is

    signal w_clk : std_logic := '0';
    signal r_clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal we : std_logic := '0';
    signal re : std_logic := '1';
    signal data_in : std_logic_vector(31 downto 0) := (others => '0');
    signal data_out : std_logic_vector(7 downto 0);
    signal full : std_logic;
    signal empty : std_logic;
    signal afull : std_logic;
    signal uC_interrupt : std_logic;
    signal producer_done : std_logic := '0';
    signal dma_count : integer range 0 to 2 := 0;
    signal bytes_read : integer range 0 to 2048 := 0;
    signal bytes_checked : integer range 0 to 2048 := 0;

    function expected_byte(index : natural) return std_logic_vector is
        variable word_index : natural;
    begin
        word_index := index / 4;
        case index mod 4 is
            when 0 => return std_logic_vector(to_unsigned(word_index mod 256, 8));
            when 1 => return std_logic_vector(to_unsigned((word_index / 256) mod 256, 8));
            when others => return x"00";
        end case;
    end function;

begin

    w_clk <= not w_clk after 15625 ps;
    r_clk <= not r_clk after 13889 ps;

    fifo : entity work.FPGA_Buffer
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

    irq : entity work.Interrupt_Generator
        port map(
            clk => w_clk,
            reset => reset,
            afull => afull,
            uC_interrupt => uC_interrupt
        );

    producer : process
    begin
        wait for 500 ns;
        wait until falling_edge(w_clk);
        reset <= '0';
        wait for 500 ns;

        for i in 0 to 511 loop
            for wait_cycle in 0 to 4095 loop
                wait until falling_edge(w_clk);
                exit when full = '0';
            end loop;
            assert full = '0' report "Producer timed out waiting for FIFO space" severity failure;
            data_in <= std_logic_vector(to_unsigned(i, 32));
            we <= '1';
            wait until rising_edge(w_clk);
            wait for 1 ns;
            we <= '0';
        end loop;

        producer_done <= '1';
        report "Producer wrote 512 x 32-bit words" severity note;
        wait;
    end process;

    consumer : process
        variable byte_index : natural;
        variable expected : std_logic_vector(7 downto 0);
    begin
        wait until reset = '0';

        for block_index in 1 to 2 loop
            wait until rising_edge(uC_interrupt) for 120 us;
            assert uC_interrupt = '1' report "Missing interrupt for DMA block " & integer'image(block_index) severity failure;
            report "Interrupt detected: starting DMA block " & integer'image(block_index) severity note;

            wait until falling_edge(r_clk);
            re <= '0';

            for i in 0 to 1023 loop
                wait until rising_edge(r_clk);
                assert empty = '0' report "FIFO empty during DMA block " & integer'image(block_index) & " at byte " & integer'image(i) severity failure;
                wait for 2 ns;

                if i > 0 then
                    byte_index := (block_index - 1) * 1024 + i - 1;
                    expected := expected_byte(byte_index);
                    assert data_out = expected report "Data mismatch at byte " & integer'image(byte_index) & ": expected " & integer'image(to_integer(unsigned(expected))) & ", received " & integer'image(to_integer(unsigned(data_out))) severity failure;
                    bytes_checked <= byte_index + 1;
                end if;

                bytes_read <= (block_index - 1) * 1024 + i + 1;
                wait until falling_edge(r_clk);
            end loop;

            re <= '1';
            wait until rising_edge(r_clk);
            wait for 2 ns;
            byte_index := block_index * 1024 - 1;
            expected := expected_byte(byte_index);
            assert data_out = expected report "Data mismatch at final byte " & integer'image(byte_index) & ": expected " & integer'image(to_integer(unsigned(expected))) & ", received " & integer'image(to_integer(unsigned(data_out))) severity failure;
            bytes_checked <= block_index * 1024;
            dma_count <= block_index;
            report "DMA block " & integer'image(block_index) & " completed: 1024 reads and 1024 bytes verified" severity note;
        end loop;

        wait until producer_done = '1' for 50 us;
        assert producer_done = '1' report "Producer did not complete" severity failure;
        wait for 1 us;
        assert bytes_read = 2048 report "Incorrect number of DMA reads" severity failure;
        assert bytes_checked = 2048 report "Not all 2048 bytes were checked" severity failure;
        assert empty = '1' report "FIFO not empty after both DMA blocks" severity failure;
        assert afull = '0' report "AFULL stayed high after FIFO empty" severity failure;
        assert full = '0' report "FULL stayed high after FIFO empty" severity failure;
        report "PASS: all 2048 DMA data bytes matched expected values" severity note;
        report "PASS: two IRQ-driven DMA blocks completed and FIFO emptied" severity note;
        wait until rising_edge(uC_interrupt) for 50 us;
        assert uC_interrupt = '0' report "Spurious interrupt after FIFO emptied" severity failure;
        report "PASS: no extra interrupt after FIFO emptied" severity note;
        wait;
    end process;

end sim;
