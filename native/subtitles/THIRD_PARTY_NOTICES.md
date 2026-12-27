# Subtitle helper dependencies

The helper uses whisper.cpp 1.9.5 (MIT), ggml (MIT), nlohmann/json 3.12.0
(MIT), and the platform's FFmpeg libraries. Source revisions and archive
SHA-256 digests are pinned in CMakeLists.txt. The whisper.cpp license is
distributed as LICENSE-whisper alongside the helper. FFmpeg redistribution
notices and corresponding-source information follow the app's FFmpeg bundle.

The optional Cohere and Qwen3-ASR speech engine uses the upstream
[llama.cpp b13718](https://github.com/ggml-org/llama.cpp/releases/tag/b13718)
CPU release ([MIT license](https://github.com/ggml-org/llama.cpp/blob/b13718/LICENSE)).
The app downloads this server and its libraries on demand. The archive names,
byte counts and SHA-256 digests are pinned in `speech_runtime.dart`.

Windows Vulkan builds use Vulkan SDK/runtime 1.4.350.0 from LunarG. The
Vulkan loader is distributed in this helper's isolated directory, together
with its complete LICENSE-VulkanRT.txt. Headers, SPIR-V headers and shader
compiler are build tools only and are not shipped in the application.
Download URLs and SHA-256 digests are pinned in
scripts/fetch_subtitle_vulkan.py in the source repository. Upstream source:
https://github.com/KhronosGroup/Vulkan-Loader and https://vulkan.lunarg.com/.

Windows x64 includes the unmodified TEN VAD library (Copyright 2025 Agora,
https://github.com/TEN-framework/ten-vad). Its license includes additional
deployment and competition conditions. See LICENSE-ten-vad.txt and
NOTICES-ten-vad.txt alongside the worker.

The Whisper worker embeds the FireRedTeam/FireRedVAD non-streaming
checkpoint and uses its C++ filterbank and FFT frontend. Copyright 2026
Xiaohongshu, 2017 Personal (Binbin Zhang) and 2016 Network. The DFSMN
inference and subtitle segmentation code are adapted for this worker.
See LICENSE-FireRedVAD (Apache 2.0), https://github.com/FireRedTeam/FireRedVAD
and https://huggingface.co/FireRedTeam/FireRedVAD. The checkpoint is
repacked into FP32 arrays at build time. No Python runtime is distributed.

Voice activity detection uses the Silero VAD v6.2.0 weights (MIT,
Copyright (c) 2020-present Silero Team, https://github.com/snakers4/silero-vad)
in the ggml conversion published at https://huggingface.co/ggml-org/whisper-vad.
The file ggml-silero-v6.2.0.bin is pinned by revision and SHA-256 in
CMakeLists.txt; the MIT terms below apply to it as well.

nlohmann/json Copyright (c) 2013-2025 Niels Lohmann

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
