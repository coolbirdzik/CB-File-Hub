# Local subtitle scheduling and performance

The desktop pipeline uses a persistent C++ FFmpeg/whisper.cpp worker and a
separate llama-server for translation. GGUF speech uses an additional local
server per worker and passes VAD-selected PCM through Dart. The implementation and UI are described in
[local AI subtitles](../features/12-local-ai-subtitles.md).

## Scheduling

- On Windows, queue workers reading a local fixed disk that reports a seek
  penalty take turns per physical disk, across separate worker processes. A
  turn reads one long run of the file into memory (`DiskWindow`, up to 32 MB or
  500 ms) and ends before any decoding, so the next video can use the disk
  while this one decodes several chunks. Runs start at 1 MB and double while
  the demuxer keeps reading within 1 MB of the previous run; wider gaps, as in
  very high bitrates, keep them short. An input that playback opened first
  has no window, and its turn still covers decoding one chunk.
  A worker gives up waiting after ten seconds and proceeds independently.
  Playback, SSDs, remote inputs and unknown devices retain independent reads.
  The queue's Audio meter includes time spent waiting for a turn.

- Recognize chunks with 800 ms overlap. Interactive sessions prepare at most
  one additional request while translation finishes; batch sessions keep up to
  three recognized chunks ahead. For GGUF speech, the native decoder prepares
  one more chunk while the server recognizes the previous one. GPU jobs submit
  pairs of VAD slices, retaining separate timestamps and restoring media order
  even if the second response arrives first. The pinned server forces Cohere
  encoder-decoder models to a single slot, so this overlaps request preparation
  and upload with inference. Each video keeps an independent decoder and ASR
  process. A worker serializes recognition and any backend recovery before
  consuming the next chunk. Results are committed in media order. Restart, seek or
  cache invalidation discards stale look-ahead. Whisper encodes a fixed
  30 s window, so batch jobs use 29.2 s chunks; a watched video uses 8 s
  chunks until 20 s are ready ahead of the playhead, then 29.2 s. A
  prefetched request keeps its length even if the playhead moved. A short
  chunk measured slower than 0.6× real time switches the session to long
  chunks until restart, since the runway could never grow. Previews
  and Nemotron keep 8 s. The seek heuristic scales the measured recognition
  time per media millisecond by the in-flight chunk's length. Generation is
  continuous from the playhead to the end of the media, paused or not, so
  playback normally runs over finished subtitles. Falling more than eight
  seconds behind moves the cursor to the playhead without reloading anything.
  Work stops when the player is disposed. Helpers stay below normal priority,
  but the CPU/GPU remains busy while paused until the media is finished. The
  file browser preview keeps a fixed 30 s runway instead.
- Publish translated tokens provisionally, then complete each cue. Commit
  recognition and translation together to SQLite only when the chunk succeeds;
  unfinished text cannot become persistent cache data.
- Seeks keep both models, cues and processed ranges. Debounce scrubbing for
  200 ms; abandon the chunk in progress (cancel its translation stream, drop
  unsaved cues) and kill the whisper worker only when timing is unknown or
  the expected remaining recognition exceeds the measured worker load time.
  Settings changes still restart the session.
  Display-only settings reuse model state.
- Prepare speech and translation models concurrently, also in Auto mode. Auto detection uses supported track metadata or a longer
  language-only context; two confident contiguous detections permit reuse
  for `language_reuse_ms` (≥ 30 s or two chunks when watching, 10 min in batch).
  Each detection is an extra encoder pass (1.7–7 s for Small on CPU).
- The worker discards non-audio streams and continues a sequential request
  from the previous request's PCM instead of seeking. Whisper defaults to Silero
  VAD to skip recognition on non-speech chunks and align cues across pauses.
  Silero runs on CPU even with GPU recognition, so speech detection can
  take longer than recognition on a fast GPU. FireRedVAD on desktop and TEN
  VAD on Windows x64 run a Whisper pass per speech group. Batch pools keep detectors
  separate to avoid reusing Silero's timestamp map. Batch chunks translate their cues
  concurrently over the shared server's slots. When a single video uses the
  translation model, spare slots can translate the next contiguous, recognized
  chunk while the current one finishes. This uses the same ASR worker and MT
  server. A second lease on that model stops further lookahead. The consumer
  checks the model path, target language, text and trimmed cue boundaries before
  reusing the result. Each queue session also shares up to 256 recent translation
  requests keyed by model path, target language and exact source text.
  Repeated cues retain individual timestamps. Failed requests are evicted,
  and restarting the session clears the in-memory entries. Playback keeps
  its normal streaming behavior. Only successful chunks commit in timeline order. Batch
  speech workers are pooled between videos.
- FireRedVAD uses the upstream audio frontend and a native CPU implementation
  of its non-streaming DFSMN, with AVX2/FMA loops selected at run time on x64
  and portable loops elsewhere. CMake verifies the upstream source, checkpoint
  and normalization data by SHA-256. Python 3 is needed at build time to
  pack the FP32 tensors into the worker. Inference needs neither Python nor
  a separate model download. Distribute `LICENSE-FireRedVAD` with the worker.
  See the [subtitle guide](../features/12-local-ai-subtitles.md) for thresholds,
  benchmark sources and the difference between detection and cue timing.
- Windows uses Vulkan by default and retries a failed GPU worker on CPU.
  Base/Small prepare a temporary CPU context before asynchronous GPU warm-up.
  The first ready CPU/GPU result wins; an outstanding CPU loser is cancelled
  and cannot delay publication or mutate the selected language state. At most
  one CPU job survives a handoff. Large models avoid this extra model allocation.
- A translation server that reports Vulkan `ErrorDeviceLost` during generation
  is no longer usable. Subtitle runtimes replace it once on CPU (also when
  several batch requests fail together). A request that emitted no tokens
  retries once; a partially streamed response fails as a transient runtime
  error so the unfinished chunk is retried from the last committed cache range,
  never by appending a duplicate partial translation. The CB Agent's default
  no-CPU-fallback policy is unchanged.
- Subtitle processes run below normal priority, with at most six CPU inference
  threads. Translation uses one parallel slot, batch/ubatch 128 and no idle
  prompt-cache RAM allocation. CB Agent's defaults remain independent.
- Load cached cues before loading any model. Subtitle refreshes are coalesced;
  partial text updates have a 100 ms cadence and timeline progress a one-second
  cadence when the visible text has not changed.
- The native worker and its static Whisper/GGML dependencies use optimized
  release compiler flags even in Flutter Debug builds (with debug symbols).
  This is directory-local: it does not change the Flutter runner's flags.
- The queue resource strip reports mean audio decode, ASR (including language
  detection), translation and SQLite commit latency across the most recent
  16 committed chunks of each active job. The tooltip also reports each
  stage's media-time/wall-time rate. Skipped or unavailable stages are not
  zero-time samples; overlapping stages must not be added together or
  interpreted as the combined queue throughput. Translation includes waiting
  for the shared server's slots.
- Batch translation slots are independent of ASR job concurrency. The default
  remains four; override with `--dart-define=CB_SUBTITLE_TRANSLATION_SLOTS=6`
  (valid range 1–8) for controlled component experiments.

## Repeatable checks

Windows builds download pinned Vulkan tools with `scripts/fetch_subtitle_vulkan.py`
and verify both archive SHA-256 hashes before extraction. The tools stay in the
ignored `cb_file_manager/windows/subtitle-vulkan/` directory so `flutter clean`
does not discard them. Windows CI jobs cache the extracted tools, without the
large SDK installer. The download URLs use [LunarG's documented](https://vulkan.lunarg.com/content/view/latest-sdk-version-api) `?Human=true`
parameter for shared-IP download limits, with bounded retries for transient
HTTP/network failures. The SDK installer is never executed.

Run all Flutter commands in `cb_file_manager/`. These are opt-in component
benchmarks; they do not launch or control the application and are not E2E runners.

`native/subtitles/bench_worker.py` measures persistent native-worker load,
decode, language detection and recognition timings. Give it local `--worker`,
`--model`, `--source`, `--output`, optionally `--gpu`, `--language ja` or `auto`,
and `--start-ms`. Output contains timing/count metadata, never transcript text.

`tool/bench_subtitles_test.dart` runs the production subtitle session, native
worker and translation runtime against a synthetic media clock at 1x, real
models and a temporary SQLite cache. Run with `flutter test --no-pub` and these
`--dart-define` values:

```text
CB_SUBTITLE_BENCH_SOURCE=<local video>
CB_SUBTITLE_BENCH_SPEECH=<ggml-small.bin>
CB_SUBTITLE_BENCH_TRANSLATION=<Hy-MT2-1.8B-Q4_K_M.gguf>
CB_SUBTITLE_BENCH_WORKER=<cb-subtitle-worker.exe>
CB_SUBTITLE_BENCH_LLAMA=<llama-server.exe>
CB_SUBTITLE_BENCH_OUTPUT=build/subtitle-performance-session.json
```

The test requires visible translated text, keeps loaded models on an idle
uncached seek, then closes both runtimes and verifies cached reopen without
starting a new model. Its 16 ms event-loop probe measures service-isolate
scheduling; it is not a Flutter frame-time measurement.

`native/subtitles/bench_video_contention.py` compares hardware decoding to a
null sink before and during continuous recognition. It currently selects an
NVIDIA D3D11VA decoder on Windows. This is decoder throughput, not application
FPS, and warm filesystem/driver caches can affect the comparison.

Native regression coverage includes Japanese explicit/Auto recognition,
timestamp boundaries, silence, language-memory invalidation and a controlled
CPU-to-GPU startup handoff. The controlled delay requires a helper built with
`CB_SUBTITLE_TEST_HOOKS=ON`; production builds leave it OFF.

## Windows measurement, 2026-11-07

Host: Core i5-14600K, RTX 5070 Ti, 64 GB RAM. Input: local Japanese H.264
3840×2160 video at 29.97 fps, AAC stereo. Models: Whisper Small and
Hy-MT2 1.8B Q4_K_M, bundled production Release helpers. Tests use portions of
the source, not an exhaustive run of the entire video. Driver/filesystem caches
were warm; these numbers are not cold-start guarantees or cross-device targets.

| Component measurement | Result |
| --- | --- |
| Auto ASR, eight successive 8 s increments plus overlap | 124.43 ms median; 341.47 ms maximum |
| ASR aggregate real-time factor, excluding model load | 0.0212 |
| ASR model initialization | 1,030 ms |
| Auto detection on those eight requests | Japanese on every request |
| Japanese → Vietnamese first visible subtitle | 3,002 ms |
| Idle uncached seek, first visible translated subtitle (previous bounded scheduler) | 559 ms |
| Cached reopen, first visible subtitle | 102 ms; cue data restored in 11 ms |
| Processing runway after five seconds at playback 1x (previous bounded scheduler) | 11.85–19.65 s; no lagging samples in the 15 s run |
| Service event-loop 16 ms probe | 0.976 ms p95 lateness; 51.072 ms maximum |

The service test retained one speech and one translation runtime across the
uncached seek, then stopped both and reopened from SQLite without another
model. Reports are in ignored `cb_file_manager/build/` files
`subtitle-performance-native-final.json` and
`subtitle-performance-session-final.json`.

An earlier decoder contention test reached 412.64 fps alone and 473.63 fps
during continuous GPU ASR. Both exceed the input frame rate by a wide margin;
cache/order effects prevent treating the difference as an improvement due to
ASR. This does not measure presentation, audio/video sync or Flutter rendering.

Validation: 194 related Dart tests passed (eight existing opt-in tests skipped),
nine GPU native tests passed, and eight CPU native tests passed (the GPU-only
handoff test skipped). Full Flutter analysis and the shared format check passed.
The full Windows Release build succeeded with Vulkan ON and test hooks OFF.

## Windows measurement, 2026-11-30 (chunk length, demux, VAD)

Same host. Input: a generated 132 s H.264 3840×2160 30 Mb/s video (MP4 and
MKV remux) whose AAC track loops the whisper.cpp `jfk.wav` sample, so speech
is continuous and VAD has nothing to skip. `bench_worker.py` with the previous
Release helper (8 s chunks) against the new one (29.2 s chunks, VAD weights
passed; the helper uses VAD only on CPU). One run per row unless noted;
CPU rows vary by roughly ±20 % between runs on this machine.

| Model, backend, language | Before: RTF | After: RTF |
| --- | --- | --- |
| Turbo Q5_0, Vulkan, en (2 runs) | 0.0234 / 0.0231 | 0.0118 / 0.0117 |
| Small, Vulkan, Auto, MKV | 0.0357 | 0.0151 |
| Turbo Q5_0, CPU, en | 1.82 (slower than real time) | 0.50 |
| Small, CPU, Auto | 0.424 (detection 11.2 s) | 0.192 (detection 5.1 s) |
| Small, CPU, en | 0.316 | 0.162 |

Audio decode for 16 sequential 8 s requests on the same video, Turbo on
Vulkan: MP4 997 → 118 ms, MKV 2,682 → 323 ms (discarded video stream and
continued reads; 15 of 16 requests resumed without a seek). Decode is now
about 5 % of a GPU chunk, so no separate decode-ahead thread was added.

Silero VAD costs about 0.4 s per 30 s chunk on the CPU. With VAD, Turbo on
Vulkan measured RTF 0.0241 instead of about 0.012, which is why accelerated
workers skip it by default. Recognition quality (WER) was not measured by
these benchmarks; long chunks give Whisper more context, but cue timing and
line splitting should be spot-checked on real content.

## Translation-slot measurement, 2026-12-01

RTX 5070 Ti, Hy-MT2 1.8B Q4_K_M, 48 synthetic Japanese-to-Vietnamese cue
requests per trial; warmed slots, identical prompt and generation parameters.
The user's subtitle queue was active, so contention was uncontrolled and these
are not isolated maximum-throughput measurements.

| Slots | Cues/s | Output tokens/s |
| --- | ---: | ---: |
| 4 (first trial) | 4.25 | 180.53 |
| 6 | 3.59 | 151.89 |
| 8 | 3.25 | 138.52 |
| 4 (second trial) | 3.77 | 159.90 |

All 48 requests produced nonempty output in each trial. In this workload four
slots were faster than six or eight; do not increase the default merely because
more VRAM appears available. End-to-end batch throughput also depends on the
ASR worker, media I/O and speech density.

## GGUF speech server prompt cache, 2026-12-28

`llama-server` keeps finished prompts in an 8 GB RAM cache by default. Every
speech clip is different, so none is reused, but each request searches the
whole list and, at `--verbosity 4`, logs it. Queue workers are pooled between
videos, so the list grew for as long as the queue ran. The app read those logs
on its UI isolate, and a full stderr pipe blocks the server.

Observed on an installed 1.1.40 queue after 3 h 45 min (Cohere Nano, Vulkan,
four videos): about 88,000 stderr writes/s and 3.3 MB/s per speech server, one
CPU core used by the UI thread, and 15-17x real time for all four videos.

`GgufSpeechServer` now passes `--cache-ram 0` and discards request logs without
decoding them. Level 4 stays because level 3 omits the layer count and encoder
device that the placement report reads.

Same 0.3 s clips sent alternately to two CPU servers, log read at full speed:

| Requests handled | Default cache: median, log per request | `--cache-ram 0` |
| ---: | --- | --- |
| 100 | 52 ms, 15.9 KB | 53 ms, 2.7 KB |
| 1,000 | 63 ms, 245.4 KB | 59 ms, 2.7 KB |
| 1,900 | 75 ms, 474.7 KB | 57 ms, 2.7 KB |

One Vulkan server driven through `GgufSpeechServer` with 540 six-second clips
stayed at 50-67 ms per clip, 107x real time. This excludes media decoding,
voice detection and translation, and is not a full queue measurement.

Other stages on the same host: FireRedVAD took a median 61 ms per 8.8 s chunk.
Hy-MT3 1.8B Q4_K_M translated 20.5 cues/s with four slots, 14.4 with six and
13.0 with eight, while another application was using the GPU. Four slots remain
the default.

## Disk reads and FireRedVAD, 2026-12-28

With four 1080p videos (about 6 Mb/s) queued from one HDD and little other GPU
load, the queue ran at 60-140x real time in total while
the GPU was 20-55 % busy and 1.5 of the four translation slots were in use on
average. When another program slowed the disk to 8 MB/s, the queue fell to
20-48x within seconds. Four workers doing only decoding and voice detection
reached about the same speed, so the queue was waiting for them: each turn
fetched 8 s of media in 32 KB reads and kept the disk while decoding it.

Same videos folder on an otherwise idle HDD, cold files, four workers,
`speech_audio` with FireRedVAD, 14 s per run, old and new helper alternating:

| Helper | Total speed | Median decode per chunk | Voice detection per chunk |
| --- | ---: | ---: | ---: |
| Before | 97x, 125x | 178 ms, 162 ms | 105 ms, 68 ms |
| Long reads and AVX2 | 145x, 195x | 14 ms, 7 ms | 56 ms, 24 ms |

That disk reads 130-155 MB/s sequentially, and these files need about
0.8 MB per media second, so one HDD supports roughly 160-190x however fast the
GPU is. Videos on different disks do not share that limit. 150 chunks from
six videos produced identical voice segments and PCM with both helpers. These
runs exclude recognition and translation; the full queue was not measured with
the new helper.

Speech servers use about three CPU cores each while transcribing. `--poll 0`
changed neither latency (62 vs 63 ms per 5 s clip) nor CPU time, and
`--threads 1` took 287 ms, so the arguments stay as they are.

The same processes also ran at only 24-36x for their first 20 minutes, then
rose above 100x without an app change. An unidentified process using about
20 % of the GPU ended around that time; the cause was not established.

## Limits

Startup varies with driver shader caches, disk caches, other workloads, model
size and hardware. The CPU bridge reduces cold-GPU stalls but does not promise
zero startup delay. Processing seekable VOD ahead of playback differs from
streaming microphone ASR; non-seekable live sources remain unsupported.

Windows component measurements and release builds do not establish whole-app
rendering smoothness or macOS/Linux performance. A visual player smoke test and
project E2E require their own validation; no project E2E was run for this change.
