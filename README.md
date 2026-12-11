# sigma-delta-decimation-filter
# Design and Performance Analysis of a CIC Decimator with FIR Passband Droop Compensation

A digital decimation-filter project for a sigma-delta ADC, implementing a second-order **Cascaded Integrator-Comb (CIC) decimator** followed by an optional five-tap **FIR passband-droop compensation filter**.

The project compares the CIC-only output against the FIR-compensated output for three input tones: **10 Hz, 500 Hz, and 990 Hz**. The measured Signal-to-Noise-and-Distortion Ratio (SNDR) values are included in the results.

---

## Table of contents

- [1. Project overview](#1-project-overview)
- [2. Design specifications](#2-design-specifications)
- [3. System architecture](#3-system-architecture)
- [4. CIC decimator](#4-cic-decimator)
- [5. FIR compensation filter](#5-fir-compensation-filter)
- [6. Repository structure](#6-repository-structure)
- [7. Description of every project file](#7-description-of-every-project-file)
- [8. Tools and prerequisites](#8-tools-and-prerequisites)
- [9. Running the project](#9-running-the-project)
- [10. MATLAB PSD and SNDR analysis](#10-matlab-psd-and-sndr-analysis)
- [11. Measured results](#11-measured-results)
- [12. Important implementation details and limitations](#12-important-implementation-details-and-limitations)
- [13. Reproducing and extending the experiments](#13-reproducing-and-extending-the-experiments)

---

## 1. Project overview

Sigma-delta analog-to-digital converters (ADCs) commonly produce a high-rate, low-resolution digital bitstream. The quantisation noise is shaped so that much of it lies outside the signal band. A digital decimation filter is then used to suppress out-of-band noise and reduce the sampling rate.

This project implements and evaluates two processing configurations:

1. **CIC-only:** a second-order CIC decimator that reduces the input sampling rate without using multipliers.
2. **CIC + FIR:** the same CIC decimator followed by a five-tap symmetric FIR filter intended to compensate for the CIC filter's passband droop.

Both configurations are evaluated using input tones at 10 Hz, 500 Hz, and 990 Hz. The outputs are captured from RTL simulation and analysed in MATLAB using an FFT-based power spectral density (PSD) and SNDR calculation.

### Project goals

- Implement a second-order CIC decimator in Verilog.
- Reduce a 10 MHz input stream by a decimation factor of 2048.
- Study the passband droop introduced by the CIC response.
- Design a short symmetric FIR filter to partially compensate for this droop.
- Implement the FIR coefficients using Q3.13 fixed-point representation.
- Compare CIC-only and FIR-compensated results using PSD plots and SNDR.
- Provide the RTL, input test vectors, analysis script, and measured results in a reproducible repository.

---

## 2. Design specifications

| Parameter | Value |
|---|---:|
| Input sampling frequency, $F_s$ | 10 MHz |
| Decimation factor, $R$ | 2048 |
| CIC order, $N$ | 2 |
| Differential delay, $M$ | 1 |
| Actual CIC output sampling frequency | 4882.8125 Hz |
| Output Nyquist frequency | 2441.40625 Hz |
| CIC internal register width | 24 bits |
| CIC output width | 20 bits |
| FIR number of taps | 5 |
| FIR coefficient format | Q3.13 |
| FIR coefficient scale factor | 8192 |
| Input test tones | 10 Hz, 500 Hz, 990 Hz |

The decimated output rate is

```math
F_{\mathrm{out}} = \frac{F_s}{R}
= \frac{10,000,000}{2048}
= 4882.8125\ \text{Hz}.
```

The output Nyquist frequency is therefore approximately 2441.40625 Hz.

---

## 3. System architecture

The data path consists of a high-rate input stream, the CIC decimator, and an optional FIR compensation stage.

```text
                  High-rate sigma-delta input
                           10 MHz
                              |
                              v
                    +-------------------+
                    |  CIC Integrators  |
                    |     2 stages      |
                    |    24-bit state   |
                    +-------------------+
                              |
                              v
                    +-------------------+
                    |   Downsampler     |
                    |      R = 2048     |
                    +-------------------+
                              |
                              v
                    +-------------------+
                    |    CIC Combs      |
                    |     2 stages      |
                    |      M = 1        |
                    +-------------------+
                              |
                              v
                       CIC output
                    4882.8125 samples/s
                              |
                  +-----------+-----------+
                  |                       |
                  v                       v
             CIC-only path          Compensated path
                  |                       |
                  |                +----------------+
                  |                | 5-tap FIR      |
                  |                | Q3.13          |
                  |                +----------------+
                  |                       |
                  v                       v
             CIC output file         FIR output file
                  |                       |
                  +-----------+-----------+
                              |
                              v
                      MATLAB analysis
                       FFT / PSD / SNDR
```

For the CIC-only experiment, the FIR stage is bypassed and the CIC output samples are captured. For the compensated experiment, the valid CIC samples are passed through the FIR and the FIR output samples are captured.

---

## 4. CIC decimator

### 4.1 Why a CIC filter?

A CIC filter is useful in high-rate decimation because it can be implemented using adders, subtractors, and delay registers. It does not require general-purpose multipliers or explicit coefficient storage.

The integrator stages operate at the high input sampling rate. After downsampling, the comb stages operate at the lower output rate. This arrangement makes CIC filters attractive for sigma-delta ADC decimation.

### 4.2 Transfer function

For a CIC filter with order $N$, decimation factor $R$, and differential delay $M$, the transfer function referred to the high-rate input is

```math
H_{\mathrm{CIC}}(z) =
\left(\frac{1-z^{-RM}}{1-z^{-1}}\right)^N
```
For this project, $N=2$, $R=2048$, and $M=1$:

For this project, $N=2$, $R=2048$, and $M=1$.

```math
H_{\mathrm{CIC}}(z) =
\left(\frac{1-z^{-2048}}{1-z^{-1}}\right)^2
```
The unnormalised DC gain is

```math
G_{\mathrm{DC}}=(RM)^N=2048^2=4,194,304=2^{22}.
```

The CIC response has a sinc-shaped magnitude response. Its gain is approximately unity near DC when normalised, but decreases as frequency increases. This frequency-dependent attenuation is called **passband droop**.

### 4.3 RTL implementation

The CIC RTL is provided in:

```text
rtl/cic_baseline.v
```

The implementation follows the two-integrator, downsampler, two-comb architecture. It uses 24-bit signed internal registers and produces a 20-bit output. An 11-bit counter implements the decimation interval of 2048 input clock cycles.

The output-valid signal indicates when a decimated sample is available. Downstream logic should use this valid signal rather than treating every input-clock cycle as a new CIC output sample.

The RTL shifts the 24-bit result right by four bits before writing the 20-bit output. This is an arithmetic shift, so the sign is preserved and the discarded low bits are truncated.

---

## 5. FIR compensation filter

### 5.1 Why add an FIR filter?

The CIC filter's passband droop attenuates higher frequencies more than frequencies near DC. A compensation filter can be placed after the CIC to provide a rising frequency response over the intended passband.

The FIR stage operates at the lower CIC output rate, so its processing rate is much lower than the original 10 MHz input rate.

The FIR is an approximate compensation filter. It is not an exact inverse of the CIC response at every frequency.

### 5.2 Five-tap symmetric structure

The FIR uses the symmetric coefficient arrangement

```math
h=[a,\ b,\ c,\ b,\ a].
```

Its frequency response can be written as

```math
H_{\mathrm{FIR}}(e^{j\omega})
=
\frac{e^{-j2\omega}}{8192}
\left(c+2b\cos\omega+2a\cos 2\omega\right).
```

The symmetry gives the filter linear phase, with a nominal group delay of two output samples.

### 5.3 Coefficient derivation

The coefficient design uses three constraints:

1. Unity gain at DC.
2. A target gain of 1.234 at the 500 Hz design point.
3. A target gain of approximately 2.4 near the Nyquist point of an approximate 2 kHz output-rate model.

These constraints give the approximate floating-point coefficients

```math
a=0.1165,\qquad b=-0.3500,\qquad c=1.4670.
```

The coefficients are quantised to Q3.13 by multiplying by $2^{13}=8192$ and rounding. The final integer coefficients are

```math
[954,\ -2867,\ 12018,\ -2867,\ 954].
```

Their sum is 8192, giving unity DC gain after division by 8192.

### 5.4 RTL implementation

The FIR RTL is provided in:

```text
rtl/fir_baseline.v
```

The module uses the five coefficients above, a four-sample delay line, a 40-bit accumulator, and a 20-bit signed output. The filter updates when its input-valid signal is asserted. It rounds the accumulated result when scaling by 8192.

The FIR output-valid signal marks the availability of a new compensated output sample.

---

## 6. Repository structure

The intended repository layout is:

```text
sigma-delta-cic-decimator/
│
├── README.md
├── LICENSE
├── .gitignore
│
├── rtl/
│   ├── cic_baseline.v
│   └── fir_baseline.v
│
├── simulation/
│   └── README.md
│
├── matlab/
│   └── fft_2.m
│
├── test_vectors/
│   ├── hz10.mem
│   ├── hz500.mem
│   └── hz990.mem
│
├── results/
│   ├── simulation_outputs/
│   │   ├── cic_10.txt
│   │   ├── cic_500.txt
│   │   ├── cic_990.txt
│   │   ├── fir_10.txt
│   │   ├── fir_500.txt
│   │   └── fir_990.txt
│   │
│   ├── plots/
│   │   ├── cic_10Hz_psd.png
│   │   ├── cic_500Hz_psd.png
│   │   ├── cic_990Hz_psd.png
│   │   ├── fir_10Hz_psd.png
│   │   ├── fir_500Hz_psd.png
│   │   └── fir_990Hz_psd.png
│   │
│   └── sndr_comparison.csv
│
└── docs/
    └── project_report.pdf
```

This is the intended organisation. A file should only be considered present once it has actually been added to the repository. In particular, the simulation testbench and any plots not yet committed must be added before the repository can be run end-to-end by another user.

---

## 7. Description of every project file

### 7.1 `README.md`

This document. It explains the project, design, repository contents, simulation procedure, analysis workflow, and measured results.

### 7.2 `LICENSE`

Specifies the terms under which project files may be used, modified, and redistributed. Check the ownership and licensing terms of any workshop-provided source code or test vectors before applying a licence to those materials.

### 7.3 `.gitignore`

Lists generated files and directories that should not be committed, such as Vivado cache folders, simulation waveforms, temporary logs, and operating-system metadata. It should not exclude the source RTL, MATLAB script, input vectors, numerical output data, plots, or report.

### 7.4 `rtl/cic_baseline.v`

The Verilog implementation of the second-order CIC decimator. It accepts the high-rate signed input samples, performs integration, decimation, and comb filtering, and produces a 20-bit output with a valid signal.

### 7.5 `rtl/fir_baseline.v`

The Verilog implementation of the five-tap symmetric Q3.13 FIR compensation filter. It processes valid CIC output samples and produces compensated output samples.

### 7.6 `test_vectors/hz10.mem`, `hz500.mem`, and `hz990.mem`

These files contain the one-bit input stimulus streams for the three test frequencies. Each file contains 4,096,026 binary samples, represented as one `0` or `1` per line.

The simulation testbench reads the appropriate memory file and drives the input stream into the RTL. These are input stimulus files, not filter output files.

### 7.7 Simulation testbench

A Verilog testbench is needed to:

- Read one of the `.mem` stimulus files.
- Generate the clock and reset.
- Drive the input samples into the CIC.
- Capture CIC output samples when the CIC output-valid signal is asserted.
- For the compensated experiment, pass valid CIC samples into the FIR and capture FIR output samples when the FIR output-valid signal is asserted.
- Write the captured numerical samples to the corresponding `.txt` output file.

**The testbench is a required part of the reproduction flow, but it is not included in the currently documented file inventory.** Add the actual project testbench to `simulation/` before expecting another user to regenerate the output files. Do not replace it with an invented testbench.

### 7.8 `matlab/fft_2.m`

The MATLAB script loads a simulation output text file, removes the configured DC offset, selects the final 2000 samples, applies a periodic Hann window, computes the FFT, plots the one-sided spectrum, and calculates SNDR by integrating the selected signal bins and the remaining noise bins.

The current repository version is configured for:

```text
results/simulation_outputs/fir_500.txt
```

It locates the repository root relative to the script's own location. Therefore, it does not depend on a user-specific absolute Windows or macOS path, provided the repository folder structure is preserved.

The script currently uses `Fs = 2e3`, `NFFTv = 2000`, and `fin = 500`. These settings are retained from the supplied analysis script. See [Important implementation details and limitations](#12-important-implementation-details-and-limitations) before interpreting its frequency axis or using it for other tones.

### 7.9 `results/simulation_outputs/`

Stores the numerical output samples captured from RTL simulation.

- `cic_10.txt`, `cic_500.txt`, and `cic_990.txt` are the CIC-only output sequences.
- `fir_10.txt`, `fir_500.txt`, and `fir_990.txt` are the FIR-compensated output sequences.

Each file should contain one numerical output sample per line. The output files are analysis inputs; they are not the original one-bit stimulus files.

### 7.10 `results/plots/`

Stores PSD figures generated from the numerical output files. The six suggested filenames distinguish the CIC-only and FIR-compensated results for each input tone. Add the actual generated plots here; the filenames in the tree are the intended naming convention.

### 7.11 `results/sndr_comparison.csv`

A compact table of the measured SNDR results from the project report. It can be opened in spreadsheet software or loaded by Python/MATLAB for further plotting.

Current contents:

```csv
input_tone_hz,cic_only_sndr_db,fir_compensated_sndr_db,sndr_change_db
10,104.78,99.72,-5.06
500,117.90,119.65,1.75
990,97.70,100.16,2.46
```

The change column is defined as

```math
\Delta\mathrm{SNDR}
=
\mathrm{SNDR}_{\mathrm{FIR}}
-
\mathrm{SNDR}_{\mathrm{CIC}}.
```

### 7.12 `docs/project_report.pdf`

The detailed project report. It describes the CIC architecture, FIR coefficient derivation, RTL behaviour, PSD comparisons, measured SNDR results, and design limitations.

---

## 8. Tools and prerequisites

To reproduce the project from source, a user needs:

- **Xilinx Vivado** or a compatible Verilog simulator to compile and simulate the RTL and testbench.
- **MATLAB** to run the FFT, PSD, and SNDR analysis.
- The MATLAB Signal Processing Toolbox if required by the installed MATLAB release for the `hann` function.
- The repository files, including the actual simulation testbench and all three input memory files.

The RTL and MATLAB analysis are separate stages: MATLAB does not run the Verilog simulation. It analyses the numerical output files produced by the simulator.

---

## 9. Running the project

The following is the intended end-to-end workflow. The exact Vivado project setup and simulator commands depend on the testbench and project files added to `simulation/`.

### Step 1: Clone the repository

```bash
git clone <YOUR_GITHUB_REPOSITORY_URL>
cd sigma-delta-cic-decimator
```

### Step 2: Check the repository contents

Confirm that the following are present:

- `rtl/cic_baseline.v`
- `rtl/fir_baseline.v`
- `test_vectors/hz10.mem`
- `test_vectors/hz500.mem`
- `test_vectors/hz990.mem`
- The actual simulation testbench in `simulation/`
- `matlab/fft_2.m`

The testbench must refer to the test-vector files using a path that works from the simulator's working directory. Avoid hard-coded paths that point to the original developer's computer.

### Step 3: Create or open the simulation project

Open Vivado and create a project for the target FPGA/simulation environment, or open the project supplied with the repository if one is added.

Add the CIC and FIR Verilog modules and the actual testbench as simulation sources. Ensure the testbench's top module is selected as the simulation top.

### Step 4: Run the CIC-only simulation

For each input tone:

1. Select the corresponding `.mem` file.
2. Configure the testbench to drive the input stream.
3. Run the simulation.
4. Capture the CIC output when its output-valid signal is asserted.
5. Write the numerical samples to the matching output file.

The expected output filenames are:

| Input stimulus | Captured CIC-only output |
|---|---|
| `hz10.mem` | `cic_10.txt` |
| `hz500.mem` | `cic_500.txt` |
| `hz990.mem` | `cic_990.txt` |

Save the files under `results/simulation_outputs/`.

### Step 5: Run the CIC + FIR simulation

Repeat the three simulations with the FIR stage enabled.

The testbench must pass CIC samples to the FIR only when the CIC output-valid signal is asserted. Capture the FIR output using the FIR output-valid signal.

| Input stimulus | Captured FIR output |
|---|---|
| `hz10.mem` | `fir_10.txt` |
| `hz500.mem` | `fir_500.txt` |
| `hz990.mem` | `fir_990.txt` |

Save these files under `results/simulation_outputs/`.

### Step 6: Run the MATLAB analysis

Once the numerical output files have been generated, run the MATLAB script as described in the next section. The currently supplied `fft_2.m` analyses the 500 Hz FIR output. To analyse other files, update the selected input filename and the corresponding signal frequency consistently, or use a separately configured analysis script.

### Step 7: Save plots and update the comparison

Save the generated PSD plots under `results/plots/`. The measured SNDR table is stored in `results/sndr_comparison.csv`.

The CSV currently records the values reported in the project report. If simulations are rerun with different RTL, stimulus, or analysis settings, regenerate the CSV from the new measurements and document the changed methodology.

---

## 10. MATLAB PSD and SNDR analysis

### 10.1 Expected folder arrangement

The script uses its own location to identify the repository root. It expects the output file at:

```text
sigma-delta-cic-decimator/
├── matlab/
│   └── fft_2.m
└── results/
    └── simulation_outputs/
        └── fir_500.txt
```

The path is constructed using MATLAB functions:

```matlab
scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);

outputFile = fullfile(repoRoot, 'results', ...
    'simulation_outputs', 'fir_500.txt');
```

`fullfile` uses the correct path separator for the operating system. A user does not need to edit a Windows drive path or a macOS home-directory path.

### 10.2 Running the script

1. Open MATLAB.
2. Open `matlab/fft_2.m` in the MATLAB Editor.
3. Make sure the output file exists at the expected location.
4. Click **Run**, or execute the script from the Command Window:

```matlab
run('/path/to/sigma-delta-cic-decimator/matlab/fft_2.m')
```

Replace the example path with the actual location of the cloned repository.

The script should load the output samples, process the selected segment, display a PSD plot, and print the calculated SNDR value.

### 10.3 What the analysis does

The current script:

1. Loads the selected output text file.
2. Subtracts 0.5 from the samples as a DC-offset operation.
3. Selects the final 2000 samples.
4. Applies a periodic Hann window.
5. Computes a 2000-point FFT.
6. Forms a one-sided power-spectrum array using its existing normalisation.
7. Selects the three bins around the configured fundamental frequency.
8. Sums those bins for signal power.
9. Sums the remaining included bins, excluding DC and the first bin, for noise-plus-distortion power.
10. Calculates

```math
\mathrm{SNDR}
=
10\log_{10}
\left(
\frac{P_{\mathrm{signal}}}{P_{\mathrm{noise+distortion}}}
\right).
```

The exact analysis settings are part of the measurement method. Keep them consistent when comparing runs.

### 10.4 Analysing all six output files

The current `fft_2.m` is a single-case script configured for `fir_500.txt` and a 500 Hz signal bin. It is not yet an automatic six-file batch-analysis script.

For each additional case, the selected filename and `fin` must match the data being analysed. For example:

| Output file | Signal frequency setting |
|---|---:|
| `cic_10.txt` | 10 Hz |
| `cic_500.txt` | 500 Hz |
| `cic_990.txt` | 990 Hz |
| `fir_10.txt` | 10 Hz |
| `fir_500.txt` | 500 Hz |
| `fir_990.txt` | 990 Hz |

Do not change only the filename while leaving the signal-frequency setting unchanged.

---

## 11. Measured results

The following measured SNDR values are transcribed from the project report.

| Input tone | CIC-only SNDR | FIR-compensated SNDR | Change |
|---:|---:|---:|---:|
| 10 Hz | 104.78 dB | 99.72 dB | -5.06 dB |
| 500 Hz | 117.90 dB | 119.65 dB | +1.75 dB |
| 990 Hz | 97.70 dB | 100.16 dB | +2.46 dB |

The FIR improves measured SNDR at 500 Hz and 990 Hz, but reduces it at 10 Hz. It should therefore not be described as improving SNDR at every tested frequency.

### Interpretation

- **10 Hz:** The measured SNDR decreases by 5.06 dB after FIR compensation.
- **500 Hz:** The measured SNDR increases by 1.75 dB.
- **990 Hz:** The measured SNDR increases by 2.46 dB.

The report discusses possible reasons for the mixed results, including the FIR's frequency-dependent gain, the approximate coefficient design, quantisation and rounding effects, and the difference between passband compensation and noise reduction. The measurements do not establish that any single one of these effects is the sole cause.

The source report's PSD figures are useful for qualitative comparison, while the numerical SNDR table provides the quantitative comparison.

---

## 12. Important implementation details and limitations

This section is important when reproducing or extending the results.

### 12.1 Actual output rate versus FIR coefficient-design model

The actual output sampling rate for a 10 MHz input and decimation factor of 2048 is 4882.8125 Hz.

However, the FIR coefficient derivation in the report uses an approximate 2 kHz output-rate model to set its compensation constraints. The coefficients should therefore be understood as an approximate compensation design, not an exact inverse of the CIC response at the actual output rate.

### 12.2 MATLAB sampling-frequency setting

The current `fft_2.m` script uses:

```matlab
Fs = 2e3;
```

This is the sampling-frequency value used by that analysis script. It differs from the actual CIC output rate of 4882.8125 Hz stated in the design report.

Consequently, the script's frequency axis and signal-bin calculation reflect the configured 2 kHz analysis rate. The reported SNDR values are reproduced in the CSV as documented measurements; they should not be presented as having been independently recalculated using the actual output rate.

Before producing a new, physically calibrated frequency-axis analysis, confirm the sample-capture method and update the sampling-frequency and bin-selection settings consistently. Such a change may alter the analysis and should be documented rather than silently applied to the existing results.

### 12.3 CIC scaling and truncation

The CIC has an unnormalised DC gain of $2^{22}$. The RTL shifts its 24-bit result right by four bits before producing a 20-bit output, leaving an integer DC gain of $2^{18}$ for the stated input scaling. The shift truncates discarded low bits.

### 12.4 FIR rounding and output range

The FIR uses a 40-bit accumulator and rounds when scaling by 8192. Its result is stored in a 20-bit signed output register without saturation logic. The report notes that the output can exceed the 20-bit range for sufficiently large input magnitudes.

### 12.5 Startup samples

The FIR delay line is reset to zero. Its first four outputs after reset are startup transients. The analysis script selects the final 2000 samples, but users should still ensure that the captured output contains a settled portion of the simulation.

### 12.6 Simulation reproducibility

The testbench determines how input vectors are read, how reset and clocks are applied, which valid pulses are captured, and how output samples are written. Those details must be included with the repository for another user to reproduce the output files from RTL. The testbench is not currently part of the documented file inventory.

---

## 13. Reproducing and extending the experiments

For a reliable comparison:

1. Use the same RTL revision for all three input tones.
2. Use the matching `.mem` file for each frequency.
3. Capture only samples marked valid by the relevant module.
4. Use the same number of settled output samples for CIC-only and FIR-compensated analysis.
5. Keep FFT length, window, signal-bin selection, noise-bin selection, and sampling-frequency assumptions consistent.
6. Record any change to the RTL, testbench, stimulus, or MATLAB analysis.
7. Regenerate the PSD plots and SNDR CSV if the measurements change.

Possible future improvements include:

- Adding the actual simulation testbench and a documented Vivado project setup.
- Extending MATLAB analysis to process all six output files in one run.
- Saving PSD plots automatically with consistent axes and labels.
- Verifying the actual output sampling rate used during sample capture and aligning the MATLAB frequency axis with it.
- Redesigning the FIR coefficients for the actual output rate and a clearly defined passband, then comparing the new measurements against the existing baseline.

---

---

## Summary

This project implements a second-order CIC decimator for a sigma-delta ADC stream and evaluates a five-tap Q3.13 FIR filter for passband-droop compensation. It includes Verilog RTL, one-bit test vectors, MATLAB analysis, numerical simulation results, and a measured SNDR comparison.

The measured results show that the FIR compensation improves SNDR at 500 Hz and 990 Hz, while degrading it at 10 Hz. The project also documents an important limitation: the FIR coefficient design and the current MATLAB sampling-frequency setting use an approximate 2 kHz model, whereas the actual CIC output rate for the stated configuration is 4882.8125 Hz.


