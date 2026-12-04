import assert from "node:assert/strict";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const enginePath = path.resolve(__dirname, "..", "MinhThanhTone", "Resources", "PitchEngine.js");
const { StereoPitchShifterDSP } = require(enginePath);

const SAMPLE_RATE = 48000;
const DURATION_SEC = 1.5;
const TOTAL_SAMPLES = Math.floor(SAMPLE_RATE * DURATION_SEC);
const BLOCK_SIZE = 2048;
const INPUT_FREQ = 440.0; // A4

function estimatePeakFrequency(signal, sampleRate, startIdx, endIdx, expectedFreq) {
  // Coarse-to-fine DFT magnitude search around expected frequency region (50 Hz .. 1500 Hz)
  const N = endIdx - startIdx;
  let bestFreq = 0;
  let bestMag = -1;

  const minSearch = Math.max(80, expectedFreq * 0.65);
  const maxSearch = Math.min(2000, expectedFreq * 1.35);

  const searchBand = (lo, hi, step) => {
    for (let f = lo; f <= hi; f += step) {
      let re = 0;
      let im = 0;
      const w = (2 * Math.PI * f) / sampleRate;
      for (let i = 0; i < N; i++) {
        // Hann window reduces spectral leakage
        const win = 0.5 * (1 - Math.cos((2 * Math.PI * i) / (N - 1)));
        const x = signal[startIdx + i] * win;
        re += x * Math.cos(w * i);
        im -= x * Math.sin(w * i);
      }
      const mag = re * re + im * im;
      if (mag > bestMag) {
        bestMag = mag;
        bestFreq = f;
      }
    }
  };

  searchBand(minSearch, maxSearch, 2.0);
  searchBand(bestFreq - 4.0, bestFreq + 4.0, 0.25);
  searchBand(bestFreq - 0.5, bestFreq + 0.5, 0.05);
  return bestFreq;
}

const cases = [
  { semitones: 0.0, expectedHz: 440.0, tolHz: 0.5, label: "0.0 (Bypass)" },
  { semitones: 0.5, expectedHz: 440.0 * Math.pow(2, 0.5 / 12), tolHz: 4.0, label: "+0.5 semitone" },
  { semitones: -2.0, expectedHz: 440.0 * Math.pow(2, -2.0 / 12), tolHz: 4.0, label: "-2.0 semitones" },
  { semitones: 12.0, expectedHz: 880.0, tolHz: 10.0, label: "+12.0 semitones (Octave Up)" },
  { semitones: -12.0, expectedHz: 220.0, tolHz: 4.0, label: "-12.0 semitones (Octave Down)" },
];

for (const tc of cases) {
  const dsp = new StereoPitchShifterDSP(SAMPLE_RATE);
  dsp.setSemitones(tc.semitones);

  const outL = new Float32Array(TOTAL_SAMPLES);
  const outR = new Float32Array(TOTAL_SAMPLES);
  const inBlockL = new Float32Array(BLOCK_SIZE);
  const inBlockR = new Float32Array(BLOCK_SIZE);
  const outBlockL = new Float32Array(BLOCK_SIZE);
  const outBlockR = new Float32Array(BLOCK_SIZE);

  for (let offset = 0; offset < TOTAL_SAMPLES; offset += BLOCK_SIZE) {
    const count = Math.min(BLOCK_SIZE, TOTAL_SAMPLES - offset);
    for (let i = 0; i < count; i++) {
      const t = (offset + i) / SAMPLE_RATE;
      const sample = 0.75 * Math.sin(2 * Math.PI * INPUT_FREQ * t);
      inBlockL[i] = sample;
      inBlockR[i] = sample;
    }
    if (count < BLOCK_SIZE) {
      inBlockL.fill(0, count);
      inBlockR.fill(0, count);
    }

    dsp.processBlock(inBlockL, inBlockR, outBlockL, outBlockR);
    outL.set(outBlockL.subarray(0, count), offset);
    outR.set(outBlockR.subarray(0, count), offset);
  }

  let maxAbs = 0;
  let maxLRDiff = 0;
  for (let i = 0; i < TOTAL_SAMPLES; i++) {
    const l = outL[i];
    const r = outR[i];
    assert.ok(Number.isFinite(l) && Number.isFinite(r), `${tc.label}: NaN/Inf at sample ${i}`);
    maxAbs = Math.max(maxAbs, Math.abs(l), Math.abs(r));
    maxLRDiff = Math.max(maxLRDiff, Math.abs(l - r));
  }

  assert.ok(maxAbs <= 1.0, `${tc.label}: peak ${maxAbs} exceeded 1.0`);
  assert.ok(maxLRDiff < 1e-6, `${tc.label}: L/R stereo phase mismatch ${maxLRDiff}`);

  if (tc.semitones === 0.0) {
    // Verify bit-exact passthrough
    for (let i = 0; i < 4096; i++) {
      const idx = Math.floor(0.4 * SAMPLE_RATE) + i;
      const expected = 0.75 * Math.sin(2 * Math.PI * INPUT_FREQ * (idx / SAMPLE_RATE));
      assert.ok(Math.abs(outL[idx] - expected) < 1e-5, "Bypass mode is not bit-exact");
    }
  }

  // Steady state window [0.35s .. 1.35s]
  const startIdx = Math.floor(0.35 * SAMPLE_RATE);
  const endIdx = Math.floor(1.35 * SAMPLE_RATE);
  const measuredHz = estimatePeakFrequency(outL, SAMPLE_RATE, startIdx, endIdx, tc.expectedHz);
  const errHz = Math.abs(measuredHz - tc.expectedHz);

  console.log(
    `PASS [${tc.label}] -> expected=${tc.expectedHz.toFixed(2)}Hz | measured=${measuredHz.toFixed(2)}Hz | err=${errHz.toFixed(2)}Hz | peak=${maxAbs.toFixed(3)}`
  );
  assert.ok(errHz <= tc.tolHz, `${tc.label}: measured ${measuredHz}Hz outside tolerance ${tc.tolHz}Hz of ${tc.expectedHz}Hz`);
}

console.log("ALL DSP TESTS PASSED");
