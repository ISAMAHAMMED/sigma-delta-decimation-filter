close all;

% Locate the repository root from this script's location.
% Expected structure:
% sigma-delta-cic-decimator/
%   matlab/fft_2.m
%   results/simulation_outputs/fir_500.txt

scriptDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(scriptDir);

% Load the 500 Hz FIR output using a system-independent relative path.
outputFile = fullfile(repoRoot, 'results', 'simulation_outputs', 'fir_500.txt');

if ~isfile(outputFile)
    error('Output file not found: %s\nCheck that fir_500.txt is in results/simulation_outputs/.', outputFile);
end

v1 = load(outputFile);
v1 = v1 - 0.5; % Remove the DC component from digital signal.

NFFTv = 2000; % Last this many samples will be used to plot FFT
OSR = 2048;
Fs = 2e3; % Sampling frequency
len = length(v1);
v1 = v1(len-NFFTv+1:end); % Take last NFFTv samples of v1
L = length(v1);
FS = 1;
fv = Fs / 2 * linspace(0, 1, NFFTv / 2 + 1); % Frequency vector (Hz)

% No changes required below this line

% Compute PSD & plot
% Use this for no LEAKAGE :)

wind = hann(L, 'periodic');
fft_outv = fft(v1 .* wind, NFFTv);
% Ptot = (abs(fft_outv)).^2; % Power spectrum of the signal

% Normalise the peak of signal
Ptot = (abs(fft_outv)/(FS * sum(wind) * 1/4)).^2; % Power spectrum of the signal
fft_onesided = abs(Ptot(1:NFFTv/2+1));
figure;
semilogx(fv, 10*log10(fft_onesided));
xlim([10, 80e3])
xlabel('Frequency [Hz]');
ylabel('Amplitude [dB]');
grid on;

% SNDR calculation
% Select appropriate signal bin for SNDR calculation
fin = 500;
k = round(fin * NFFTv / Fs) + 1;
sigbin = k-1:k+1;

% For signal power, integrate over input signal BW
sigpow = sum(fft_onesided(sigbin));

% For noise power, integrate till Nyquist frequency and subtract signal
% power.
% npow = sum(fft_onesided(3:end)) - sigpow;
% Sum noise bins directly; avoids subtracting two huge, nearly equal values.
noise_bins = true(size(fft_onesided));
noise_bins(1:2) = false;       % Exclude DC and first frequency bin
noise_bins(sigbin) = false;    % Exclude the three desired-signal bins

npow = sum(fft_onesided(noise_bins));

sndr = 10*log10(sigpow./npow); % Compute SNDR

fprintf('FIR 500 Hz SNDR: %.2f dB\\n', sndr);
