#pragma once

#include <cstddef>
#include <vector>

// Non-streaming FireRedVAD. One speech probability per 10 ms analysis hop.
std::vector<float> firered_probabilities(const float* pcm, std::size_t count);
