#include <jni.h>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <memory>
#include <string>
#include <vector>
#include <nlohmann/json.hpp>
#include "whisper.h"

namespace {
struct Session {
    whisper_context *ctx = nullptr;
    std::atomic<bool> cancelled{false};
    ~Session() { if (ctx) whisper_free(ctx); }
};

// Standard UTF-8, including non-BMP characters in filenames and transcripts.
std::string bytes(JNIEnv *env, jbyteArray input) {
    std::string s(env->GetArrayLength(input), '\0');
    env->GetByteArrayRegion(input, 0, s.size(), reinterpret_cast<jbyte *>(s.data()));
    return s;
}
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_cbv_filehub_MobileWhisper_load(JNIEnv *env, jobject, jbyteArray path) {
    auto session = std::make_unique<Session>();
    auto params = whisper_context_default_params();
    params.use_gpu = false;
    session->ctx = whisper_init_from_file_with_params(bytes(env, path).c_str(), params);
    return session->ctx ? reinterpret_cast<jlong>(session.release()) : 0;
}

extern "C" JNIEXPORT void JNICALL
Java_com_cbv_filehub_MobileWhisper_cancel(JNIEnv *, jobject, jlong id) {
    reinterpret_cast<Session *>(id)->cancelled.store(true);
}

extern "C" JNIEXPORT void JNICALL
Java_com_cbv_filehub_MobileWhisper_free(JNIEnv *, jobject, jlong id) {
    delete reinterpret_cast<Session *>(id);
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_com_cbv_filehub_MobileWhisper_recognize(JNIEnv *env, jobject, jlong id,
        jfloatArray audio, jbyteArray language, jint start, jboolean translate) {
    auto &session = *reinterpret_cast<Session *>(id);
    auto *ctx = session.ctx;
    const auto lang = bytes(env, language);
    std::vector<float> pcm(env->GetArrayLength(audio));
    env->GetFloatArrayRegion(audio, 0, pcm.size(), pcm.data());
    auto result = nlohmann::json::object();
    auto &segments = result["segments"] = nlohmann::json::array();
    if (std::any_of(pcm.begin(), pcm.end(), [](float x){ return std::abs(x) > 0.002f; })) {
        auto p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        p.n_threads = 3;
        p.no_context = true;
        p.no_timestamps = false;
        p.print_progress = p.print_realtime = p.print_timestamps = false;
        p.translate = translate;
        p.language = lang.c_str();
        p.abort_callback_user_data = &session;
        p.abort_callback = [](void *s) { return static_cast<Session *>(s)->cancelled.load(); };
        if (whisper_full(ctx, p, pcm.data(), pcm.size()) || session.cancelled.load()) return nullptr;
        result["language"] = whisper_lang_str(whisper_full_lang_id(ctx));
        for (int i = 0; i < whisper_full_n_segments(ctx); ++i) {
            segments.push_back({
                {"start_ms", start + 10 * whisper_full_get_segment_t0(ctx, i)},
                {"end_ms", start + 10 * whisper_full_get_segment_t1(ctx, i)},
                {"text", whisper_full_get_segment_text(ctx, i)}
            });
        }
    }
    const auto utf8 = result.dump(-1, ' ', false, nlohmann::json::error_handler_t::replace);
    auto buffer = env->NewByteArray(utf8.size());
    if (buffer) env->SetByteArrayRegion(buffer, 0, utf8.size(),
        reinterpret_cast<const jbyte *>(utf8.data()));
    return buffer;
}
