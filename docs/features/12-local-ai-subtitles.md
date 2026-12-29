# Local AI subtitles and shared models

## Use

Open **Settings → AI models · CB Agent & subtitles**, or **video player → ⋮ →
Subtitles**. Enable local AI subtitles, choose a speech model, and download its
weights. Download the translation model too when the audio and output languages
differ. Choose the audio language manually or leave it on Auto detect.

The panel has three groups: **Models** (speech and translation, each with
recommendation, speed tier, size, license, install state and an install button),
**Languages** (audio and subtitle language side by side when the panel is at
least 560 px wide, stacked in the 520 px player dialog; bilingual switch) and
the subtitle cache. Each model dropdown lists sizes and marks installed models.

Find **Speech detection (VAD)** below the speech model in Settings or the
player. Detectors are ranked by descending F1 among those available on this
platform. On Windows, macOS and Linux, try **FireRedVAD** when captions appear
before speech across long pauses. **Silero VAD** remains the default. Windows
x64 also offers **TEN VAD**. A detector can miss short or quiet replies.
Switching detectors restarts recognition and
uses a separate cache. To replace a previous SRT, regenerate the subtitles.
New queue rules inherit this setting. Change it per rule under **Advanced
settings**. Rules saved without a detector use Silero. Nemotron uses its own
word timing. Its disabled VAD field explains how to change detectors.
Selecting Whisper again restores the previous detector.

The menu shows [FireRedTeam's FLEURS-VAD-102 results](https://github.com/FireRedTeam/FireRedVAD)
across 102 languages. Higher F1 and lower false alarm and miss rates are better.
These scores measure speech detection. Subtitle timing also depends on the
recognizer, the recording and the app's grouping thresholds.

| Detector | F1 | False alarm | Miss |
| --- | ---: | ---: | ---: |
| FireRedVAD | 97.57% | 2.69% | 3.62% |
| Silero | 95.95% | 9.41% | 3.95% |
| TEN | 95.19% | 15.47% | 2.95% |

Language names use English and sort A–Z in both selectors. Audio offers the full
Whisper language list: 99 for Tiny/Base/Small and 100 for the Large v3 family,
which adds Cantonese. Single-language models hide Auto detect and select
Japanese for Kotoba, Vietnamese for PhoWhisper and English for Distil-Whisper.
Translation targets use a separate list. Auto detect and Follow app language remain
at the top.

Japanese (`ja`) is available with Kotoba, multilingual Whisper, Cohere, Qwen3-ASR and Nemotron and as
a subtitle target. Use the search icon beside either language selector and type
`Japanese` or `ja`. For Japanese audio with Vietnamese subtitles, choose
**Audio language → Japanese** and **Subtitle language → Vietnamese**; both speech
and translation models must be installed. Keeping Japanese subtitles only needs
the speech model. Model descriptions state their audio language count; every
multilingual Whisper includes Japanese.

Audio track and embedded subtitle choices also use English language names,
including ISO 639-2 metadata such as `jpn` → Japanese. Unknown metadata (`und`)
is shown as **Unknown language**, rather than a raw code or untranslated title.
Track choices sort by their English labels while retaining their original stream
IDs. The subtitle HUD shows the recognized audio/output language pair in English.

Auto recognition decodes up to 30 seconds of context for language identification
while emitting only the requested chunk. This improves Japanese
detection when short windows contain too little speech; music and silent intros
can still be ambiguous. Choose **Japanese** explicitly when the audio language
is known. Silence detection only measures the requested chunk, so later speech
does not create subtitles in an earlier silent interval.

The subtitle target defaults to **Follow app language**. An explicit target
persists independently; bilingual display optionally retains the recognized text.
These defaults and the full catalog apply to Windows, macOS and Linux.

## Mobile local videos

Open **Settings → Local AI subtitles** or the subtitles button beside the
mobile seek bar. Download Whisper Tiny (about 74 MiB), Base or Small, then
enable subtitles. Tiny and the original spoken language are the defaults.
Choose an explicit audio language when auto-detection struggles with short
clips. English uses Whisper's built-in speech translation. Selecting Original
or English preserves the preferred translator for the next language change.

Android shows **Subtitle translation** underneath the speech model, even
when translation is off. It shares the desktop GGUF catalog, download queue
and installed-model controls. Large models can exceed phone memory. Existing
Hy-MT2 installations keep their selection. New Android installs default to
[Google ML Kit](https://developers.google.com/ml-kit/language/translation/android)
with separately managed offline packs (about 30 MB per non-English language).
For English to Vietnamese choose **Subtitle language → Vietnamese**, then
download Vietnamese. Use **+** to preinstall other languages. If Auto detects
an additional non-English language, download its pack too. For batches with
known source languages, select them before starting. Unsupported language
pairs require a different model. No packs are downloaded automatically.
Translated captions can also show the original. The [Google Translate](https://cloud.google.com/translate/attribution)
badge appears under the selected translation engine, not over the video.
Inference runs on the phone without sending audio or text to a cloud service.

Android uses MediaExtractor and MediaCodec for files and content URIs. iOS
uses AVAssetReader for local files. The selected audio track must be supported
by the system decoder. The native channel processes up to 30 seconds of mono
16 kHz audio per request, independently of playback. A seek or closing the
player can interrupt inference. Network streams and the Quest build are excluded.

For regular files, completed chunks are cached by file identity and settings.
Android provider URIs can be transcribed and manually exported in the current
session but have no stable file fingerprint or writable sibling folder.
Use **Export SRT** to choose a destination. Automatic exports need write
access to the video's folder. For multiple local videos select them in the
browser, open **Local AI subtitles**, choose app storage or a Subs folder and
press Start. Keep the sheet open. Closing it stops the foreground batch.
Files run one at a time and existing SRTs are skipped in Subs mode.
The desktop queue, automatic rules and desktop VAD options remain separate.

The common manager covers background downloads, byte progress, cancellation,
retry, installed files, removal and moving the storage folder. Its catalog can
be filtered by CB Agent, speech recognition and subtitle translation. Subtitle
weights never become CB Agent's selected chat model. Existing installed-model
metadata without a purpose field remains a chat model.

Subtitle catalog (`lib/services/local_ai/subtitle_model_catalog.dart`; all free
for commercial use, pinned by SHA-256 and size):

| Task | Model | Download | License | Tier |
| --- | --- | --- | --- | --- |
| Speech | Whisper Tiny | 78 MB | MIT | Fast |
| Speech | Whisper Base | 148 MB | MIT | Fast |
| Speech | Whisper Small | 488 MB | MIT | Balanced |
| Speech | Whisper Large v3 Turbo Q5_0 (default, recommended) | 574 MB | MIT | Balanced |
| Speech | Whisper Large v3 Turbo | 1.62 GB | MIT | Most accurate |
| Speech | Whisper Large v3 Q5_0 | 1.08 GB | MIT | Most accurate |
| Speech | Kotoba Whisper v2.0 Q5_0 (Japanese only) | 538 MB | Apache 2.0 | Balanced |
| Speech | PhoWhisper Small Q5_1 (Vietnamese only) | 190 MB | BSD-3-Clause | Balanced |
| Speech | PhoWhisper Medium Q5_0 (Vietnamese only) | 539 MB | BSD-3-Clause | Balanced |
| Speech | Distil-Whisper Large v3.5 Q5_0 (English only) | 538 MB | MIT | Balanced |
| Speech | NVIDIA Nemotron 3.5 ASR 0.6B Q8_0 (Windows) | 742 MB | OpenMDW-1.1 | Balanced |
| Speech | Cohere Transcribe 2 Nano Q8_0 | 473 MB | Apache 2.0 | Most accurate |
| Speech | Cohere Transcribe 2 2B Q8_0 | 2.27 GB | Apache 2.0 | Most accurate |
| Speech | Qwen3-ASR 0.6B Q8_0 | 1.02 GB | Apache 2.0 | Balanced |
| Speech | Qwen3-ASR 1.7B Q8_0 | 2.52 GB | Apache 2.0 | Balanced |
| Translation | Hy-MT2 1.8B Q4_K_M | 1.13 GB | Apache 2.0 | Fast |
| Translation | Hy-MT2 1.8B Q8_0 | 1.91 GB | Apache 2.0 | Balanced |
| Translation | Hy-MT2 7B Q4_K_M | 4.62 GB | Apache 2.0 | Most accurate |
| Translation | Hy-MT3 1.8B Q4_K_M (default, recommended) | 1.35 GB | Apache 2.0 | Fast |
| Translation | Hy-MT3 7B Q4_K_M | 5.15 GB | Apache 2.0 | Most accurate |
| Translation | Index-Translate 2B IQ4_XS | 1.23 GB | Apache 2.0 | Fast |
| Translation | Index-Translate 2B Q4_K_M | 1.31 GB | Apache 2.0 | Fast |
| Translation | Index-Translate 9B Q4_K_M | 5.78 GB | Apache 2.0 | Most accurate |

Whisper Small was the speech default before Turbo Q5_0. Installing a model
never saves a choice, so a user who installed Small without picking a model is
pinned to Small on first load (`SubtitlePreferences.keepLegacySpeechDefault`)
rather than switched to an uninstalled default.

Sizes refer to downloads. RAM and the 1–5 speed and quality ratings are
estimates for comparing models within a task. Benchmarks refer to the original
models. Quantization, language pairs and noisy recordings can affect results.
Compare scores only on the same dataset and metric.

- [Kotoba](https://huggingface.co/kotoba-tech/kotoba-whisper-v2.0) reports
  11.6% Japanese character error on ReazonSpeech. For Japanese → Vietnamese
  start with Kotoba Q5 and either Index-Translate 2B or Hy-MT3 1.8B.
- [VinAI](https://github.com/VinAIResearch/PhoWhisper) reports Vietnamese
  word error rates of 6.33% (Small) and 4.97% (Medium) on VIVOS.
  [Distil-Whisper](https://huggingface.co/distil-whisper/distil-large-v3.5)
  reports 7.08% for short English clips and 11.39% for long recordings.
  The GGML conversions come from [ben7697](https://huggingface.co/ben7697/phowhisper-ggml)
  and [Pomni](https://huggingface.co/Pomni/distil-large-v3.5-ggml-allquants).
- [Index-Translate](https://huggingface.co/IndexTeam/Index-Translate-2B)
  reports subtitle COMET-22 on MuST-Cinema. [Hy-MT3](https://arxiv.org/pdf/2611.27673)
  reports TransRubric for general translation. Higher is better for both.
  Keep stable catalog IDs ending in a segment starting with `hy-mt` or
  `index-translate` to select deterministic decoding.

### Model rankings and speech runtime

Open **Model rankings** next to the speech settings, under
**Advanced settings** in a queue rule, or from the subtitle model installer.
Speech and translation have separate lists of models available on this device.
The picker, installer and lists show one position per model within each task.
Estimated quality comes first. Within a quality tier the speech list shows
models with a published 14-language FLEURS mean first, in ascending error
order. Speed and then smaller downloads break remaining ties.
The error percentages describe original models and can differ after
quantization. Only compare errors using the same dataset, language and metric.
Japanese JSUT Basic 5000 results come from [Kotoba](https://huggingface.co/kotoba-tech/kotoba-whisper-v2.0),
Vietnamese VIVOS results from [VinAI](https://github.com/VinAIResearch/PhoWhisper)
and short English OOD results from [Distil-Whisper](https://huggingface.co/distil-whisper/distil-large-v3.5).
The FLEURS tab compares six original models from [Cohere's evaluation](https://huggingface.co/CohereLabs/cohere-transcribe-2.0).
Choose the 14-language mean, Japanese character error rate (CER) or Vietnamese
word error rate (WER). Ranks start at the lowest error in the selected column.
Whisper Large v3 and Nemotron 3.5 Transcribe 30B are reference rows only.
The published scores can differ from the quantized builds.

Installing [Cohere Nano](https://huggingface.co/ggml-org/cohere-transcribe-2.0-nano-GGUF),
[Cohere 2B](https://huggingface.co/ggml-org/cohere-transcribe-2.0-GGUF),
[Qwen3-ASR 0.6B](https://huggingface.co/ggml-org/Qwen3-ASR-0.6B-GGUF) or
[Qwen3-ASR 1.7B](https://huggingface.co/ggml-org/Qwen3-ASR-1.7B-GGUF)
fetches the matching Q8 decoder and audio encoder. The table includes both files.
The first install also downloads a shared [llama.cpp b13718 runtime](https://github.com/ggml-org/llama.cpp/releases/tag/b13718)
(up to 32 MB) for Windows or Linux x64/arm64, or macOS arm64. Windows x64
uses a separate Vulkan build for GGUF speech. Existing CPU installations
remain available during the upgrade. If GPU startup or recognition fails,
the worker retries on CPU with the same audio and cue boundaries. Watched
videos use normal process priority on Windows. Previews and batch jobs
retain their lower priority. The app checks
the archive's size and SHA-256 before extracting to the versioned
`speech-runtime` directory in app support. The chat runtime stays separate.
The native worker decodes media and sends only VAD-selected audio to a local
server running offline. Each subtitle uses the start and end of its speech
group. These models do not return word timestamps through this API.
For batch GGUF speech on Windows x64, an optional CUDA 13.5 runtime is
available for compatible NVIDIA systems. Run
`pwsh -File scripts/install_subtitle_cuda.ps1` from the repository root
to install it for the current user. The script verifies two pinned archives
(about 656 MB total) and checks for CUDA0 before publishing the runtime.
New queue workers try CUDA first when installed, then Vulkan, then CPU.
To switch back, close the app and rename the
`b13718-windows_x64-cuda13` folder under
`%APPDATA%\com.cb\CB File Hub\speech-runtime`. Playback and translation
keep their existing runtimes. Compare throughput at the same queue parallelism
before choosing a backend.

Speech output streams to the app. For the 8 s chunks plus overlap, the
server stops at 192 generated tokens. If a short pattern repeats excessively,
the app stops reading early and translates only the preceding text. Existing
oversized looping captions are hidden on read without resetting saved coverage.

The Windows native integration also supports Nemotron 3.5 through the pinned
NeMo-Speech.cpp SDK. It requests GPU acceleration by default in its own
subprocess and DLL directory. A cold Vulkan start can take time to compile
shaders. A failed GPU startup or inference can retry on CPU. Its language
picker exposes only transcription-ready and broad-coverage languages. Auto
may lack a language tag; Kana/Hangul provide a fallback, otherwise Auto remains
unknown rather than inventing a language. NVIDIA's [model card](https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b)
reports FLEURS JA CER 11.48%, VI WER 11.18%, EN WER 7.91% (explicit language,
1.12 s context; lower is better), and 240–2,400 real-time concurrent streams on
one H100 depending on chunk size. These are publisher results, not Q8 accuracy
or desktop throughput measurements.

Each active download shows the recent transfer rate over a rolling two-second
window. The rate drops to zero during a stall and resets on retry.
Downloaded subtitle artifacts are checked against publisher LFS SHA-256 values
and expected lengths before installation. Model downloads use a per-artifact OS
lock; registry updates merge changed IDs under a common OS lock. Another desktop
process cannot overwrite a concurrent installation's registry entry. Main/video
windows refresh stored model and subtitle preferences periodically. A failed
file deletion retains its metadata and presents an error, allowing a retry.

## Runtime

`native/subtitles/worker.cpp` is a persistent JSON-lines process. FFmpeg demuxes
the resolved local, UNC or HTTP/proxy source and selected audio stream. It
resamples to 16 kHz mono, keeps original media timestamps and runs whisper.cpp.
Mute, player volume and playback rate do not change recognition input.
Every other stream is discarded (`AVDISCARD_ALL`), so demuxers skip video
payload; MP4 never reads it. A request that starts inside the previous
request's decoded audio (the usual 800 ms overlap) continues the same decoder
from the retained PCM instead of seeking back; any other position seeks.
Damaged audio packets (for example a torrent piece that never downloaded) are
skipped the way a player skips them: the gap is silence on the original
timeline. A packet whose bogus in-band config switches the decoder to a layout
no resampler accepts (e.g. 28 channels) reopens the decoder from the container's
parameters. A job fails with "Cannot read the audio" only when, after about
20–30 s of audio has been read from the file, at least half of all packets read
so far are damaged. A short chunk where the damage happens to cluster does not
fail on its own.
By default Whisper workers use the bundled Silero detector on CPU and GPU.
Chunks without detected speech skip recognition. Whisper joins speech for
decoding, so a single cue can map back across a long silence. Within each
cue the worker groups speech separated by pauses of up to 1.5 s and keeps
the group with the most detected speech. The cue stays within its original
bounds and disappears if there is no overlap. Older Whisper cache entries
are skipped for both Auto and explicit languages. Existing SRT files retain
their timestamps until regenerated. Missing or unreadable weights or a
worker request with `vad: false` disable Silero detection and alignment.

With `vad_engine: fireRed`, the worker uses embedded FireRedVAD weights
independently of Silero. It smooths five 10 ms frames, uses a 0.4 threshold
and discards speech under 200 ms. It groups speech across gaps up to 1.5 s,
adds up to 320 ms of decoding context and clips timestamps to each group.

With `vad_engine: ten`, TEN VAD analyzes 16 ms frames at a 0.75 threshold.
It ignores bursts with less than 96 ms of detected speech and requires
320 ms of voiced audio per group. Gaps above 1.8 s separate groups. Whisper
decodes each group independently, with up to 320 ms of context on each side.
The worker clips the timestamps to the detected group boundaries. Long
pauses can therefore cost extra encoder passes, particularly on CPU.

`LocalSubtitleSession` schedules chunks with an 800 ms context overlap. Whisper
always encodes a 30 s window, so short chunks waste most of it: batch jobs use
29.2 s chunks (29.2 s + 800 ms fills the window; the worker clamps requests to
30 s), and a watched video starts with 8 s chunks for quick first subtitles,
then switches to 29.2 s once 20 s are ready ahead of the playhead. Seeking to
unprocessed media starts with short chunks again. When a short chunk takes
more than 0.6× its media time (e.g. Large v3 Turbo on a CPU), short chunks
could never build that runway, so the session uses long chunks until the next
restart. The file browser preview and
Nemotron (one segment per request, linear cost) keep 8 s chunks. Segments
longer than 7 s with more than 32 visible characters are split into cues at
sentence ends (or clause marks), timed by character share. Generation runs continuously from the playhead to the end of the media,
also while playback is paused; it stops only when subtitles are disabled or the
player closes (leaving the video, closing its tab or window disposes the
session and kills the whisper worker and llama-server). The file browser's
preview pane is the exception: it stays within 30 s of the playhead, so merely
selecting a video does not process the whole file. Regions before the playhead
that were skipped by a seek are not back-filled. Repeated overlap text
is trimmed while retaining the next cue's new portion. Small cue messages cross
into Dart; PCM and inference remain in C++. Pause/rate changes display cues
against media time; source/track/settings changes cancel stale work.
With a cache the player keeps cues from 60 s behind to 120 s ahead of the
playhead in memory and reads the rest back from SQLite. Without one (no source
fingerprint, or a failed cache) every generated cue stays in memory, a few MB
for a feature film, because processed ranges are never regenerated. A cache
failure after a successful read restarts the session without the cache, since
evicted cues could otherwise no longer be shown. Completed chunks, including
silence, are committed atomically to the application's shared SQLite database
after recognition and translation succeed. Reopening or seeking restores saved
cues before loading either model and only processes missing intervals.

### Subtitle files (SRT)

**Subtitle files** in the subtitle settings chooses what happens besides the
app's own cache (`SubtitleFileMode`, preference `ai_subtitles_file_mode`):

| Mode | Behaviour |
| --- | --- |
| Keep in the app only (default) | No file. Generation runs forward from the playhead. |
| Offer to save when finished | Processes the whole video, including regions before the playhead. When it finishes in this session a notice offers **Export SRT…**; no dialog opens by itself, and reopening a finished video does not prompt again. |
| Save to a Subs folder automatically | Processes the whole video, then writes `Subs/<video>.<lang>.srt` beside it. VLC finds it; other players may need the folder configured. |
| Save next to the video, hidden | Windows and macOS only. Writes `<video>.<lang>.srt` with the hidden attribute (`attrib +h`, `chflags hidden`). Explorer/Finder hide it by default; CB File Hub's own browser still lists hidden files. Linux has no hidden attribute, and a dot prefix would hide it from players, so the mode is not offered there. |

The video file is never modified. `<lang>` is the subtitle target code, so
each language has its own file. **Export SRT…** in the CC menu writes the
finished cues anywhere through the save dialog in every mode, and warns when
parts of the video are still missing. Files are UTF-8 with a byte order mark and
CRLF line endings; cues are sorted and clamped so the 800 ms pre-roll of chunks
on both sides of a seek never produces stacked lines (a repeated word at such a
seam can remain). Bilingual display writes the original line above the
translation.

Automatic files are written through `<name>.cbpart` and renamed, so a failure
leaves no partial file. The writer remembers the paths it created (preference
`ai_subtitles_written_srt`, shared by the video window) and never replaces any
other subtitle file: an existing `movie.vi.srt` it did not write is kept and the
AI file becomes `movie.vi.ai.srt`. Identical content is not rewritten. Turning on
a file mode after a video was finished in app-only mode writes the file at once.
Previews never write files. Sources that are not local files or network shares
(http and SMB proxies) report once that automatic files need a local video.

Deleting a video through CB File Hub also deletes its verified AI-generated SRT
exports and matching `.cbmeta.json` files, using the same Recycle Bin or permanent
delete mode. Automatic and manual exports record their source video and SHA-256
under `ai_subtitles_srt_owner:` preferences; older batch exports use their saved
generation metadata. A subtitle is removed only after the video is successfully
deleted and its current bytes still match the recorded hash. External subtitles,
edited exports and older exports without verifiable provenance are kept. A
subtitle cleanup failure is reported even if the video was already deleted.
The app's subtitle cache is unaffected.

Interactive recognition can prepare one chunk while translation processes the
preceding chunk. Batch recognition prepares up to three ahead, sequentially on
its own native worker, and translation consumes them in media order.
Translation tokens appear provisionally in the subtitle area; completed
cues replace them, and only successfully completed chunks reach the cache.
A seek is a cursor move, not a restart: finished cues, processed ranges, the
cache key and both loaded models are kept, and an immediate cache read shows
saved cues at the new position. The chunk in progress is abandoned: its token
stream is cancelled between tokens (llama-server stays loaded) and its unsaved
cues are dropped so the range is redone later. Native recognition cannot be
interrupted, so the worker is killed and reloaded only when no recognition or
load time was measured yet, or the expected remaining recognition time exceeds
the measured worker load time; otherwise the stale result is awaited and
discarded. Scrubbing is debounced for 200 ms. Changing bilingual
display does not reload models. Translation and speech model preparation
overlap whenever a translation model is installed and the source is not the
target, including Auto detection; with Auto this costs translation-model memory
even when the audio turns out to be in the subtitle language.

Auto detection uses a supported audio-track language hint when available.
Otherwise two confident, contiguous detections allow reuse before checking
again: at least thirty seconds of media (two chunks when chunks are long) in a
watched video, ten minutes in a batch job (`language_reuse_ms`). A seek or track change resets this
memory. See [performance validation](../technical/16-local-subtitle-performance.md).

## Subtitle cache

The player explains whether it is checking, reusing or saving subtitles. Its
**Clear and regenerate** button deletes the current video/settings version and
restarts processing from the current playback position. **Settings → AI models ·
CB Agent & subtitles → Subtitle cache** shows saved version counts and subtitle
text size and can clear every version. The same bucket appears under **Cache
management**, including **Clear all cache**. Downloaded model weights remain
installed. Size is logical text payload, not the physical SQLite file size;
deleted pages are available for database reuse.

Cache keys include file identity (path, size and modification time), duration,
resolved audio track, speech/translation model artifact versions and audio/output
languages. Bilingual display and app theme reuse the same text. Paths, source
URLs and credentials are hashed rather than stored in cache rows. HTTP sources
need ETag or Last-Modified validators; unversioned HTTP/proxy sources continue
generating subtitles but explicitly report that persistent caching is unavailable.
Only the requested cue window is loaded from SQLite. Completed intervals remain
separate from visible cues so silent chunks and seek gaps stay accurate.

When the player's own cache is incomplete, it can reuse a completed Subtitle
Queue generation with matching audio/output languages, even if the queue chose
different models. Its recorded cache key must still match the video identity,
duration, audio track and original model artifacts, and the saved intervals must
cover the entire video. Clear and regenerate explicitly uses the player's
configured models, without clearing the separate queue result.

Clearing increments a database revision in the deletion transaction. Late results
from another window cannot repopulate the cleared revision; active windows
refresh and regenerate as needed. Concurrent players reuse the first committed
overlapping interval. Database/cache failures leave playback and subtitle
generation available and display the cache failure.

Translation uses a separate llama-server runtime and conversation. It does not
switch or dispose CB Agent's chat model. Model management releases local users
before moving/removing their weights. Windows child processes use the existing
kill-on-close Job Object. A file held by another process can still require that
window to close before deletion succeeds.

Choose **Auto** or **1–8 videos** beside the resource meters or in the
queue menu. The limit persists across restarts. Increasing it starts more
waiting videos, while decreasing it lets active videos finish. Each video
needs its own speech model in memory. Auto compares combined media throughput
after warm-up and only probes above four with both RAM and VRAM readings.
If the extra video does not help enough, the queue drops back one level.

Subtitle Queue sessions that use the same translation model share one
llama-server in the queue runner. It supports four concurrent inference slots
with 2048 context tokens per slot; a separate HTTP connection per video keeps
cancellation independent. Different model artifacts use separate servers.
The final lease stops the shared process and releases its model weights; a
failed process can be reloaded once for subsequent requests. Interactive video
subtitles retain their dedicated single-slot server. A batch chunk translates
its cues concurrently over the pool's slots and keeps their order; a watched
video still translates one cue at a time with visible tokens.

Batch speech workers are pooled (`SubtitleWorkerPool`): a finished job sends
`release` (the helper closes the video, so it can be moved or deleted) and the
loaded model waits up to 30 s for the next video with the same model. Only a
healthy, idle worker in its original GPU/CPU mode is reused; a failed or busy
worker, or one that fell back to CPU, is stopped as before. Pausing, a lease
loss, yielding to playback or waiting for playback to finish drains idle
workers immediately.

By default each rule keeps its own speech model, translation model and voice
detector. Enable **Use global model settings** in the rule editor to follow
the AI subtitle settings for these three choices. Turning it off restores
the rule's own models. Languages, bilingual output and file settings stay
local to the rule. Unsupported source languages fall back to automatic
detection or the model's only supported language.

Scans and manual additions use the current choices. Before starting more
work, the queue updates waiting jobs for linked rules. Running and completed
jobs retain their original model IDs and metadata.
The queue lists configured models on each rule and shows active models and
reported devices in the running window, including CPU fallback.

The Subtitle Queue reports each completed chunk and displays fractional
progress to two decimal places so long videos show small advances. The
database monitor batches these updates for other windows.

The Subtitle Queue shows its generation speed: video time produced per second
of real time over the last minute (`12×` finishes a 12-minute video in about a
minute). The resource strip shows the combined speed of all running videos,
and each running video's row, tile or card shows its own. Speed appears after
three seconds of work and decays to `0×` when a job stalls. Only the window
that runs the queue measures it; other windows show the queue without speed.
It also shows the average audio decode, ASR (including detection), translation
and SQLite commit time per recent committed chunk. Their tooltips show the
individual media-time/wall-time ratios, not combined queue throughput.
The Subtitle Queue resource meters count only its registered recognition and
translation child processes: CPU as a share of all CPU cores, private resident
RAM, GPU engine utilization, dedicated VRAM and read/write I/O throughput.
The shared translation server is counted once. Other app processes and
interactive subtitle previews are excluded. The runner publishes its live
process IDs under its queue lease so secondary windows show the same scope.
The automatic concurrency scaler still samples whole-machine resources to
avoid exhausting RAM or VRAM; process I/O is not whole-disk utilization.

The queue prioritizes waiting videos by the source file's modification time
(newest first by default, insertion order for ties). The queue menu offers
Processing order → Newest first / Oldest first. This choice is saved in the
shared database across restarts and windows and applies to the next waiting
video; running jobs continue. Videos with unknown dates go last in either
direction. Display sorting does not change processing priority. Dates are captured on enqueue/rescan;
older databases are backfilled without changing job status or saved progress.
Each subtitle worker keeps its FFmpeg input open for the current video/audio
track, reusing its stream information and seek index instead of reopening the
large media file for every recognition chunk. A failed I/O request discards
the reader and retries once with a fresh input; errors include FFmpeg's reason.
The queue also retries transient open/read failures and stalled jobs (bounded
to three attempts), resuming from committed cache ranges. Completion compares
the actual covered timeline at the same millisecond precision as the cache,
not the displayed rounded percent, so a sub-millisecond duration tail does
not leave a job stuck and a genuine missing range is never marked complete.
The metadata migration runs before date-dependent operations even if the shared
database connection was already opened, including Flutter hot reload.
The Date modified sort and column use the source video, not the job update
timestamp. Every row has an open-folder action that selects the original video;
the generated SRT location remains available separately in its context menu.
The View mode menu offers List, Details, Tiles and Grid. Grid uses the file
browser's video thumbnail cache and shows each video's status, progress and
queue actions. The selected view mode is remembered.

**Clear entire queue** (broom on the toolbar or under More in narrow windows)
asks for confirmation, stops scheduling and removes all jobs across all rules,
including running and filtered-out jobs. Rules, videos, SRTs, cache and model
metadata remain available. **Clear finished** still follows the selected rule.

Completed batch generations record the speech and configured translation model
IDs, language options, generation time, exact cache key and exported SRT SHA-256
in a separate SQLite table (independent of clearing queue history). SRT exports
also receive a `<file>.srt.cbmeta.json` companion where writable. The completed
job's context menu exposes the model metadata. After a rescan, skipped jobs
with an existing SRT offer the same action. It checks the file's SHA-256
against the database or companion file before displaying the original model
IDs, even if the new rule uses different models.

**Clean generated subtitles**
on the toolbar (or More on narrow windows) acts on completed jobs of the chosen
rule/all rules while the queue is paused. It removes verified generated SRTs,
their companion metadata and identifiable cache entries, then requeues the
cleaned jobs and equivalent completed twins. It never removes source videos or
skipped/external subtitles. Edited SRTs are kept; legacy output without a checksum
requires the writer's remembered path and no modification later than completion.
Legacy cache keys that cannot be identified are retained.
Deleting a rule removes its queue rows, but keeps source videos and generated
subtitle files. A late scan cannot re-add jobs for a deleted rule. If that rule
was the running scope, the queue pauses instead of starting unrelated rules;
rule and job lists refresh together, including changes made in another window.

Inference sends no audio or transcript to a cloud API. Hugging Face downloads
require connectivity; decoding a network video still reads its original source.

## Build and platform requirements

A rebuild is required; hot reload cannot install the helper executable.

- **Windows:** the app CMake build compiles and installs the helper with its
  FFmpeg DLLs and the real Vulkan loader under `subtitles/`, isolated from Flutter
  and llama DLLs. Vulkan acceleration is enabled by default; CMake downloads and
  verifies pinned build tools into the ignored build cache without installing
  an SDK or changing drivers. Python 3.9+ is required for this build step.
  `CB_SUBTITLE_VULKAN=OFF` produces a CPU-only build. CMake also downloads the
  Silero VAD v6.2.0 weights (`ggml-silero-v6.2.0.bin`, 885 KB, MIT, pinned
  revision and SHA-256) and installs them beside the helper; macOS stages them
  in `Contents/Resources/subtitles`. Runtime GPU failures retry
  in a fresh CPU worker. Base/Small can produce CPU results while the GPU warms
  up, switching to the ready GPU without waiting for a losing CPU operation.
  Translation uses the existing bundled llama.cpp runtime with one interactive
  slot or shared batch slots and a bounded CPU thread budget, and can retry on
  CPU. Subtitle child processes run
  below normal priority. The baseline x64 build uses AVX2. Windows x64
  builds install a pinned TEN VAD DLL, LICENSE-ten-vad.txt and
  NOTICES-ten-vad.txt beside the worker. Review the
  [upstream license](https://github.com/TEN-framework/ten-vad/blob/d3bf5b1719f89e81c91d42c9bdc6b23fa5cf6a76/LICENSE)
  for additional deployment terms.
- **macOS:** `scripts/bundle_macos_subtitle_runtime.sh` builds each Xcode target
  architecture and combines helpers with `lipo`. It builds pinned static FFmpeg
  sources to avoid Homebrew dylib and architecture dependencies, enables the
  upstream Metal backend, and signs the helper. Build tools: Xcode, CMake and
  pkg-config (`brew install cmake pkg-config`). Translation retains the existing
  bundled llama runtime's macOS 13.3 minimum.
- **Linux:** build dependencies include libavformat/libavcodec/libavutil/
  libswresample development packages. Debian packaging includes the helper in
  dependency resolution and library smoke checks. Translation resolves bundled
  `llama/llama-server`, then a `llama-server` installed on PATH.

This version handles **seekable video**, including suitable network VOD. Live
sources without a seekable timeline report a limitation. Initial subtitles can
arrive after playback begins; processing speed depends on hardware, model and
translation cost. The player shows loading, missing models, processing lag,
errors and retry instead of delaying video playback automatically.

Desktop playback controls include a small **CC** button. Its tooltip and menu
show model loading, recognition, translation, the language pair, processed time
and cache state. Settings, retry and clear/regenerate are available from that
menu. The existing seek track tints finished AI intervals ahead of playback in
teal and the current unfinished chunk in amber. Played media stays white; the
track keeps one baseline and its original height. The
playback thumb, keyboard seeking and drag behavior retain their normal role.
No separate AI status panel covers the picture; hiding controls leaves only
caption text visible and keeps recognition running. Local files and network
video share one subtitle session for captions, the CC button and the seek rail.
The open CC menu follows progress and shows the current processing interval.
Videos of at least 30 minutes show tenths of a percent during generation.
Only completed recognition and translation advance the processed time, including
silence. A seek restores saved intervals without painting an unprocessed prefix
as complete. Model warm-up uses an indeterminate indicator in the CC button;
the UI does not invent a model-loading percentage.

## Validation

Unit/widget coverage checks shared model storage and migration, checksum/length
rejection, concurrent installs, cancellation, language defaults, overlap,
seek/target races, cache reopen/invalidation, clearing during translation,
cross-repository stale writes and releasing model users. The existing CB Agent and player
unit/widget suites are also used for regression checks.

`native/subtitles/test_worker.py` checks the worker independently of Flutter:
resampling, seek offsets, Unicode paths, multiple audio tracks, protocol errors
and optional real-model recognition/timestamps. Example, from the repo root:

```powershell
python native/subtitles/test_worker.py --worker <worker.exe> --model <ggml-base.bin> --speech-sample <jfk.wav> --ffmpeg <ffmpeg.exe> --vad-model <ggml-silero-v6.2.0.bin> -v
```

Windows checks include real Whisper recognition and real Hy-MT2 translation
with the app's pinned llama runtime. macOS/Linux build and runtime validation
requires those hosts. Project E2E commands were not run; AGENTS.md requires
explicit authorization for them.
