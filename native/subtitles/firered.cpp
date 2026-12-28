// FP32 inference for the pinned FireRedTeam non-streaming DFSMN checkpoint.
// Architecture: FireRedTeam/FireRedVAD, fireredvad/core/detect_model.py.
#include "firered.h"
#include "frontend/fbank.h"
#include <algorithm>
#if defined(_M_X64) || defined(__x86_64__)
#define CB_FIRERED_AVX2
#include <immintrin.h>
#ifdef _MSC_VER
#include <intrin.h>
#define CB_AVX2
#else
#define CB_AVX2 __attribute__((target("avx2,fma")))
#endif
#endif

namespace {
#include "firered_weights.inc"
using Matrix = std::vector<float>;

#ifdef CB_FIRERED_AVX2
// The helper targets baseline x64, so these loops are chosen at run time. They
// add the same terms in the same order as the portable loops below.
bool has_avx2() {
#ifdef _MSC_VER
    int id[4]{};
    __cpuid(id, 0);
    if (id[0] < 7) return false;
    __cpuid(id, 1);
    constexpr int fma = 1 << 12, osxsave = 1 << 27;
    if ((id[2] & fma) == 0 || (id[2] & osxsave) == 0 || (_xgetbv(0) & 6) != 6) return false;
    __cpuidex(id, 7, 0);
    return (id[1] & (1 << 5)) != 0;
#else
    __builtin_cpu_init();
    return __builtin_cpu_supports("avx2") && __builtin_cpu_supports("fma");
#endif
}
const bool use_avx2 = has_avx2();

CB_AVX2 void linear_avx2(const float* input, size_t frames, int in, int out,
                         const float* matrix, const float* bias, float* result) {
    alignas(32) float panel[256 * 16];
    const __m256 zero = _mm256_setzero_ps();
    for (int j = 0; j < out; j += 16) {
        // Sixteen outputs at a time, contiguous, so the weights stay in L1.
        for (int k = 0; k < in; ++k) std::copy_n(matrix + k * out + j, 16, panel + k * 16);
        const __m256 low = bias ? _mm256_loadu_ps(bias + j) : zero;
        const __m256 high = bias ? _mm256_loadu_ps(bias + j + 8) : zero;
        size_t t = 0;
        for (; t + 4 <= frames; t += 4) {
            const float* x = input + t * in;
            __m256 a0 = low, a1 = low, a2 = low, a3 = low;
            __m256 b0 = high, b1 = high, b2 = high, b3 = high;
            for (int k = 0; k < in; ++k) {
                const __m256 p = _mm256_load_ps(panel + k * 16), q = _mm256_load_ps(panel + k * 16 + 8);
                __m256 v = _mm256_broadcast_ss(x + k);
                a0 = _mm256_fmadd_ps(v, p, a0); b0 = _mm256_fmadd_ps(v, q, b0);
                v = _mm256_broadcast_ss(x + in + k);
                a1 = _mm256_fmadd_ps(v, p, a1); b1 = _mm256_fmadd_ps(v, q, b1);
                v = _mm256_broadcast_ss(x + 2 * in + k);
                a2 = _mm256_fmadd_ps(v, p, a2); b2 = _mm256_fmadd_ps(v, q, b2);
                v = _mm256_broadcast_ss(x + 3 * in + k);
                a3 = _mm256_fmadd_ps(v, p, a3); b3 = _mm256_fmadd_ps(v, q, b3);
            }
            if (bias) {
                a0 = _mm256_max_ps(a0, zero); a1 = _mm256_max_ps(a1, zero);
                a2 = _mm256_max_ps(a2, zero); a3 = _mm256_max_ps(a3, zero);
                b0 = _mm256_max_ps(b0, zero); b1 = _mm256_max_ps(b1, zero);
                b2 = _mm256_max_ps(b2, zero); b3 = _mm256_max_ps(b3, zero);
            }
            float* y = result + t * out + j;
            _mm256_storeu_ps(y, a0); _mm256_storeu_ps(y + 8, b0);
            _mm256_storeu_ps(y + out, a1); _mm256_storeu_ps(y + out + 8, b1);
            _mm256_storeu_ps(y + 2 * out, a2); _mm256_storeu_ps(y + 2 * out + 8, b2);
            _mm256_storeu_ps(y + 3 * out, a3); _mm256_storeu_ps(y + 3 * out + 8, b3);
        }
        for (; t < frames; ++t) {
            __m256 a = low, b = high;
            for (int k = 0; k < in; ++k) {
                const __m256 v = _mm256_broadcast_ss(input + t * in + k);
                a = _mm256_fmadd_ps(v, _mm256_load_ps(panel + k * 16), a);
                b = _mm256_fmadd_ps(v, _mm256_load_ps(panel + k * 16 + 8), b);
            }
            if (bias) { a = _mm256_max_ps(a, zero); b = _mm256_max_ps(b, zero); }
            _mm256_storeu_ps(result + t * out + j, a);
            _mm256_storeu_ps(result + t * out + j + 8, b);
        }
    }
    _mm256_zeroupper();
}

CB_AVX2 void memory_avx2(const float* projection, int frames, const float* past,
                         const float* future, float* result) {
    constexpr int channels = 128;
    for (int t = 0; t < frames; ++t) {
        const int first = std::max(-19, -t), last = std::min(20, frames - 1 - t);
        for (int j = 0; j < channels; j += 32) {
            float* y = result + t * channels + j;
            __m256 a = _mm256_loadu_ps(y), b = _mm256_loadu_ps(y + 8);
            __m256 c = _mm256_loadu_ps(y + 16), d = _mm256_loadu_ps(y + 24);
            for (int delta = first; delta <= last; ++delta) {
                const float* f = (delta <= 0 ? past + (delta + 19) * channels
                                             : future + (delta - 1) * channels) + j;
                const float* x = projection + (t + delta) * channels + j;
                a = _mm256_fmadd_ps(_mm256_loadu_ps(x), _mm256_loadu_ps(f), a);
                b = _mm256_fmadd_ps(_mm256_loadu_ps(x + 8), _mm256_loadu_ps(f + 8), b);
                c = _mm256_fmadd_ps(_mm256_loadu_ps(x + 16), _mm256_loadu_ps(f + 16), c);
                d = _mm256_fmadd_ps(_mm256_loadu_ps(x + 24), _mm256_loadu_ps(f + 24), d);
            }
            _mm256_storeu_ps(y, a); _mm256_storeu_ps(y + 8, b);
            _mm256_storeu_ps(y + 16, c); _mm256_storeu_ps(y + 24, d);
        }
    }
    _mm256_zeroupper();
}
#endif

// pack_firered.py transposes linear weights so the innermost loop runs
// over independent channels. Intermediate activations are request-local.
template<int In, int Out>
Matrix linear(const Matrix& input, const float* matrix, const float* bias) {
    const size_t frames = input.size() / In;
    Matrix result(frames * Out);
#ifdef CB_FIRERED_AVX2
    static_assert(In <= 256 && Out % 16 == 0);
    if (use_avx2) {
        linear_avx2(input.data(), frames, In, Out, matrix, bias, result.data());
        return result;
    }
#endif
    for (size_t t = 0; t < frames; ++t) {
        float* y = result.data() + t * Out;
        if (bias) std::copy_n(bias, Out, y);
        for (int k = 0; k < In; ++k) {
            const float x = input[t * In + k];
            const float* row = matrix + k * Out;
            for (int j = 0; j < Out; ++j) y[j] += x * row[j];
        }
        if (bias) {
            for (int j = 0; j < Out; ++j) y[j] = std::max(0.f, y[j]);
        }
    }
    return result;
}

// Depthwise convolutions with zero padding. Lookback includes the current
// frame, lookahead starts at t+1. Residual connections start at block two.
Matrix memory(const Matrix& projection, const Matrix& residual,
              const float* past, const float* future) {
    constexpr int channels = 128;
    const int frames = static_cast<int>(projection.size() / channels);
    Matrix result = projection;
    int delta = -19;
#ifdef CB_FIRERED_AVX2
    if (use_avx2) {
        memory_avx2(projection.data(), frames, past, future, result.data());
        delta = 21;
    }
#endif
    for (; delta <= 20; ++delta) {
        const float* filter = delta <= 0 ? past + (delta + 19) * channels
                                         : future + (delta - 1) * channels;
        for (int t = std::max(0, -delta); t < std::min(frames, frames - delta); ++t) {
            const auto* x = projection.data() + (t + delta) * channels;
            auto* y = result.data() + t * channels;
            for (int j = 0; j < channels; ++j) y[j] += x[j] * filter[j];
        }
    }
    for (size_t i = 0; i < residual.size(); ++i) result[i] += residual[i];
    return result;
}
} // namespace

std::vector<float> firered_probabilities(const float* pcm, std::size_t count) {
    if (count < 400) return {};
    Matrix wave(count), features;
    for (size_t i = 0; i < count; ++i)
        wave[i] = std::clamp(pcm[i] * 32768.f, -32768.f, 32767.f);
    vad::Fbank frontend(80, 16000, 400, 160);
    const int frames = frontend.Compute(wave, &features);
    for (size_t i = 0; i < features.size(); ++i)
        features[i] = (features[i] - means[i % 80]) * scales[i % 80];

    auto state = memory(linear<256, 128>(linear<80, 256>(features, w0, w1), w2, w3), {}, w4, w5);
    for (int i = 6; i < 41; i += 5) {
        const auto hidden = linear<128, 256>(state, weights[i], weights[i + 1]);
        const auto projection = linear<256, 128>(hidden, weights[i + 2], nullptr);
        state = memory(projection, state, weights[i + 3], weights[i + 4]);
    }
    const auto hidden = linear<128, 256>(state, w41, w42);
    Matrix probabilities(frames);
    for (int t = 0; t < frames; ++t) {
        float logit = w44[0];
        for (int j = 0; j < 256; ++j) logit += hidden[t * 256 + j] * w43[j];
        probabilities[t] = 1.f / (1.f + std::exp(-logit));
    }
    return probabilities;
}
