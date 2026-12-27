"""Embed the pinned, non-streaming FireRedVAD weights without executing pickle."""

from pathlib import Path
import math
import struct
import sys
import zipfile


def pack(checkpoint, cmvn, destination):
    # Kaldi binary double matrix: 80 sums + count, then 80 squared sums.
    raw = cmvn.read_bytes()
    if raw[:15] != struct.pack('<5sBiBi', b'\0BDM ', 4, 2, 4, 81):
        raise ValueError('Unexpected FireRedVAD normalization matrix')
    stats = struct.unpack_from('<162d', raw, 15)
    means = [s / stats[80] for s in stats[:80]]
    scales = [1 / math.sqrt(stats[81 + i] / stats[80] - m * m)
              for i, m in enumerate(means)]
    # Input and projection, two depthwise filters, seven residual blocks,
    # final dense layer and binary classifier. The CMake SHA pins this layout.
    shapes = [(256, 80), (1, 256), (128, 256), (1, 128), (128, 20), (128, 20)]
    shapes += [(256, 128), (1, 256), (128, 256), (128, 20), (128, 20)] * 7
    shapes += [(256, 128), (1, 256), (1, 256), (1, 1)]
    with zipfile.ZipFile(checkpoint) as archive, destination.open('w', encoding='ascii') as out:
        if archive.read('model.pth/byteorder') != b'little':
            raise ValueError('Unexpected byte order')

        def emit(name, values):
            out.write(f'static constexpr float {name}[] = {{\n')
            for i in range(0, len(values), 16):
                out.write(','.join(f'{x:.9e}f' for x in values[i:i + 16]) + ',\n')
            out.write('};\n')

        emit('means', means)
        emit('scales', scales)
        for i, (rows, cols) in enumerate(shapes):
            data = archive.read(f'model.pth/data/{i}')
            weights = struct.unpack(f'<{rows * cols}f', data)
            # Contiguous output channels for vectorized matrix and FIR loops.
            emit(f'w{i}', [v for col in range(cols) for v in weights[col::cols]])
        out.write('static constexpr const float* weights[] = {')
        out.write(','.join(f'w{i}' for i in range(len(shapes))) + '};\n')


if __name__ == '__main__':
    pack(*map(Path, sys.argv[1:]))
