// FP32 inference for the pinned FireRedTeam non-streaming DFSMN checkpoint.
// Architecture: FireRedTeam/FireRedVAD, fireredvad/core/detect_model.py.
#include "firered.h"
#include "frontend/fbank.h"
#include <algorithm>

namespace {
#include "firered_weights.inc"
using Matrix = std::vector<float>;

// pack_firered.py transposes linear weights so the innermost loop runs
// over independent channels. Intermediate activations are request-local.
template<int In, int Out>
Matrix linear(const Matrix& input, const float* matrix, const float* bias) {
    const size_t frames = input.size() / In;
    Matrix result(frames * Out);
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
    for (int delta = -19; delta <= 20; ++delta) {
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
