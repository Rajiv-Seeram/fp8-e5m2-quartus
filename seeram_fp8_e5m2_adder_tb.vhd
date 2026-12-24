library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity seeram_fp8_e5m2_adder_tb is
end seeram_fp8_e5m2_adder_tb;

architecture Behavior of seeram_fp8_e5m2_adder_tb is

    component seeram_fp8_e5m2_adder
        Port (
            seeram_a         : in  STD_LOGIC_VECTOR(7 downto 0);
            seeram_b         : in  STD_LOGIC_VECTOR(7 downto 0);
            seeram_result    : out STD_LOGIC_VECTOR(7 downto 0);
            seeram_overflow  : out STD_LOGIC;
            seeram_underflow : out STD_LOGIC
        );
    end component;

    signal tb_seeram_a         : std_logic_vector(7 downto 0) := (others => '0');
    signal tb_seeram_b         : std_logic_vector(7 downto 0) := (others => '0');
    signal tb_seeram_result    : std_logic_vector(7 downto 0);
    signal tb_seeram_overflow  : std_logic;
    signal tb_seeram_underflow : std_logic;

begin

    uut: seeram_fp8_e5m2_adder
        port map (
            seeram_a         => tb_seeram_a,
            seeram_b         => tb_seeram_b,
            seeram_result    => tb_seeram_result,
            seeram_overflow  => tb_seeram_overflow,
            seeram_underflow => tb_seeram_underflow
        );

    stim_proc: process
        function hex(v : std_logic_vector(7 downto 0)) return string is
            constant digits : string(1 to 16) := "0123456789ABCDEF";
        begin
            return digits(to_integer(unsigned(v(7 downto 4))) + 1) &
                   digits(to_integer(unsigned(v(3 downto 0))) + 1);
        end function;

        procedure check(a, b, expected : std_logic_vector(7 downto 0);
                        name           : string) is
        begin
            tb_seeram_a <= a;
            tb_seeram_b <= b;
            wait for 10 ns;
            assert tb_seeram_result = expected
                report name & ": expected 0x" & hex(expected) &
                       " but got 0x" & hex(tb_seeram_result)
                severity error;
        end procedure;
    begin
        wait for 20 ns;

        -- Basic cases (the original six tests)
        check("00111100", "00111100", "01000000", "1.0 + 1.0 = 2.0");
        check("00111100", "00111000", "00111110", "1.0 + 0.5 = 1.5");
        check("00111100", "10111100", "00000000", "1.0 + -1.0 = 0");
        check("00111100", "00111110", "01000001", "1.0 + 1.5 = 2.5");
        check("00000000", "00111110", "00111110", "0 + 1.5 = 1.5");
        check("01111011", "01111011", "01111100", "max + max = inf");
        assert tb_seeram_overflow = '1'
            report "max + max should raise overflow" severity error;

        -- Commutativity
        check("00111110", "00111100", "01000001", "1.5 + 1.0 = 2.5");

        -- Signs and subtraction with different exponents
        check("10111100", "10111100", "11000000", "-1.0 + -1.0 = -2.0");
        check("01000000", "10111000", "00111110", "2.0 + -0.5 = 1.5");

        -- Special values
        check("01111100", "00111100", "01111100", "inf + 1.0 = inf");
        check("01111100", "11111100", "01111101", "inf + -inf = NaN");
        check("01111101", "00111100", "01111101", "NaN + 1.0 = NaN");

        -- Subnormals
        check("00000001", "00000001", "00000010", "tiny + tiny = 2*tiny");
        check("00000011", "00000001", "00000100", "subnormal rolls into smallest normal");

        -- Rounding (round to nearest, ties to even)
        check("00111100", "00110000", "00111100", "1.0 + 0.125 tie -> 1.0 (even)");
        check("00111101", "00110000", "00111110", "1.25 + 0.125 tie -> 1.5 (even)");
        check("00111100", "00000001", "00111100", "1.0 + tiny = 1.0");

        report "Testbench finished" severity note;
        wait;
    end process;

end Behavior;