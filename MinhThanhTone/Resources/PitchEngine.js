/**
 * MT Karaoke Tone — Stereo Real-Time Pitch-Shifter DSP & WKWebView Bridge
 *
 * CSP / TrustedTypes compliant for m.youtube.com & www.youtube.com:
 *  - Pure static DOM/WebAudio JS (zero dynamic HTML/script injection or Blob Worker URLs).
 *  - Phase-aligned stereo dual-tap overlapping circular delay line with Hann (sin^2/cos^2) windowing.
 */
(function (root) {
  "use strict";

  var BUFFER_SIZE = 16384; // Power of 2 for fast bitmask wrap
  var BUFFER_MASK = BUFFER_SIZE - 1;
  var WINDOW_SIZE = 2048; // ~42.6ms at 48kHz — clean music & vocal grain size
  var MIN_DELAY = 24;
  var SEARCH_SPAN = 512; // Covers wavelengths down to ~93 Hz at 48kHz for phase alignment
  var CORR_LEN = 64;

  function clamp(val, min, max) {
    return val < min ? min : val > max ? max : val;
  }

  function StereoPitchShifterDSP(sampleRate) {
    this.sampleRate = sampleRate || 48000;
    this.bufL = new Float32Array(BUFFER_SIZE);
    this.bufR = new Float32Array(BUFFER_SIZE);
    this.writeIndex = 0;
    this.phasor = 0.0;
    this.baseOffset1 = MIN_DELAY;
    this.baseOffset2 = MIN_DELAY;
    this.semitones = 0.0;
    this.targetRatio = 1.0;
    this.currentRatio = 1.0;
  }

  StereoPitchShifterDSP.prototype.setSemitones = function (semi) {
    var s = clamp(Number(semi) || 0.0, -12.0, 12.0);
    this.semitones = s;
    this.targetRatio = Math.pow(2.0, s / 12.0);
  };

  StereoPitchShifterDSP.prototype.reset = function () {
    this.bufL.fill(0);
    this.bufR.fill(0);
    this.writeIndex = 0;
    this.phasor = 0.0;
    this.baseOffset1 = MIN_DELAY;
    this.baseOffset2 = MIN_DELAY;
    this.currentRatio = this.targetRatio;
  };

  StereoPitchShifterDSP.prototype._readLinear = function (buf, delaySamples) {
    var pos = this.writeIndex - delaySamples;
    if (pos < 0) {
      pos += BUFFER_SIZE;
    }
    var idx0 = Math.floor(pos) & BUFFER_MASK;
    var idx1 = (idx0 + 1) & BUFFER_MASK;
    var frac = pos - Math.floor(pos);
    var s0 = buf[idx0];
    var s1 = buf[idx1];
    return s0 + frac * (s1 - s0);
  };

  StereoPitchShifterDSP.prototype._findAlignedOffset = function (targetDelay, refDelay) {
    // Find baseOffset in [MIN_DELAY, MIN_DELAY + SEARCH_SPAN] where waveform around
    // (writeIndex - (targetDelay + offset)) best matches waveform around (writeIndex - refDelay).
    var bufL = this.bufL;
    var bufR = this.bufR;
    var wIdx = this.writeIndex;
    var refBase = Math.round(wIdx - refDelay);
    var candBase = Math.round(wIdx - targetDelay);

    var bestOffset = MIN_DELAY;
    var bestErr = 1e30;

    for (var k = MIN_DELAY; k <= MIN_DELAY + SEARCH_SPAN; k += 2) {
      var err = 0.0;
      var cPos = candBase - k;
      for (var m = 0; m < CORR_LEN; m += 2) {
        var rIdx = (refBase - m) & BUFFER_MASK;
        var kIdx = (cPos - m) & BUFFER_MASK;
        var dL = bufL[rIdx] - bufL[kIdx];
        var dR = bufR[rIdx] - bufR[kIdx];
        err += dL * dL + dR * dR;
        if (err >= bestErr) break;
      }
      if (err < bestErr) {
        bestErr = err;
        bestOffset = k;
      }
    }

    // Refine +/-1 sample around coarse winner
    var fineLo = Math.max(MIN_DELAY, bestOffset - 1);
    var fineHi = Math.min(MIN_DELAY + SEARCH_SPAN, bestOffset + 1);
    for (var kf = fineLo; kf <= fineHi; kf++) {
      var errF = 0.0;
      var cPosF = candBase - kf;
      for (var mf = 0; mf < CORR_LEN; mf++) {
        var rIdxF = (refBase - mf) & BUFFER_MASK;
        var kIdxF = (cPosF - mf) & BUFFER_MASK;
        var dLF = bufL[rIdxF] - bufL[kIdxF];
        var dRF = bufR[rIdxF] - bufR[kIdxF];
        errF += dLF * dLF + dRF * dRF;
        if (errF >= bestErr) break;
      }
      if (errF < bestErr) {
        bestErr = errF;
        bestOffset = kf;
      }
    }

    return bestOffset;
  };

  StereoPitchShifterDSP.prototype.processBlock = function (inL, inR, outL, outR) {
    var len = inL.length;
    var rIn = inR || inL;
    var bypass =
      Math.abs(this.semitones) < 0.001 && Math.abs(this.currentRatio - 1.0) < 0.001;

    if (bypass) {
      this.currentRatio = 1.0;
      for (var i = 0; i < len; i++) {
        var xl = inL[i];
        var xr = rIn[i];
        this.bufL[this.writeIndex] = xl;
        this.bufR[this.writeIndex] = xr;
        this.writeIndex = (this.writeIndex + 1) & BUFFER_MASK;
        outL[i] = xl;
        if (outR && outR !== outL) {
          outR[i] = xr;
        }
      }
      return;
    }

    var bufL = this.bufL;
    var bufR = this.bufR;

    for (var j = 0; j < len; j++) {
      var inSampleL = inL[j];
      var inSampleR = rIn[j];

      bufL[this.writeIndex] = inSampleL;
      bufR[this.writeIndex] = inSampleR;

      // Smooth pitch ratio changes to avoid zipper/click noise while dragging slider
      this.currentRatio += 0.0025 * (this.targetRatio - this.currentRatio);

      // Shared stereo phasor keeps Left & Right 100% phase-locked
      var prevP1 = this.phasor;
      var prevP2 = prevP1 >= 0.5 ? prevP1 - 0.5 : prevP1 + 0.5;

      var rawP1 = prevP1 + (1.0 - this.currentRatio) / WINDOW_SIZE;
      var wrapped1 = rawP1 < 0.0 || rawP1 >= 1.0;
      var p1 = rawP1 - Math.floor(rawP1);
      var p2 = p1 >= 0.5 ? p1 - 0.5 : p1 + 0.5;
      var wrapped2 = !wrapped1 && ((prevP1 < 0.5 && p1 >= 0.5) || (prevP1 >= 0.5 && p1 < 0.5));

      if (wrapped1) {
        // Tap 1 is at zero weight (sin(0)=0); snap baseOffset1 to match Tap 2's phase cleanly
        this.baseOffset1 = this._findAlignedOffset(p1 * WINDOW_SIZE, p2 * WINDOW_SIZE + this.baseOffset2);
      } else if (wrapped2 || Math.abs(prevP2 - p2) > 0.5) {
        // Tap 2 is at zero weight (cos(pi/2)=0); snap baseOffset2 to match Tap 1's phase cleanly
        this.baseOffset2 = this._findAlignedOffset(p2 * WINDOW_SIZE, p1 * WINDOW_SIZE + this.baseOffset1);
      }

      this.phasor = p1;

      var d1 = p1 * WINDOW_SIZE + this.baseOffset1;
      var d2 = p2 * WINDOW_SIZE + this.baseOffset2;

      var tap1L = this._readLinear(bufL, d1);
      var tap2L = this._readLinear(bufL, d2);
      var tap1R = this._readLinear(bufR, d1);
      var tap2R = this._readLinear(bufR, d2);

      // Exact unity-sum Hann crossfade: sin^2(pi*p1) + cos^2(pi*p1) === 1
      var sinVal = Math.sin(Math.PI * p1);
      var w1 = sinVal * sinVal;
      var w2 = 1.0 - w1;

      var yL = w1 * tap1L + w2 * tap2L;
      var yR = w1 * tap1R + w2 * tap2R;

      // Gentle soft-knee limiter guard
      if (yL > 0.98) {
        yL = 0.98 + Math.tanh((yL - 0.98) * 2.0) * 0.019;
      } else if (yL < -0.98) {
        yL = -0.98 + Math.tanh((yL + 0.98) * 2.0) * 0.019;
      }
      if (yR > 0.98) {
        yR = 0.98 + Math.tanh((yR - 0.98) * 2.0) * 0.019;
      } else if (yR < -0.98) {
        yR = -0.98 + Math.tanh((yR + 0.98) * 2.0) * 0.019;
      }

      outL[j] = yL;
      if (outR && outR !== outL) {
        outR[j] = yR;
      }

      this.writeIndex = (this.writeIndex + 1) & BUFFER_MASK;
    }
  };

  if (typeof module !== "undefined" && module.exports) {
    module.exports = { StereoPitchShifterDSP: StereoPitchShifterDSP };
  }

  // Browser / iOS WKWebView integration
  if (typeof window === "undefined" || typeof document === "undefined") {
    return;
  }

  if (window.MTKaraokePitch && window.MTKaraokePitch.__initialized) {
    return;
  }

  var state = {
    semitones: 0.0,
    tempo: 1.0,
    audioCtx: null,
    analyser: null,
    analyserData: null,
    dsp: null,
    hookedVideos: new WeakMap(),
    activeVideo: null,
    lastRms: 0.0,
    observerStarted: false,
    playPatched: false,
    statusTimer: null
  };

  function requestPlaybackAudioSession() {
    try {
      if (typeof navigator !== "undefined" && navigator.audioSession) {
        navigator.audioSession.type = "playback";
      }
    } catch (_) {}
  }

  function extractYouTubeVideoId(urlStr) {
    try {
      var u = new URL(urlStr || window.location.href);
      var v = u.searchParams.get("v");
      if (v) return v;
      var m = u.pathname.match(/^\/(?:shorts|embed|live)\/([A-Za-z0-9_-]{6,})/);
      if (m) return m[1];
    } catch (_) {}
    return "";
  }

  function cleanYouTubeTitle() {
    var title = "";
    try {
      var h1 = document.querySelector(
        "h2.slim-video-information-title, ytm-slim-video-information-renderer h2, #title h1 yt-formatted-string, ytd-watch-metadata h1"
      );
      if (h1 && h1.textContent) {
        title = h1.textContent.trim();
      }
      if (!title) {
        title = (document.title || "").replace(/\s*-\s*YouTube\s*$/i, "").trim();
      }
    } catch (_) {}
    return title;
  }

  function ensureAudioGraph() {
    requestPlaybackAudioSession();
    if (!state.audioCtx) {
      var Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) return null;
      state.audioCtx = new Ctx();
      state.dsp = new StereoPitchShifterDSP(state.audioCtx.sampleRate || 48000);
      state.dsp.setSemitones(state.semitones);
      state.analyser = state.audioCtx.createAnalyser();
      state.analyser.fftSize = 256;
      state.analyserData = new Float32Array(state.analyser.fftSize);
      state.analyser.connect(state.audioCtx.destination);
    }
    return state.audioCtx;
  }

  function resumeAudioContextSafe() {
    var ctx = ensureAudioGraph();
    if (ctx && ctx.state === "suspended") {
      ctx.resume().catch(function () {});
    }
  }

  function forceInlineAttributes(video) {
    if (!video || video.tagName !== "VIDEO") return;
    try {
      video.playsInline = true;
      if (!video.hasAttribute("playsinline")) {
        video.setAttribute("playsinline", "");
      }
      if (!video.hasAttribute("webkit-playsinline")) {
        video.setAttribute("webkit-playsinline", "");
      }
      video.preservesPitch = true;
      video.webkitPreservesPitch = true;
      if (Math.abs((video.playbackRate || 1.0) - state.tempo) > 0.01) {
        video.playbackRate = state.tempo;
      }
    } catch (_) {}
  }

  function hookVideoElement(video) {
    if (!video || video.tagName !== "VIDEO") return;
    forceInlineAttributes(video);
    state.activeVideo = video;

    if (state.hookedVideos.has(video)) {
      return;
    }

    var ctx = ensureAudioGraph();
    if (!ctx) return;

    try {
      var source = ctx.createMediaElementSource(video);
      var processor = ctx.createScriptProcessor(2048, 2, 2);

      processor.onaudioprocess = function (event) {
        var inputBuffer = event.inputBuffer;
        var outputBuffer = event.outputBuffer;
        var inL = inputBuffer.getChannelData(0);
        var inR = inputBuffer.numberOfChannels > 1 ? inputBuffer.getChannelData(1) : inL;
        var outL = outputBuffer.getChannelData(0);
        var outR = outputBuffer.numberOfChannels > 1 ? outputBuffer.getChannelData(1) : outL;

        if (state.dsp) {
          state.dsp.processBlock(inL, inR, outL, outR);
        } else {
          outL.set(inL);
          if (outR !== outL) outR.set(inR);
        }
      };

      source.connect(processor);
      processor.connect(state.analyser);

      state.hookedVideos.set(video, { source: source, processor: processor });

      video.addEventListener("play", resumeAudioContextSafe, { passive: true });
      video.addEventListener(
        "ratechange",
        function () {
          try {
            video.preservesPitch = true;
            video.webkitPreservesPitch = true;
          } catch (_) {}
        },
        { passive: true }
      );
    } catch (_) {
      // If browser blocks duplicate/restricted capture, mark without crashing player
    }
  }

  function scanAndHookAllVideos() {
    var videos = document.querySelectorAll("video");
    for (var i = 0; i < videos.length; i++) {
      hookVideoElement(videos[i]);
    }
  }

  function patchVideoPlay() {
    if (state.playPatched || !window.HTMLVideoElement) return;
    state.playPatched = true;
    try {
      var origPlay = window.HTMLVideoElement.prototype.play;
      window.HTMLVideoElement.prototype.play = function () {
        forceInlineAttributes(this);
        hookVideoElement(this);
        resumeAudioContextSafe();
        return origPlay.apply(this, arguments);
      };
    } catch (_) {}
  }

  function startObserver() {
    if (state.observerStarted) return;
    state.observerStarted = true;
    patchVideoPlay();

    var unlock = function () {
      resumeAudioContextSafe();
      scanAndHookAllVideos();
    };
    window.addEventListener("touchstart", unlock, { passive: true, capture: true });
    window.addEventListener("touchend", unlock, { passive: true, capture: true });
    window.addEventListener("click", unlock, { passive: true, capture: true });

    try {
      var obs = new MutationObserver(function () {
        scanAndHookAllVideos();
      });
      var target = document.documentElement || document.body;
      if (target) {
        obs.observe(target, { childList: true, subtree: true });
      }
    } catch (_) {}

    scanAndHookAllVideos();
  }

  function computeCurrentRms() {
    if (!state.analyser || !state.analyserData) return 0.0;
    try {
      state.analyser.getFloatTimeDomainData(state.analyserData);
      var sum = 0.0;
      for (var i = 0; i < state.analyserData.length; i++) {
        var s = state.analyserData[i];
        sum += s * s;
      }
      var rms = Math.sqrt(sum / state.analyserData.length);
      state.lastRms = rms;
      return rms;
    } catch (_) {
      return 0.0;
    }
  }

  function postStatusToSwift() {
    scanAndHookAllVideos();
    var videos = document.querySelectorAll("video");
    var active = state.activeVideo || (videos.length > 0 ? videos[0] : null);
    var hooked = !!(active && state.hookedVideos.has(active));
    var paused = active ? !!active.paused : true;
    var rms = paused ? 0.0 : computeCurrentRms();

    var payload = {
      type: "status",
      videoId: extractYouTubeVideoId(window.location.href),
      title: cleanYouTubeTitle(),
      url: window.location.href || "",
      rms: Number(rms.toFixed(4)),
      audioState: state.audioCtx ? state.audioCtx.state : "uninitialized",
      hooked: hooked,
      paused: paused
    };

    try {
      if (
        window.webkit &&
        window.webkit.messageHandlers &&
        window.webkit.messageHandlers.mtBridge
      ) {
        window.webkit.messageHandlers.mtBridge.postMessage(payload);
      }
    } catch (_) {}
  }

  window.MTKaraokePitch = {
    __initialized: true,
    StereoPitchShifterDSP: StereoPitchShifterDSP,
    setSemitones: function (semi) {
      var val = clamp(Number(semi) || 0.0, -12.0, 12.0);
      state.semitones = val;
      ensureAudioGraph();
      if (state.dsp) {
        state.dsp.setSemitones(val);
      }
      resumeAudioContextSafe();
      scanAndHookAllVideos();
      return val;
    },
    setTempo: function (rate) {
      var val = clamp(Number(rate) || 1.0, 0.5, 1.5);
      state.tempo = val;
      var videos = document.querySelectorAll("video");
      for (var i = 0; i < videos.length; i++) {
        try {
          videos[i].preservesPitch = true;
          videos[i].webkitPreservesPitch = true;
          videos[i].playbackRate = val;
        } catch (_) {}
      }
      return val;
    },
    unlockAudio: function () {
      resumeAudioContextSafe();
      scanAndHookAllVideos();
      return state.audioCtx ? state.audioCtx.state : "none";
    },
    getState: function () {
      return {
        semitones: state.semitones,
        tempo: state.tempo,
        audioState: state.audioCtx ? state.audioCtx.state : "uninitialized",
        videoId: extractYouTubeVideoId(window.location.href)
      };
    }
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", startObserver, { once: true });
  } else {
    startObserver();
  }
  patchVideoPlay();

  if (!state.statusTimer) {
    state.statusTimer = setInterval(postStatusToSwift, 400);
  }
})(typeof globalThis !== "undefined" ? globalThis : this);
