# Keeps the sky of one panorama JPG for VR mode (scripts/fetch_vr_textures.sh):
# its top half, from the zenith down to the horizon, re-encoded. Windows' own
# codec (WIC), no extra tools.
param(
    [Parameter(Mandatory)] [string]$Source,
    [Parameter(Mandatory)] [string]$Target,
    [int]$Quality = 90
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase

$in = [IO.File]::OpenRead($Source)
try {
    $decoder = [Windows.Media.Imaging.JpegBitmapDecoder]::new(
        $in,
        [Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
        [Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $frame = $decoder.Frames[0]
    if ($frame.PixelWidth -ne 2 * $frame.PixelHeight) {
        throw "$Source is $($frame.PixelWidth)x$($frame.PixelHeight), not a 2:1 panorama"
    }
    $encoder = [Windows.Media.Imaging.JpegBitmapEncoder]::new()
    $encoder.QualityLevel = $Quality
    $sky = [Windows.Media.Imaging.CroppedBitmap]::new(
        $frame, [Windows.Int32Rect]::new(0, 0, $frame.PixelWidth, $frame.PixelHeight / 2))
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($sky))
    $out = [IO.File]::Create($Target)
    try { $encoder.Save($out) } finally { $out.Dispose() }
} finally {
    $in.Dispose()
}
