library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity seeram_fp8_e5m2_adder is
    Port (
        seeram_a         : in  STD_LOGIC_VECTOR(7 downto 0);
        seeram_b         : in  STD_LOGIC_VECTOR(7 downto 0);
        seeram_result    : out STD_LOGIC_VECTOR(7 downto 0);
        seeram_overflow  : out STD_LOGIC;
        seeram_underflow : out STD_LOGIC
    );
end seeram_fp8_e5m2_adder;

architecture Behavioral of seeram_fp8_e5m2_adder is
begin
    process(seeram_a, seeram_b)
        variable v_sign_a, v_sign_b         : std_logic;
        variable v_exp_a, v_exp_b           : unsigned(4 downto 0);
        variable v_frac_a, v_frac_b         : unsigned(1 downto 0);
        variable v_eff_exp_a, v_eff_exp_b   : unsigned(4 downto 0);
        variable v_sig_a, v_sig_b           : unsigned(6 downto 0);
        variable shift_amt                  : integer;
        variable larger_exp                 : unsigned(4 downto 0);
        variable sig_large, sig_small       : unsigned(6 downto 0);
        variable sign_large, sign_small     : std_logic;
        variable sum_sig                    : unsigned(7 downto 0);
        variable sign_res                   : std_logic;
        variable norm_exp                   : unsigned(4 downto 0);
        variable norm_sig                   : unsigned(7 downto 0);
        variable guard, sticky              : std_logic;
        variable mant                       : unsigned(3 downto 0);
        variable exp_field                  : unsigned(4 downto 0);
        variable res                        : std_logic_vector(7 downto 0);
        variable ovf, unf                   : std_logic;

        -- Shift right and "jam" any bits that fall off into bit 0 (sticky bit)
        function align(x : unsigned(6 downto 0); sh : integer) return unsigned is
            variable r : unsigned(6 downto 0);
        begin
            if sh = 0 then
                return x;
            elsif sh > 6 then
                return "0000001";
            else
                r := shift_right(x, sh);
                if shift_left(r, sh) /= x then
                    r(0) := '1';
                end if;
                return r;
            end if;
        end function;
    begin
        ovf := '0';
        unf := '0';
        res := (others => '0');

        -- 1. Unpack inputs
        v_sign_a := seeram_a(7);
        v_exp_a  := unsigned(seeram_a(6 downto 2));
        v_frac_a := unsigned(seeram_a(1 downto 0));
        v_sign_b := seeram_b(7);
        v_exp_b  := unsigned(seeram_b(6 downto 2));
        v_frac_b := unsigned(seeram_b(1 downto 0));

        -- 2. Special cases: NaN, infinity, zero
        if (v_exp_a = "11111" and v_frac_a /= "00") or
           (v_exp_b = "11111" and v_frac_b /= "00") then
            res := "01111101";                                  -- NaN
        elsif v_exp_a = "11111" and v_exp_b = "11111" and v_sign_a /= v_sign_b then
            res := "01111101";                                  -- inf + (-inf) = NaN
        elsif v_exp_a = "11111" then
            res := seeram_a;                                    -- +/- infinity
        elsif v_exp_b = "11111" then
            res := seeram_b;
        elsif seeram_a(6 downto 0) = "0000000" and seeram_b(6 downto 0) = "0000000" then
            res := (v_sign_a and v_sign_b) & "0000000";         -- +0 unless both are -0
        elsif seeram_a(6 downto 0) = "0000000" then
            res := seeram_b;
        elsif seeram_b(6 downto 0) = "0000000" then
            res := seeram_a;
        else
            -- 3. Build significands: hidden bit at bit 6, fraction at 5:4,
            --    bits 3:0 are guard/round/sticky room
            if v_exp_a = "00000" then
                v_eff_exp_a := "00001";
                v_sig_a := "0" & v_frac_a & "0000";             -- subnormal
            else
                v_eff_exp_a := v_exp_a;
                v_sig_a := "1" & v_frac_a & "0000";             -- normal
            end if;
            if v_exp_b = "00000" then
                v_eff_exp_b := "00001";
                v_sig_b := "0" & v_frac_b & "0000";
            else
                v_eff_exp_b := v_exp_b;
                v_sig_b := "1" & v_frac_b & "0000";
            end if;

            -- 4. Compare exponents and align the smaller operand
            if v_eff_exp_a >= v_eff_exp_b then
                shift_amt  := to_integer(v_eff_exp_a - v_eff_exp_b);
                larger_exp := v_eff_exp_a;
                sig_large  := v_sig_a;
                sig_small  := align(v_sig_b, shift_amt);
                sign_large := v_sign_a;
                sign_small := v_sign_b;
            else
                shift_amt  := to_integer(v_eff_exp_b - v_eff_exp_a);
                larger_exp := v_eff_exp_b;
                sig_large  := v_sig_b;
                sig_small  := align(v_sig_a, shift_amt);
                sign_large := v_sign_b;
                sign_small := v_sign_a;
            end if;

            -- 5. Add or subtract significands
            if sign_large = sign_small then
                sum_sig  := resize(sig_large, 8) + resize(sig_small, 8);
                sign_res := sign_large;
            elsif sig_large >= sig_small then
                sum_sig  := resize(sig_large - sig_small, 8);
                sign_res := sign_large;
            else
                sum_sig  := resize(sig_small - sig_large, 8);
                sign_res := sign_small;
            end if;

            -- 6. Normalize
            if sum_sig = "00000000" then
                res := (others => '0');                         -- exact cancellation -> +0
            else
                norm_exp := larger_exp;
                norm_sig := sum_sig;

                if norm_sig(7) = '1' then
                    -- carry out: shift right once, keep lost bit as sticky
                    norm_sig := '0' & norm_sig(7 downto 1);
                    norm_sig(0) := norm_sig(0) or sum_sig(0);
                    norm_exp := norm_exp + 1;
                else
                    -- bounded loop (max 6 shifts) so synthesis can unroll it
                    for i in 0 to 5 loop
                        if norm_sig(6) = '0' and norm_exp > 1 then
                            norm_sig := norm_sig(6 downto 0) & '0';
                            norm_exp := norm_exp - 1;
                        end if;
                    end loop;
                end if;

                if norm_exp >= "11111" then
                    ovf := '1';
                    res := sign_res & "1111100";                -- infinity
                else
                    -- 7. Round to nearest, ties to even
                    guard  := norm_sig(3);
                    sticky := norm_sig(2) or norm_sig(1) or norm_sig(0);
                    mant   := '0' & norm_sig(6 downto 4);       -- {hidden, frac}

                    if guard = '1' and (sticky = '1' or mant(0) = '1') then
                        mant := mant + 1;
                    end if;

                    if mant(3) = '1' then                       -- rounding carried into exponent
                        exp_field := norm_exp + 1;
                    elsif mant(2) = '1' then                    -- normal (or subnormal became normal)
                        exp_field := norm_exp;
                    else                                        -- still subnormal
                        exp_field := "00000";
                    end if;

                    if exp_field >= "11111" then
                        ovf := '1';
                        res := sign_res & "1111100";
                    else
                        res := sign_res & std_logic_vector(exp_field) & std_logic_vector(mant(1 downto 0));
                        if exp_field = "00000" and (guard = '1' or sticky = '1') then
                            unf := '1';                         -- tiny AND inexact
                        end if;
                    end if;
                end if;
            end if;
        end if;

        seeram_result    <= res;
        seeram_overflow  <= ovf;
        seeram_underflow <= unf;
    end process;
end Behavioral;