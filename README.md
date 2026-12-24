# FP8 E5M2 in Quartus

This project is a floating-point adder written in VHDL. It adds two 8-bit FP8 E5M2 numbers and returns an 8-bit result, with flags for overflow and underflow. It handles rounding (round to nearest, ties to even), subnormals, infinity, NaN and zero.

## The E5M2 format

| Sign | Exponent | Mantissa |
|------|----------|----------|
| 1 bit | 5 bits (bias 15) | 2 bits |

Example: `0 01111 10` = +1.5

Normal numbers decode as `(-1)^sign × (1 + mantissa/4) × 2^(exponent - 15)`. An exponent of `11111` is reserved for infinity (mantissa `00`) and NaN (anything else), and an exponent of `00000` means a subnormal number. The largest finite value is `0x7B` (57344).

## Inputs and outputs

| Name | Width | Description |
|------|-------|-------------|
| `seeram_a` | 8 bits | First number (E5M2) |
| `seeram_b` | 8 bits | Second number (E5M2) |
| `seeram_result` | 8 bits | Sum `a + b` (E5M2) |
| `seeram_overflow` | 1 bit | High when the result is too large and becomes infinity |
| `seeram_underflow` | 1 bit | High when the result is subnormal and had to be rounded |

## Files

- `seeram_fp8_e5m2_adder.vhd`: the adder. It unpacks the inputs, handles special cases, aligns the exponents, adds or subtracts the significands, normalizes, and rounds.
- `seeram_fp8_e5m2_adder_tb.vhd`: a self-checking testbench with 17 test cases. It uses `assert` statements and prints an error message if a result is wrong.

## How to run

1. Open the `.qpf` file in Quartus Prime Lite 18.0
2. Click **Start Compilation**
3. To test it, run a simulation in ModelSim:
   - Set the ModelSim path under **Tools → Options → EDA Tool Options**.
   - Under **Assignments → Settings → EDA Tool Settings → Simulation**, set the test bench's top-level module to `seeram_fp8_e5m2_adder_tb`.
   - Run **Tools → Run Simulation Tool → RTL Simulation**.
   - Check the Transcript. A passing run ends with "Testbench finished" and no `Error:` lines. In the Wave window, set the radix to hexadecimal to compare against the expected values.

This project is tested in simulation only, not on an FPGA board.

## What I learned

I learned how a floating-point number is stored and how hardware adds two of them. The hidden leading 1 isn't stored, and the exponent is stored with a bias so it can represent negative powers. To add two numbers, you shift the smaller one so the exponents match, add the significands, then normalize and round the result. I also learned why guard and sticky bits matter: they let the adder tell an exact tie from slightly above a tie, so it can round correctly to nearest-even. On the tool side, I learned that Quartus can't synthesize a `while` loop with no fixed limit, so it has to be a bounded `for` loop, and that a testbench with `assert` statements is much more reliable than just looking at waveforms.
