// Persistent JSON-lines worker. stdout contains protocol messages only; model
// and decoder diagnostics go to stderr. Audio I/O has a deadline per stage;
// the Dart caller also bounds the complete request and can kill this process.
#include "json.hpp"
#ifndef CB_SUBTITLE_NEMO
#include "whisper.h"
#include "ggml-backend.h"
#include "firered.h"
#ifdef CB_TEN_VAD
#include "ten_vad.h"
#endif
#endif
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cerrno>
#include <cmath>
#include <cstdio>
#include <iostream>
#include <future>
#include <memory>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#include <winioctl.h>
#include <fcntl.h>
#include <io.h>
#else
#include <sys/resource.h>
#endif
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/base64.h>
#include <libavutil/channel_layout.h>
#include <libavutil/error.h>
#include <libswresample/swresample.h>
}
using json = nlohmann::json;
using Clock = std::chrono::steady_clock;
static constexpr int rate = 16000;
static double milliseconds(Clock::time_point start) {
    return std::chrono::duration<double, std::milli>(Clock::now() - start).count();
}

#ifndef CB_SUBTITLE_NEMO
struct LanguageMemory {
    std::string source;
    int track = -1, id = -1, stable = 0;
    int64_t start = -1, end = -1, detected_at = -1;
    float confidence = 0;
};
static bool gpu_ready_to_take_over(void* flag) {
    return static_cast<std::atomic<bool>*>(flag)->load(std::memory_order_acquire);
}
#endif

#ifdef _WIN32
// Interleaved MP4 audio can require hundreds of small reads per chunk.
// Let a rotating disk finish one contiguous run before switching files.
// Other volumes on the same spindle share the lock, not the drive letter.
static HANDLE batchDiskMutex(const std::string& source) {
    const auto offset = source.compare(0, 4, "\\\\?\\") == 0 ? 4u : 0u;
    if (source.size() < offset + 3 || source[offset + 1] != ':' ||
        (source[offset + 2] != '\\' && source[offset + 2] != '/')) return nullptr;
    wchar_t root[] = L"A:\\";
    root[0] = source[offset];
    if (GetDriveTypeW(root) != DRIVE_FIXED) return nullptr;
    wchar_t volume[] = L"\\\\.\\A:";
    volume[4] = root[0];
    const HANDLE file = CreateFileW(volume, 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                                    nullptr, OPEN_EXISTING, 0, nullptr);
    if (file == INVALID_HANDLE_VALUE) return nullptr;
    STORAGE_PROPERTY_QUERY query{};
    query.PropertyId = StorageDeviceSeekPenaltyProperty;
    query.QueryType = PropertyStandardQuery;
    DEVICE_SEEK_PENALTY_DESCRIPTOR penalty{};
    STORAGE_DEVICE_NUMBER disk{};
    DWORD bytes = 0;
    const bool rotating = DeviceIoControl(file, IOCTL_STORAGE_QUERY_PROPERTY, &query, sizeof(query),
        &penalty, sizeof(penalty), &bytes, nullptr) && bytes >= sizeof(penalty) && penalty.IncursSeekPenalty &&
        DeviceIoControl(file, IOCTL_STORAGE_GET_DEVICE_NUMBER, nullptr, 0,
            &disk, sizeof(disk), &bytes, nullptr) && bytes >= sizeof(disk) &&
        disk.DeviceType == FILE_DEVICE_DISK && disk.DeviceNumber != MAXDWORD;
    CloseHandle(file);
    if (!rotating) return nullptr;
    const auto name = L"Local\\CBFileHub.SubtitleRead." + std::to_wstring(disk.DeviceNumber);
    return CreateMutexW(nullptr, FALSE, name.c_str());
}

struct DiskReadTurn {
    HANDLE owned = nullptr;
    explicit DiskReadTurn(HANDLE mutex) {
        if (!mutex) return;
        // This is a throughput hint. A stuck reader must not stall every
        // video on a disk. Killing a worker transfers an abandoned mutex.
        const DWORD status = WaitForSingleObject(mutex, 10000);
        if (status == WAIT_OBJECT_0 || status == WAIT_ABANDONED) owned = mutex;
    }
    ~DiskReadTurn() { if (owned) ReleaseMutex(owned); }
    DiskReadTurn(const DiskReadTurn&) = delete;
    DiskReadTurn& operator=(const DiskReadTurn&) = delete;
};

// FFmpeg reads 32 KB at a time and decodes in between, so a rotating disk
// shared by several videos spends its time waiting and seeking. Queue workers
// read one long run per turn into memory instead and decode after the turn.
struct DiskWindow {
    static constexpr int64_t step = 1 << 20, longest = 32 << 20;
    HANDLE file = INVALID_HANDLE_VALUE;
    HANDLE turn = nullptr;                    // Owned by Audio.
    const Clock::time_point* deadline = nullptr;
    std::unique_ptr<uint8_t[]> data{new uint8_t[longest]};
    int64_t start = 0, length = 0, position = 0, run = step;
    ~DiskWindow() { if (file != INVALID_HANDLE_VALUE) CloseHandle(file); }

    static std::unique_ptr<DiskWindow> open(const std::string& source, HANDLE turn, const Clock::time_point* deadline) {
        const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, source.c_str(), -1, nullptr, 0);
        if (size <= 0) return nullptr;
        std::wstring path(static_cast<size_t>(size), L'\0');
        MultiByteToWideChar(CP_UTF8, 0, source.c_str(), -1, path.data(), size);
        auto window = std::make_unique<DiskWindow>();
        window->file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                   nullptr, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
        if (window->file == INVALID_HANDLE_VALUE) return nullptr;
        window->turn = turn;
        window->deadline = deadline;
        return window;
    }

    bool read_at(int64_t offset, uint8_t* out, int64_t size, DWORD& got) const {
        OVERLAPPED at{};
        at.Offset = static_cast<DWORD>(offset);
        at.OffsetHigh = static_cast<DWORD>(offset >> 32);
        got = 0;
        return ReadFile(file, out, static_cast<DWORD>(size), &got, &at) || GetLastError() == ERROR_HANDLE_EOF;
    }

    int fill() {
        // Audio pieces lie between video the demuxer skips. Reading through a
        // short gap costs the disk no more than jumping over it; wider gaps
        // (very high bitrates) keep the run short instead of reading it all.
        const int64_t gap = position - (start + length);
        run = length > 0 && gap >= 0 && gap <= step ? std::min(run * 2, longest) : step;
        start = position;
        length = 0;
        const DiskReadTurn owned(turn);
        const auto started = Clock::now();
        while (length < run) {
            if (Clock::now() > *deadline) return length > 0 ? 0 : AVERROR_EXIT;
            DWORD got = 0;
            if (!read_at(start + length, data.get() + length, step, got)) {
                // A bad sector in skipped video must not fail the audio.
                if (length > 0) return 0;
                if (!read_at(start, data.get(), 32768, got)) return AVERROR(EIO);
                length = got;
                break;
            }
            length += got;
            // A slow or busy disk still gives the other videos their turn.
            if (got < step || milliseconds(started) > 500) break;
        }
        return length > 0 ? 0 : AVERROR_EOF;
    }

    static int read(void* opaque, uint8_t* out, int size) {
        auto& w = *static_cast<DiskWindow*>(opaque);
        if (w.position < w.start || w.position >= w.start + w.length) {
            const int status = w.fill();
            if (status < 0) return status;
        }
        const int64_t offset = w.position - w.start;
        const int count = static_cast<int>(std::min<int64_t>(size, w.length - offset));
        std::copy_n(w.data.get() + offset, count, out);
        w.position += count;
        return count;
    }

    static int64_t seek(void* opaque, int64_t offset, int whence) {
        auto& w = *static_cast<DiskWindow*>(opaque);
        LARGE_INTEGER size{};
        whence &= ~AVSEEK_FORCE;
        if ((whence == AVSEEK_SIZE || whence == SEEK_END) && !GetFileSizeEx(w.file, &size)) return AVERROR(EIO);
        if (whence == AVSEEK_SIZE) return size.QuadPart;
        const int64_t target = offset + (whence == SEEK_CUR ? w.position : whence == SEEK_END ? size.QuadPart : 0);
        if (target < 0) return AVERROR(EINVAL);
        return w.position = target;
    }
};
#endif

struct Audio {
#ifdef _WIN32
    HANDLE diskMutex = nullptr;
    bool checkedDisk = false;
    std::unique_ptr<DiskWindow> window;
    AVIOContext* io = nullptr;
#endif
    AVFormatContext* format = nullptr;
    AVCodecContext* codec = nullptr;
    SwrContext* swr = nullptr;
    AVPacket* packet = av_packet_alloc();
    AVFrame* frame = av_frame_alloc();
    Clock::time_point deadline = Clock::now() + std::chrono::seconds(30);
    std::string source;
    int ordinal = 0, stream = -1;
    bool used = false;
    // PCM of the previous request (including decoded samples past its end),
    // starting at carry_start on the 16 kHz media timeline. Sequential chunks
    // overlap it, so the next one continues the demuxer instead of seeking.
    std::vector<float> carry;
    int64_t carry_start = 0;
    // The decoder was flushed at end of stream; continuing needs a seek.
    bool drained = false;
    bool resumed = false;
    // Input format the resampler is configured for. A decoder may change it
    // mid-stream (implicit HE-AAC SBR, in-band config), so frames are checked.
    int in_rate = 0, in_format = -1, in_channels = 0;
    // Damaged packets the last request skipped, and frames it decoded; the
    // totals cover every request since this input was opened.
    int skipped = 0, decoded = 0;
    int64_t total_skipped = 0, total_decoded = 0;
    ~Audio() {
        av_frame_free(&frame); av_packet_free(&packet);
        swr_free(&swr); avcodec_free_context(&codec); avformat_close_input(&format);
#ifdef _WIN32
        if (io) av_freep(&io->buffer);
        avio_context_free(&io);
        window.reset();
        if (diskMutex) CloseHandle(diskMutex);
#endif
    }
};
static void check(int status, const char* operation) {
    if (status < 0) throw std::runtime_error(operation);
}
static int interrupt(void* opaque) {
    return Clock::now() > static_cast<Audio*>(opaque)->deadline;
}

// Preserve FFmpeg's error code and distinguish I/O delays from unsupported
// media. A timeout during *open*, probe or seek is not a corrupt audio codec.
struct AudioReadError : std::runtime_error {
    bool retryable;
    AudioReadError(const std::string& message, bool retry) : std::runtime_error(message), retryable(retry) {}
};
static void checkAudio(const Audio& a, int status, const char* operation) {
    if (status >= 0) return;
    char detail[AV_ERROR_MAX_STRING_SIZE]{};
    av_strerror(status, detail, sizeof(detail));
    const bool timeout = Clock::now() > a.deadline || status == AVERROR_EXIT || status == AVERROR(ETIMEDOUT);
    const bool io = status == AVERROR(EIO) || status == AVERROR(EAGAIN) || status == AVERROR(EINTR);
    const std::string prefix = timeout ? "Audio read timed out: " : io ? "Audio read failed: " : "";
    throw AudioReadError(prefix + operation + ": " + detail, timeout || io);
}

#if LIBAVUTIL_VERSION_MAJOR >= 57
static int channel_count(const AVCodecContext* c, const AVFrame* f) { return f ? f->ch_layout.nb_channels : c->ch_layout.nb_channels; }
#else
static int channel_count(const AVCodecContext* c, const AVFrame* f) { return f ? f->channels : c->channels; }
#endif

// (Re)builds the resampler for the codec's current output, or for `frame`'s
// when given. The previous resampler is kept if the new one cannot be built.
static int configure_resampler(Audio& a, const AVFrame* frame) {
    const int in_rate = frame ? frame->sample_rate : a.codec->sample_rate;
    const int in_format = frame ? frame->format : a.codec->sample_fmt;
    const int in_channels = channel_count(a.codec, frame);
    if (in_rate <= 0 || in_channels <= 0 || in_format < 0) return AVERROR(EINVAL);
    SwrContext* swr = nullptr;
#if LIBAVUTIL_VERSION_MAJOR >= 57
    AVChannelLayout mono = AV_CHANNEL_LAYOUT_MONO;
    const AVChannelLayout* layout = frame ? &frame->ch_layout : &a.codec->ch_layout;
    // A count without positions cannot be downmixed; assume the usual layout
    // for that many channels. Counts with no usual layout fail in swr_init.
    // FFmpeg 5's swr_alloc_set_opts2 takes mutable layouts, while later
    // versions take const layouts. Own a copy instead of casting away const
    // or letting the resampler modify the decoder's layout.
    AVChannelLayout input{};
    if (layout->order == AV_CHANNEL_ORDER_UNSPEC) {
        av_channel_layout_default(&input, in_channels);
    } else {
        const int copied = av_channel_layout_copy(&input, layout);
        if (copied < 0) return copied;
    }
    int status = swr_alloc_set_opts2(&swr, &mono, AV_SAMPLE_FMT_FLT, rate,
        &input, static_cast<AVSampleFormat>(in_format), in_rate, 0, nullptr);
    av_channel_layout_uninit(&input);
    if (status < 0) { swr_free(&swr); return status; }
#else
    const uint64_t layout = frame ? frame->channel_layout : a.codec->channel_layout;
    swr = swr_alloc_set_opts(nullptr, AV_CH_LAYOUT_MONO, AV_SAMPLE_FMT_FLT, rate,
        layout ? layout : av_get_default_channel_layout(in_channels),
        static_cast<AVSampleFormat>(in_format), in_rate, 0, nullptr);
    if (!swr) return AVERROR(ENOMEM);
    int status = 0;
#endif
    status = swr_init(swr);
    if (status < 0) { swr_free(&swr); return status; }
    swr_free(&a.swr);
    a.swr = swr;
    a.in_rate = in_rate; a.in_format = in_format; a.in_channels = in_channels;
    return 0;
}

// A damaged packet can carry a bogus in-band configuration (e.g. a program
// config element announcing 28 channels) that the decoder keeps for every
// following frame. Reopening from the container's parameters restores the
// stream's real configuration; the old decoder is kept if that fails.
static int reopen_decoder(Audio& a) {
    const AVCodec* decoder = a.codec->codec;
    AVCodecContext* codec = avcodec_alloc_context3(decoder);
    if (!codec) return AVERROR(ENOMEM);
    int status = avcodec_parameters_to_context(codec, a.format->streams[a.stream]->codecpar);
    if (status >= 0) {
        codec->thread_count = 2;
        status = avcodec_open2(codec, decoder, nullptr);
    }
    if (status < 0) { avcodec_free_context(&codec); return status; }
    avcodec_free_context(&a.codec);
    a.codec = codec;
    return 0;
}

static void openAudio(Audio& a, const std::string& source, int track) {
    a.source = source;
    a.ordinal = track;
    a.deadline = Clock::now() + std::chrono::seconds(30);
    a.format = avformat_alloc_context();
    if (!a.format || !a.packet || !a.frame) throw std::bad_alloc();
    a.format->interrupt_callback = {interrupt, &a};
#ifdef _WIN32
    if (a.window) {
        constexpr int size = 65536;
        auto* buffer = static_cast<unsigned char*>(av_malloc(size));
        if (buffer) a.io = avio_alloc_context(buffer, size, 0, a.window.get(), DiskWindow::read, nullptr, DiskWindow::seek);
        if (!a.io) { av_free(buffer); throw std::bad_alloc(); }
        a.format->pb = a.io;
    }
#endif
    AVDictionary* options = nullptr;
    av_dict_set(&options, "rw_timeout", "25000000", 0);
    const int opened = avformat_open_input(&a.format, source.c_str(), nullptr, &options);
    av_dict_free(&options);
    checkAudio(a, opened, "Cannot open media audio");
    checkAudio(a, avformat_find_stream_info(a.format, nullptr), "Cannot inspect audio streams");
    int stream = -1, ordinal = 0;
    for (unsigned i = 0; i < a.format->nb_streams; ++i) {
        if (a.format->streams[i]->codecpar->codec_type != AVMEDIA_TYPE_AUDIO) continue;
        if (ordinal++ == track) { stream = static_cast<int>(i); break; }
    }
    if (stream < 0) throw std::runtime_error("Selected audio track is unavailable");
    a.stream = stream;
    // Only the selected audio is decoded. Discarded streams let demuxers skip
    // their payload (MP4 never reads video samples at all), which is most of
    // the bytes in a large video and all of the cost on a network share.
    for (unsigned i = 0; i < a.format->nb_streams; ++i)
        a.format->streams[i]->discard = static_cast<int>(i) == stream ? AVDISCARD_DEFAULT : AVDISCARD_ALL;
    auto* st = a.format->streams[stream];
    const AVCodec* decoder = avcodec_find_decoder(st->codecpar->codec_id);
    if (!decoder) throw std::runtime_error("Audio codec is unsupported");
    a.codec = avcodec_alloc_context3(decoder);
    if (!a.codec) throw std::bad_alloc();
    check(avcodec_parameters_to_context(a.codec, st->codecpar), "Cannot configure audio codec");
    a.codec->thread_count = 2;
    check(avcodec_open2(a.codec, decoder, nullptr), "Cannot initialize audio codec");
    check(configure_resampler(a, nullptr), "Cannot configure audio resampling");
}

// Decode at original media speed. Keep the input and its expensive container
// index/probe results for the life of this worker. A request that starts
// inside the previous request's PCM continues the same decoder; any other
// position seeks and resets codec/resampler, so preroll and media timestamps
// are independent of the chunk before it.
static std::vector<float> readAudio(Audio& a, const json& request) {
    a.deadline = Clock::now() + std::chrono::seconds(30);
    const int stream = a.stream;
    auto* st = a.format->streams[stream];
    const int64_t start_ms = std::max<int64_t>(0, request.value("start_ms", int64_t(0)));
    const int duration_ms = std::clamp(request.value("duration_ms", 8000), 1000, 30000);
    const int wanted = duration_ms * rate / 1000;
    const int64_t origin_us = a.format->start_time == AV_NOPTS_VALUE ? 0 : a.format->start_time;
    const int64_t seek_time = av_rescale_q(start_ms * 1000 + origin_us, AV_TIME_BASE_Q, st->time_base);
    const int64_t first = start_ms * rate / 1000;
    const int64_t carry_end = a.carry_start + static_cast<int64_t>(a.carry.size());
    a.resumed = a.used && !a.carry.empty() && first >= a.carry_start && first <= carry_end &&
        (!a.drained || first + wanted <= carry_end);
    std::vector<float> pcm;
    pcm.reserve(static_cast<size_t>(wanted) + 8192);
    if (a.resumed) {
        pcm.assign(a.carry.begin() + (first - a.carry_start), a.carry.end());
    } else if (start_ms > 0 || a.used) {
        // Seek by time on the default stream. Containers such as Matroska
        // usually index only the video track; seeking on the unindexed audio
        // stream makes FFmpeg scan the file linearly, which takes longer than
        // the read deadline deep into large 4K files. max_ts keeps the landing
        // point at or before the wanted start, so no audio is skipped.
        const int64_t target_us = start_ms * 1000 + origin_us;
        int status = avformat_seek_file(a.format, -1, INT64_MIN, target_us, target_us, 0);
        if (status < 0 && Clock::now() <= a.deadline) status = av_seek_frame(a.format, stream, seek_time, AVSEEK_FLAG_BACKWARD);
        checkAudio(a, status, "Media audio is not seekable");
        avcodec_flush_buffers(a.codec);
        swr_close(a.swr);
        check(swr_init(a.swr), "Cannot initialize audio resampling");
        a.drained = false;
    }
    a.used = true;
    a.carry.clear();
    int64_t filled = static_cast<int64_t>(pcm.size());
    int64_t next_sample = first + filled;
    bool done = filled >= wanted;
    // Damaged packets (a torrent piece never downloaded, a bad sector) make
    // the decoder fail with AVERROR_INVALIDDATA, or -1 from older AAC paths.
    // Players skip them and so does this reader: the gap stays silent and the
    // next intact packet resynchronizes on its own timestamp. Decoder errors
    // are about the data; I/O errors come from av_read_frame, not from here.
    a.skipped = 0;
    a.decoded = 0;
    std::string damaged;
    auto skip_damaged = [&](int status, const char* operation) {
        if (status == AVERROR(ENOMEM) || Clock::now() > a.deadline) { checkAudio(a, status, operation); return; }
        if (damaged.empty()) {
            char detail[AV_ERROR_MAX_STRING_SIZE]{};
            av_strerror(status, detail, sizeof(detail));
            damaged = std::string(operation) + ": " + detail;
        }
        ++a.skipped;
    };
    // Skipped media still moves the timeline, so a damaged stretch that runs
    // past the request ends it instead of reading on until the deadline.
    auto skip_media = [&](int64_t timestamp, int64_t samples) {
        if (timestamp != AV_NOPTS_VALUE) {
            const int64_t us = av_rescale_q(timestamp, st->time_base, AV_TIME_BASE_Q) - origin_us;
            next_sample = av_rescale(us, rate, AV_TIME_BASE);
        }
        next_sample += samples;
        if (next_sample - first >= wanted) done = true;
    };
    auto receive = [&]() {
        while (!done) {
            const int result = avcodec_receive_frame(a.codec, a.frame);
            if (result == AVERROR(EAGAIN) || result == AVERROR_EOF) break;
            if (result < 0) { skip_damaged(result, "Audio frame decoding failed"); continue; }
            if (a.frame->sample_rate != a.in_rate || a.frame->format != a.in_format ||
                channel_count(a.codec, a.frame) != a.in_channels) {
                // Converting with the old layout would read planes this frame
                // does not have. A frame no resampler accepts is damaged, and
                // the decoder that produced it has adopted a bogus config.
                if (configure_resampler(a, a.frame) < 0) {
                    skip_damaged(AVERROR_INVALIDDATA, "Cannot configure audio resampling");
                    skip_media(a.frame->best_effort_timestamp, a.frame->sample_rate > 0
                        ? av_rescale(a.frame->nb_samples, rate, a.frame->sample_rate) : 0);
                    av_frame_unref(a.frame);
                    const int reopened = reopen_decoder(a);
                    if (reopened < 0) checkAudio(a, reopened, "Cannot initialize audio codec");
                    break;
                }
            }
            ++a.decoded;
            const int capacity = static_cast<int>(av_rescale_rnd(
                swr_get_delay(a.swr, a.in_rate) + a.frame->nb_samples,
                rate, a.in_rate, AV_ROUND_UP));
            std::vector<float> samples(static_cast<size_t>(capacity));
            uint8_t* out = reinterpret_cast<uint8_t*>(samples.data());
            const int64_t delay = swr_get_delay(a.swr, rate);
            const int n = swr_convert(a.swr, &out, capacity,
                const_cast<const uint8_t**>(a.frame->extended_data), a.frame->nb_samples);
            check(n, "Audio resampling failed");
            int64_t absolute = next_sample;
            if (a.frame->best_effort_timestamp != AV_NOPTS_VALUE) {
                const int64_t us = av_rescale_q(a.frame->best_effort_timestamp, st->time_base, AV_TIME_BASE_Q) - origin_us;
                absolute = av_rescale(us, rate, AV_TIME_BASE) - delay;
            }
            const int64_t offset = absolute - first;
            // Keep the decoded tail past the request too: the next sequential
            // chunk starts inside it. A frame is at most a few thousand
            // samples, so this stays bounded by one frame beyond `wanted`.
            if (offset < wanted && offset + n > 0) {
                const int from = static_cast<int>(std::max<int64_t>(0, -offset));
                if (n > from) {
                    const int64_t end = offset + n;
                    if (static_cast<int64_t>(pcm.size()) < end) pcm.resize(static_cast<size_t>(end), 0.0f);
                    // Add the offsets before forming the iterator. A negative
                    // intermediate iterator is UB even when +from restores it.
                    std::copy(samples.begin() + from, samples.begin() + n, pcm.begin() + (offset + from));
                    filled = std::max(filled, end);
                }
            }
            next_sample = absolute + n;
            done = offset + n >= wanted;
            av_frame_unref(a.frame);
        }
    };
    int read_status = 0;
    while (!done && (read_status = av_read_frame(a.format, a.packet)) >= 0) {
        if (Clock::now() > a.deadline) throw AudioReadError("Audio read timed out", true);
        if (a.packet->stream_index == stream) {
            int status = avcodec_send_packet(a.codec, a.packet);
            if (status == AVERROR(EAGAIN)) { receive(); status = avcodec_send_packet(a.codec, a.packet); }
            if (status < 0) {
                // The decoder consumed the packet even though it rejected
                // it; never send it again.
                skip_damaged(status, "Cannot feed audio decoder");
                skip_media(a.packet->pts, a.packet->duration > 0
                    ? av_rescale_q(a.packet->duration, st->time_base, AVRational{1, rate}) : 0);
            }
            receive();
        }
        av_packet_unref(a.packet);
    }
    if (!done && Clock::now() > a.deadline) throw AudioReadError("Audio read timed out", true);
    if (!done && read_status != AVERROR_EOF) checkAudio(a, read_status, "Audio read failed");
    // Some demuxers translate an underlying I/O failure to EOF. Never commit
    // that truncated chunk as silence; let the fresh reader retry it.
    if (!done && a.format->pb && a.format->pb->error < 0 && a.format->pb->error != AVERROR_EOF)
        checkAudio(a, a.format->pb->error, "Audio read failed");
    if (!done) { avcodec_send_packet(a.codec, nullptr); receive(); a.drained = true; }
    // Damaged but watchable files lose about a tenth of their packets, yet a
    // cluster can fill most of a short 8 s chunk; garbage streams lose 70-99%
    // everywhere. So judge everything read from this input, once there is
    // enough of it (~20-30 s of audio): past half damaged, the stream is
    // unusable and silence would become a falsely complete "no speech" result.
    a.total_skipped += a.skipped;
    a.total_decoded += a.decoded;
    if (a.skipped > 0 && a.total_skipped >= a.total_decoded && a.total_skipped + a.total_decoded >= 1000)
        throw AudioReadError(damaged, false);
    // The media continues past the request, so a damaged tail is silence.
    if (done) filled = std::max<int64_t>(filled, wanted);
    pcm.resize(static_cast<size_t>(filled));
    a.carry = pcm;
    a.carry_start = first;
    if (static_cast<int64_t>(pcm.size()) > wanted) pcm.resize(static_cast<size_t>(wanted));
    return pcm;
}

// Requests are serialized by the worker protocol; inference futures use
// only PCM, never this reader. A failed context must not poison a retry.
static std::unique_ptr<Audio> input;

// Closes the media file, e.g. before a pooled worker waits for another video:
// an open handle would keep Windows from deleting or moving the file.
static void release_input() { input.reset(); }

static std::vector<float> decode(const json& request, bool* reused = nullptr, bool* resumed = nullptr) {
    const auto source = request.at("source").get<std::string>();
    const auto track = request.value("audio_track", 0);
    for (int attempt = 0; ; ++attempt) {
        try {
            const bool reuse = input && input->source == source && input->ordinal == track;
            if (!reuse) {
                input.reset();
                input = std::make_unique<Audio>();
            }
#ifdef _WIN32
            const bool batch = request.value("batch", false);
            if (batch && !input->checkedDisk) {
                input->diskMutex = batchDiskMutex(source);
                input->checkedDisk = true;
                bool long_reads = input->diskMutex != nullptr;
#ifdef CB_SUBTITLE_TEST_HOOKS
                long_reads = true; // Covered on any disk.
#endif
                if (!reuse && long_reads)
                    input->window = DiskWindow::open(source, input->diskMutex, &input->deadline);
            }
            // A window takes turns itself, only while it reads. Without one
            // (opened before the queue used it) the turn covers the decoding.
            DiskReadTurn turn(batch && !input->window ? input->diskMutex : nullptr);
#endif
            if (!reuse) openAudio(*input, source, track);
            auto pcm = readAudio(*input, request);
            if (reused) *reused = reuse;
            if (resumed) *resumed = input->resumed;
            return pcm;
        } catch (const AudioReadError& error) {
            input.reset();
            if (!error.retryable || attempt > 0) throw;
            // Retry only the failed read, with a fresh demuxer, not the model.
            std::this_thread::sleep_for(std::chrono::milliseconds(200));
        } catch (...) {
            input.reset();
            throw;
        }
    }
}

// Decoder/timeline validation without a model. first_audible locates the
// first sample above a small threshold, so tests can compare sample offsets.
static json decode_response(const json& request) {
    bool reused = false, resumed = false;
    const auto pcm = decode(request, &reused, &resumed);
    double energy = 0;
    int64_t first_audible = -1;
    for (size_t i = 0; i < pcm.size(); ++i) {
        energy += pcm[i] * pcm[i];
        if (first_audible < 0 && std::fabs(pcm[i]) > 0.01f) first_audible = static_cast<int64_t>(i);
    }
    return {{"samples", pcm.size()}, {"rms", pcm.empty() ? 0 : std::sqrt(energy / pcm.size())},
#ifdef _WIN32
        {"batch_disk", input->diskMutex != nullptr && request.value("batch", false)},
        {"long_reads", input->window != nullptr},
#endif
        {"reused_input", reused}, {"resumed_read", resumed}, {"first_audible", first_audible},
        {"skipped_packets", input->skipped}, {"decoded_frames", input->decoded}};
}

#ifdef CB_SUBTITLE_NEMO
#include "nemo_worker_main.h"
#else
static whisper_context* load_model(const std::string& path, bool gpu) {
    FILE* file = nullptr;
#ifdef _WIN32
    const int len = MultiByteToWideChar(CP_UTF8, 0, path.data(), static_cast<int>(path.size()), nullptr, 0);
    std::wstring wide(static_cast<size_t>(len), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, path.data(), static_cast<int>(path.size()), wide.data(), len);
    file = _wfopen(wide.c_str(), L"rb");
#else
    file = std::fopen(path.c_str(), "rb");
#endif
    if (!file) throw std::runtime_error("Cannot read speech model");
    whisper_model_loader loader{};
    loader.context = file;
    loader.read = [](void* c, void* out, size_t n) { return std::fread(out, 1, n, static_cast<FILE*>(c)); };
    loader.eof = [](void* c) { return std::feof(static_cast<FILE*>(c)) != 0; };
    loader.close = [](void* c) { std::fclose(static_cast<FILE*>(c)); };
    auto params = whisper_context_default_params(); params.use_gpu = gpu;
    auto* ctx = whisper_init_with_params(&loader, params);
    if (!ctx) throw std::runtime_error("Speech model could not be loaded");
    return ctx;
}

static void warm_gpu(whisper_context* ctx) {
    auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    params.n_threads = std::clamp(static_cast<int>(std::thread::hardware_concurrency()) / 2, 1, 6);
    params.language = "en"; params.no_context = true; params.single_segment = true;
    params.print_progress = params.print_realtime = params.print_timestamps = false;
    params.duration_ms = 1000; params.max_tokens = 1;
    std::vector<float> silence(rate, 0.0f);
    check(whisper_full(ctx, params, silence.data(), static_cast<int>(silence.size())),
        "Speech recognition failed during GPU warm-up");
}

struct LanguagePlan {
    std::string language, hint;
    bool reuse, valid_hint, detect;
    int duration_ms;
    int64_t position;
    // Encoder frames (0 = the model's full 30 s window). Experimental: fewer
    // frames are faster for short chunks but can reduce accuracy.
    int audio_ctx = 0;
    bool vad = false;
    bool ten = false;
    bool fire = false;
};
// Silero VAD weights, set by init when the file loads. Empty = no VAD.
static std::string vad_model;
static LanguagePlan language_plan(const json& request, LanguageMemory& memory) {
    const auto source = request.at("source").get<std::string>();
    const int track = request.value("audio_track", 0);
    const int64_t position = request.value("start_ms", int64_t(0));
    if (memory.source != source || memory.track != track || position < memory.start ||
        std::abs(position - memory.end) > 1600) {
        memory = {}; memory.source = source; memory.track = track;
    }
    const auto language = request.value("language", std::string("auto"));
    const auto hint = request.value("language_hint", std::string());
    // Media time a confident language stays valid. Long batch chunks pass a
    // longer window; otherwise every other 30 s chunk would detect again.
    const int64_t reuse_ms = std::clamp<int64_t>(request.value("language_reuse_ms", int64_t(30000)), 0, 3600000);
    const bool reuse = language == "auto" && memory.stable >= 2 && memory.confidence >= 0.75f &&
        position - memory.detected_at < reuse_ms;
    const bool valid_hint = language == "auto" && !hint.empty() && whisper_lang_id(hint.c_str()) >= 0;
    LanguagePlan plan{language, hint, reuse, valid_hint, language == "auto" && !valid_hint && !reuse,
        std::clamp(request.value("duration_ms", 8000), 1000, 30000), position};
    plan.audio_ctx = std::clamp(request.value("audio_ctx", 0), 0, 1500);
    const auto engine = request.value("vad_engine", std::string("silero"));
    plan.ten = engine == "ten";
    plan.fire = engine == "fireRed";
    plan.vad = !plan.ten && !plan.fire && !vad_model.empty() && request.value("vad", true);
    return plan;
}
struct Transcription {
    json response;
    LanguageMemory memory;
};
struct SpeechSpan {
    int64_t start, end;
};

static std::vector<SpeechSpan> firered_speech(const float* pcm, size_t count) {
    const auto probabilities = firered_probabilities(pcm, count);
    std::vector<SpeechSpan> groups;
    // Five-frame smoothing and a minimum of 200 ms of speech. Allow short
    // dropouts but never add silent lead-in to the displayed subtitle.
    float sum = 0;
    int voiced = 0;
    SpeechSpan span{};
    auto finish = [&] {
        if (voiced >= 20) {
            if (!groups.empty() && span.start - groups.back().end <= 1500)
                groups.back().end = span.end;
            else groups.push_back(span);
        }
        voiced = 0;
    };
    for (size_t i = 0; i < probabilities.size(); ++i) {
        sum += probabilities[i];
        if (i >= 5) sum -= probabilities[i - 5];
        if (sum < 0.4f * std::min<size_t>(5, i + 1)) continue;
        const int64_t at = i * 10;
        if (voiced && at - span.end >= 200) finish();
        if (!voiced) span.start = at;
        span.end = at + 10;
        ++voiced;
    }
    finish();
    return groups;
}

// TEN works in 16 ms frames. Reset its recurrent state at every request:
// a seek or the 800 ms overlap must not inherit the previous window.
static std::vector<SpeechSpan> ten_speech(const float* pcm, size_t count) {
#ifdef CB_TEN_VAD
    static const auto library = LoadLibraryExW(L"ten_vad.dll", nullptr, LOAD_LIBRARY_SEARCH_APPLICATION_DIR);
    if (!library) throw std::runtime_error("TEN VAD library missing beside subtitle worker");
    static const auto create = reinterpret_cast<decltype(&ten_vad_create)>(GetProcAddress(library, "ten_vad_create"));
    static const auto process = reinterpret_cast<decltype(&ten_vad_process)>(GetProcAddress(library, "ten_vad_process"));
    static const auto destroy = reinterpret_cast<decltype(&ten_vad_destroy)>(GetProcAddress(library, "ten_vad_destroy"));
    if (!create || !process || !destroy) throw std::runtime_error("Incompatible TEN VAD library");
    constexpr size_t hop = 256;
    ten_vad_handle_t handle = nullptr;
    check(create(&handle, hop, 0.75f), "Cannot initialize TEN VAD");
    const auto cleanup = [](void* h) { destroy(&h); };
    std::unique_ptr<void, decltype(cleanup)> owner(handle, cleanup);
    std::vector<SpeechSpan> groups;
    SpeechSpan burst{}, group{};
    int voiced_ms = 0, group_ms = 0;
    auto finish_group = [&] {
        if (group_ms >= 320) groups.push_back(group);
        group_ms = 0;
    };
    auto finish = [&] {
        // Ignore isolated clicks. Keep brief intra-word dropouts and combine
        // neighboring words, but never decode across a long silent interval.
        if (voiced_ms >= 96) {
            if (group_ms && burst.start - group.end > 1800) finish_group();
            if (!group_ms) group.start = burst.start;
            group.end = burst.end;
            group_ms += voiced_ms;
        }
        voiced_ms = 0;
    };
    for (size_t i = 0; i < count; i += hop) {
        int16_t frame[hop]{};
        for (size_t j = 0; j < hop && i + j < count; ++j)
            frame[j] = static_cast<int16_t>(std::clamp(pcm[i + j], -1.0f, 1.0f) * 32767);
        float probability = 0;
        int voice = 0;
        check(process(handle, frame, hop, &probability, &voice), "TEN VAD processing failed");
        if (!voice) continue;
        const int64_t at = i * 1000 / rate;
        if (voiced_ms && at - burst.end > 160) finish();
        if (!voiced_ms) burst.start = at;
        burst.end = std::min(i + hop, count) * 1000 / rate;
        voiced_ms += 16;
    }
    finish();
    finish_group();
    return groups;
#else
    throw std::runtime_error("TEN VAD is unavailable in this build");
#endif
}
// Whisper concatenates speech before decoding. A single text segment can
// therefore map back across a long pause. Keep the group with the most
// actual speech inside this cue, allowing short pauses within a sentence.
static SpeechSpan align_to_speech(whisper_context* context, SpeechSpan cue) {
    constexpr int64_t max_pause_ms = 1500;
    SpeechSpan best{}, group{};
    int64_t best_ms = 0, speech_ms = 0;
    for (int i = 0; i < whisper_full_n_vad_segments(context); ++i) {
        const auto start = std::max(cue.start, whisper_full_get_vad_segment_t0(context, i) * 10);
        const auto end = std::min(cue.end, whisper_full_get_vad_segment_t1(context, i) * 10);
        if (end <= start) continue;
        if (!speech_ms || start - group.end > max_pause_ms) {
            group.start = start;
            speech_ms = 0;
        }
        group.end = end;
        speech_ms += end - start;
        if (speech_ms > best_ms) {
            best = group;
            best_ms = speech_ms;
        }
    }
    return best;
}
static Transcription transcribe(whisper_context* context, const LanguagePlan& plan,
        LanguageMemory memory, const std::vector<float>& pcm, std::atomic<bool>* cancel = nullptr) {
    json response = {{"segments", json::array()}, {"language", plan.language},
        {"audio_ms", std::min<int64_t>(pcm.size() * 1000 / rate, plan.duration_ms)},
        {"language_reused", plan.reuse && !plan.valid_hint},
        {"timings", {{"detect_ms", 0}, {"asr_ms", 0}}}};
    const auto audible = std::min<size_t>(pcm.size(), plan.duration_ms * rate / 1000);
    double energy = 0;
    for (size_t i = 0; i < audible; ++i) energy += pcm[i] * pcm[i];
    if (audible > 0 && std::sqrt(energy / audible) > 0.0005) {
        if (plan.language != "auto" && whisper_lang_id(plan.language.c_str()) < 0)
            throw std::runtime_error("Unsupported audio language");
        auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        params.n_threads = std::clamp(static_cast<int>(std::thread::hardware_concurrency()) / 2, 1, 6);
        params.language = plan.language.c_str(); params.translate = false; params.no_context = true;
        params.print_progress = params.print_realtime = params.print_timestamps = false;
        params.suppress_nst = true; params.temperature = 0; params.temperature_inc = 0;
        if (cancel) {
            params.abort_callback = gpu_ready_to_take_over;
            params.abort_callback_user_data = cancel;
        }
        if (plan.valid_hint) params.language = plan.hint.c_str();
        else if (plan.reuse) params.language = whisper_lang_str(memory.id);
        if (plan.detect) {
            const auto started = Clock::now();
            int detected = -1;
            float confidence = 0;
            if (cancel) {
                // The CPU bridge is cancellable. Its low-level public language
                // detector has no abort callback, so use detect-only inference.
                auto detector = params; detector.detect_language = true;
                check(whisper_full(context, detector, pcm.data(), static_cast<int>(pcm.size())),
                    "Cannot detect audio language");
                detected = whisper_full_lang_id(context);
            } else {
                check(whisper_pcm_to_mel(context, pcm.data(), static_cast<int>(pcm.size()), params.n_threads),
                    "Cannot prepare language detection");
                std::vector<float> probabilities(whisper_lang_max_id() + 1, 0.0f);
                detected = whisper_lang_auto_detect(context, 0, params.n_threads, probabilities.data());
                if (detected >= 0) confidence = probabilities[detected];
            }
            check(detected, "Cannot detect audio language");
            params.language = whisper_lang_str(detected);
            memory.stable = confidence >= 0.75f ? (memory.id == detected ? memory.stable + 1 : 1) : 0;
            memory.id = detected; memory.confidence = confidence; memory.detected_at = plan.position;
            response["timings"]["detect_ms"] = milliseconds(started);
        }
        // Look-ahead informs language only; recognition cannot see future words.
        params.audio_ctx = plan.audio_ctx;
        if (plan.vad) {
            // Recognize only speech. A chunk of music or noise skips the
            // encoder entirely; timestamps are mapped back to the chunk.
            params.vad = true;
            params.vad_model_path = vad_model.c_str();
        }
        const auto started = Clock::now();
        response["vad"] = plan.vad || plan.ten || plan.fire;
        response["vad_engine"] = plan.fire ? "fireRed" : plan.ten ? "ten" : plan.vad ? "silero" : "none";
        // Every plan resolves a concrete language before recognition. With
        // VAD, a chunk without speech returns before whisper sets its own.
        response["language"] = params.language;
        response["language_confidence"] = plan.valid_hint ? 1.0f : memory.confidence;
        const auto groups = plan.fire ? firered_speech(pcm.data(), audible)
                          : plan.ten ? ten_speech(pcm.data(), audible)
                                     : std::vector<SpeechSpan>{{0, plan.duration_ms}};
        for (const auto group : groups) {
            // Give the recognizer consonant context without displaying text
            // before the detected onset. Never read language look-ahead.
            const auto offset = std::max<int64_t>(0, group.start - 320);
            const auto end = std::min<size_t>(audible, (group.end + 320) * rate / 1000);
            std::vector<float> speech(pcm.begin() + offset * rate / 1000, pcm.begin() + end);
            if (speech.size() < rate) speech.resize(rate, 0);
            params.duration_ms = (plan.ten || plan.fire) ? static_cast<int>(speech.size() * 1000 / rate) : plan.duration_ms;
            check(whisper_full(context, params, speech.data(), static_cast<int>(speech.size())),
                "Speech recognition failed");
            for (int i = 0; i < whisper_full_n_segments(context); ++i) {
                SpeechSpan cue{
                    std::max(group.start, offset + whisper_full_get_segment_t0(context, i) * 10),
                    std::min(group.end, offset + whisper_full_get_segment_t1(context, i) * 10)};
                if (plan.vad) cue = align_to_speech(context, cue);
                if (cue.end > cue.start) response["segments"].push_back({{"start_ms", plan.position + cue.start},
                    {"end_ms", plan.position + cue.end}, {"text", whisper_full_get_segment_text(context, i)}});
            }
        }
        response["timings"]["asr_ms"] = milliseconds(started);
    }
    memory.start = plan.position; memory.end = plan.position + plan.duration_ms;
    return {std::move(response), std::move(memory)};
}

// The GGUF recognizers take one audio file per request and do not return
// word times. Keep timestamps on the original media timeline, and send only
// voice regions over the private pipe. No temporary audio files.
static json speech_audio(const json& request) {
    const auto started = Clock::now();
    bool reused = false, resumed = false;
    const auto pcm = decode(request, &reused, &resumed);
    const auto decode_ms = milliseconds(started);
    const int64_t base = std::max<int64_t>(0, request.value("start_ms", int64_t(0)));
    const int64_t duration = static_cast<int64_t>(pcm.size()) * 1000 / rate;
    const auto engine = request.value("vad_engine", std::string("silero"));
    std::vector<SpeechSpan> groups;
    if (duration >= 25) {
        if (engine == "fireRed") groups = firered_speech(pcm.data(), pcm.size());
        else if (engine == "ten") groups = ten_speech(pcm.data(), pcm.size());
        else if (engine == "silero") {
            const auto path = request.at("vad_model").get<std::string>();
            static std::unique_ptr<whisper_vad_context, decltype(&whisper_vad_free)> detector(nullptr, whisper_vad_free);
            if (!detector) {
                auto options = whisper_vad_default_context_params();
                options.use_gpu = false;
                detector.reset(whisper_vad_init_from_file_with_params(path.c_str(), options));
                if (!detector) throw std::runtime_error("Could not load Silero VAD");
            }
            auto params = whisper_vad_default_params();
            params.min_silence_duration_ms = 500;
            params.speech_pad_ms = 0;
            std::unique_ptr<whisper_vad_segments, decltype(&whisper_vad_free_segments)> spans(
                whisper_vad_segments_from_samples(detector.get(), params, pcm.data(), static_cast<int>(pcm.size())),
                whisper_vad_free_segments);
            if (!spans) throw std::runtime_error("Silero speech detection failed");
            for (int i = 0; i < whisper_vad_segments_n_segments(spans.get()); ++i) {
                groups.push_back({std::llround(10 * whisper_vad_segments_get_segment_t0(spans.get(), i)),
                                  std::llround(10 * whisper_vad_segments_get_segment_t1(spans.get(), i))});
            }
        } else throw std::runtime_error("Unknown speech detector");
    }
    json segments = json::array();
    for (const auto& group : groups) {
        const auto from = std::clamp<int64_t>(group.start, 0, duration);
        const auto to = std::clamp<int64_t>(group.end, from, duration);
        if (to <= from) continue;
        const auto begin = std::max<int64_t>(0, from - 120) * rate / 1000;
        const auto end = std::min<int64_t>(duration, to + 120) * rate / 1000;
        std::vector<uint8_t> bytes;
        bytes.reserve((end - begin) * 2);
        for (auto i = begin; i < end; ++i) {
            const auto sample = static_cast<uint16_t>(static_cast<int16_t>(
                std::clamp(pcm[i] * 32768.f, -32768.f, 32767.f)));
            bytes.push_back(static_cast<uint8_t>(sample));
            bytes.push_back(static_cast<uint8_t>(sample >> 8));
        }
        const int size = static_cast<int>(bytes.size());
        std::vector<char> encoded(AV_BASE64_SIZE(size));
        if (!av_base64_encode(encoded.data(), static_cast<int>(encoded.size()), bytes.data(), size))
            throw std::runtime_error("Speech encoding failed");
        segments.push_back({{"start_ms", base + from}, {"end_ms", base + to}, {"pcm", encoded.data()}});
    }
    return {{"segments", std::move(segments)}, {"audio_ms", duration}, {"vad_engine", engine},
        {"timings", {{"decode_ms", decode_ms}, {"detect_ms", milliseconds(started) - decode_ms}}}};
}

int main() {
#ifdef _WIN32
    SetPriorityClass(GetCurrentProcess(), BELOW_NORMAL_PRIORITY_CLASS);
#else
    setpriority(PRIO_PROCESS, 0, 5);
#endif
#ifdef _WIN32
    _setmode(_fileno(stdin), _O_BINARY); _setmode(_fileno(stdout), _O_BINARY);
#endif
    av_log_set_level(AV_LOG_ERROR);
    avformat_network_init();
    std::unique_ptr<whisper_context, decltype(&whisper_free)> ctx(nullptr, whisper_free);
    std::shared_ptr<whisper_context> startup_cpu;
    std::atomic<bool> gpu_ready{true};
    std::atomic<int64_t> gpu_warmup_us{0};
    // Destruction joins the warm-up before releasing either captured object.
    std::future<void> gpu_warmup;
    std::string model_path;
    bool accelerated = false;
    LanguageMemory remembered;
    std::shared_ptr<std::atomic<bool>> startup_cancel;
    std::future<Transcription> startup_task;
    std::string line;
    while (std::getline(std::cin, line)) {
        json response; int id = 0;
        try {
            if (line.size() > 1024 * 1024) throw std::runtime_error("Request too large");
            const auto request = json::parse(line); id = request.at("id").get<int>();
            const auto command = request.at("command").get<std::string>();
            if (command == "init") {
                const auto started = Clock::now();
                if (startup_task.valid()) {
                    if (startup_cancel) startup_cancel->store(true);
                    try { startup_task.get(); } catch (...) {}
                }
                if (gpu_warmup.valid()) gpu_warmup.get();
                std::atomic_store(&startup_cpu, std::shared_ptr<whisper_context>());
                model_path = request.at("model").get<std::string>();
                // Validate VAD weights once; a missing or broken file only
                // disables VAD, never recognition itself.
                vad_model.clear();
                const auto vad_path = request.value("vad_model", std::string());
                if (!vad_path.empty()) {
                    auto vad_params = whisper_vad_default_context_params();
                    vad_params.use_gpu = false;
                    if (auto* vad = whisper_vad_init_from_file_with_params(vad_path.c_str(), vad_params)) {
                        whisper_vad_free(vad);
                        vad_model = vad_path;
                    } else {
                        std::cerr << "VAD model could not be loaded; recognizing without VAD" << std::endl;
                    }
                }
                const bool use_gpu = request.value("gpu", true);
                ctx.reset(load_model(model_path, use_gpu));
                accelerated = use_gpu && (ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU) ||
                    ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_IGPU));
                if (accelerated) {
                    // Context creation can take a backend-global lock. Prepare
                    // the bounded CPU bridge BEFORE GPU shader compilation;
                    // creating it concurrently can block behind the driver.
                    if (whisper_model_n_audio_layer(ctx.get()) <= 12) {
                        std::atomic_store(&startup_cpu,
                            std::shared_ptr<whisper_context>(load_model(model_path, false), whisper_free));
                    }
                    gpu_ready.store(false, std::memory_order_release);
                    gpu_warmup_us.store(0);
                    const auto warmup_started = Clock::now();
                    int warmup_delay = 0;
#ifdef CB_SUBTITLE_TEST_HOOKS
                    warmup_delay = std::clamp(request.value("test_warmup_delay_ms", 0), 0, 10000);
#endif
                    gpu_warmup = std::async(std::launch::async, [context = ctx.get(), &startup_cpu, &gpu_ready, &gpu_warmup_us, warmup_started, warmup_delay]() {
                        try {
                            if (warmup_delay > 0) std::this_thread::sleep_for(std::chrono::milliseconds(warmup_delay));
                            warm_gpu(context);
                            std::atomic_store(&startup_cpu, std::shared_ptr<whisper_context>());
                        } catch (...) {
                            gpu_ready.store(true, std::memory_order_release);
                            throw;
                        }
                        gpu_warmup_us.store(std::chrono::duration_cast<std::chrono::microseconds>(Clock::now() - warmup_started).count());
                        gpu_ready.store(true, std::memory_order_release);
                    });
                }
                remembered = {};
                response = {{"protocol", 1}, {"ready", true}, {"load_ms", milliseconds(started)},
                    {"accelerated", accelerated}, {"warming", gpu_warmup.valid()}, {"vad", !vad_model.empty()}};
#ifdef CB_SUBTITLE_TEST_HOOKS
                response["test_hooks"] = true;
#endif
            } else if (command == "speech_audio") {
                response = speech_audio(request);
            } else if (command == "decode") {
                // Also available without a model for decoder/timeline validation.
                response = decode_response(request);
            } else if (command == "release") {
                release_input();
                remembered = {};
                response = {{"released", true}};
            } else if (command == "transcribe") {
                if (!ctx) throw std::runtime_error("Speech model is not initialized");
                if (startup_task.valid() && startup_task.wait_for(std::chrono::milliseconds(0)) == std::future_status::ready) {
                    try { startup_task.get(); } catch (...) {} // Discard a cancelled CPU loser.
                }
                auto normalized = remembered;
                const auto plan = language_plan(request, normalized);
                auto decode_request = request;
                if (plan.detect) decode_request["duration_ms"] = 30000;
                const auto decode_started = Clock::now();
                bool reused = false, resumed = false;
                auto pcm = std::make_shared<const std::vector<float>>(decode(decode_request, &reused, &resumed));
                const double decode_ms = milliseconds(decode_started);
                Transcription result;
                bool cpu_won = false;
                if (gpu_warmup.valid() &&
                    gpu_warmup.wait_for(std::chrono::milliseconds(100)) != std::future_status::ready &&
                    whisper_model_n_audio_layer(ctx.get()) <= 12) {
                    auto cpu = std::atomic_load(&startup_cpu);
                    if (cpu) {
                        startup_cancel = std::make_shared<std::atomic<bool>>(false);
                        startup_task = std::async(std::launch::async,
                            [held = std::move(cpu), pcm, plan, normalized, cancel = startup_cancel]() mutable {
                                // Drop the captured model when work ends, even if
                                // nobody polls this losing future while paused.
                                auto context = std::move(held);
                                return transcribe(context.get(), plan, normalized, *pcm, cancel.get());
                            });
                        while (true) {
                            if (startup_task.wait_for(std::chrono::milliseconds(0)) == std::future_status::ready) {
                                result = startup_task.get(); cpu_won = true; break;
                            }
                            if (gpu_warmup.wait_for(std::chrono::milliseconds(0)) == std::future_status::ready) {
                                gpu_warmup.get(); startup_cancel->store(true);
                                // Do not wait for an uninterruptible CPU kernel
                                // before showing the already-ready GPU result.
                                result = transcribe(ctx.get(), plan, normalized, *pcm); break;
                            }
                            std::this_thread::sleep_for(std::chrono::milliseconds(2));
                        }
                    } else {
                        gpu_warmup.get(); result = transcribe(ctx.get(), plan, normalized, *pcm);
                    }
                } else {
                    if (gpu_warmup.valid()) gpu_warmup.get();
                    result = transcribe(ctx.get(), plan, normalized, *pcm);
                }
                remembered = std::move(result.memory);
                response = std::move(result.response);
                response["timings"]["decode_ms"] = decode_ms;
                response["reused_input"] = reused;
                response["resumed_read"] = resumed;
                response["backend"] = cpu_won ? "cpu-startup" : accelerated ? "gpu" : "cpu";
                response["gpu_warmup_ms"] = gpu_warmup_us.load() / 1000.0;
            } else throw std::runtime_error("Unknown command");
            response["id"] = id;
        } catch (const std::exception& e) { response = {{"id", id}, {"error", e.what()}}; }
        std::cout << response.dump(-1, ' ', false, json::error_handler_t::replace) << std::endl;
    }
    return 0;
}
#endif
