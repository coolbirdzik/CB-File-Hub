# Convert the pinned Poly Haven 16K Radiance files to JPEG once at build time.
# City only uses the upper hemisphere. Beach and night include the ground.
param(
    [Parameter(Mandatory)] [string]$Source,
    [Parameter(Mandatory)] [string]$Target,
    [Parameter(Mandatory)] [ValidateSet('space', 'cove', 'city')] [string]$Scene
)
$ErrorActionPreference = 'Stop'

# Windows PowerShell and System.Drawing are already present on the build host.
# Stream one RGBE scanline at a time, avoiding a 1.5 GB floating-point image.
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class VrPanorama {
    const int Width = 16384;

    static string ReadLine(BinaryReader reader) {
        string line = "";
        for (byte c; (c = reader.ReadByte()) != 10;) {
            if (line.Length > 256) throw new InvalidDataException("Invalid HDR header");
            line += (char)c;
        }
        return line.TrimEnd('\r');
    }

    static void ReadScanline(BinaryReader reader, byte[] row) {
        if (reader.ReadByte() != 2 || reader.ReadByte() != 2 ||
            (reader.ReadByte() << 8 | reader.ReadByte()) != Width)
            throw new InvalidDataException("Invalid RGBE scanline");
        // Radiance RLE stores the four channels separately, each Width bytes.
        for (int offset = 0; offset < row.Length;) {
            int code = reader.ReadByte();
            int count = code > 128 ? code - 128 : code;
            if (count == 0 || offset % Width + count > Width)
                throw new InvalidDataException("Invalid RGBE run");
            if (code > 128) {
                byte value = reader.ReadByte();
                for (int j = 0; j < count; j++) row[offset++] = value;
            } else {
                if (reader.Read(row, offset, count) != count) throw new EndOfStreamException();
                offset += count;
            }
        }
    }

    // RGBE mantissa and shared exponent form a 16-bit lookup key. Compress
    // highlights before sRGB encoding so the sky and neon lights keep colour.
    static byte[] ToneCurve(double exposure, double contrast) {
        byte[] lut = new byte[65536];
        for (int i = 256; i < lut.Length; i++) {
            double linear = (i & 255) * Math.Pow(2, (i >> 8) - 136) * exposure;
            double x = Math.Pow(linear, contrast);
            x /= 1 + x;
            double srgb = x < 0.0031308 ? 12.92 * x : 1.055 * Math.Pow(x, 1.0/2.4) - 0.055;
            lut[i] = (byte)Math.Round(255 * srgb);
        }
        return lut;
    }

    public static void Convert(string source, string target, string scene) {
        int height = scene == "city" ? 4096 : 8192;
        byte[] lut = scene == "space" ? ToneCurve(0.62, 1.45)
                   : scene == "city" ? ToneCurve(0.68, 1.08) : ToneCurve(3.4, 1.0);
        using (var reader = new BinaryReader(File.OpenRead(source)))
        using (var bitmap = new Bitmap(Width, height, PixelFormat.Format24bppRgb)) {
            if (ReadLine(reader) != "#?RADIANCE") throw new InvalidDataException(source);
            while (ReadLine(reader) != "") {}
            if (ReadLine(reader) != "-Y 8192 +X 16384") throw new InvalidDataException(source);
            var pixels = bitmap.LockBits(new Rectangle(0, 0, Width, height),
                ImageLockMode.WriteOnly, bitmap.PixelFormat);
            try {
                var row = new byte[Width * 4];
                var bgr = new byte[Width * 3];
                for (int y = 0; y < height; y++) {
                    ReadScanline(reader, row);
                    for (int x = 0; x < Width; x++) {
                        int e = row[Width * 3 + x] << 8;
                        bgr[3*x] = lut[e + row[Width * 2 + x]];
                        bgr[3*x + 1] = lut[e + row[Width + x]];
                        bgr[3*x + 2] = lut[e + row[x]];
                    }
                    Marshal.Copy(bgr, 0, pixels.Scan0 + y * pixels.Stride, bgr.Length);
                }
            } finally { bitmap.UnlockBits(pixels); }
            var jpeg = Array.Find(ImageCodecInfo.GetImageEncoders(), c => c.MimeType == "image/jpeg");
            using (var options = new EncoderParameters(1)) {
                options.Param[0] = new EncoderParameter(Encoder.Quality, 95L);
                bitmap.Save(target, jpeg, options);
            }
        }
    }
}
'@
[VrPanorama]::Convert($Source, $Target, $Scene)
