# Renders the VR surroundings (windows/vr_mode/environment.cpp) with the
# scene probe and saves the preview pictures the surroundings picker shows
# (cb_file_manager/assets/images/vr_surroundings/<LinkVrEnvironment name>.jpg).
# Passthrough is the real room, which no probe can render: it gets a drawing.
# Run it after changing a scene or adding one. Needs a Windows build with VR
# mode and its textures (just fetch-vr-textures, then
# `flutter build windows --release`, or the Debug exe via -Exe).
param(
    [string]$Exe = "$PSScriptRoot\..\cb_file_manager\build\windows\x64\runner\Release\cb_file_hub.exe",
    [int]$Width = 480,
    [int]$Quality = 80
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# Same order as LinkVrEnvironment (lib/services/quest/link_vr_settings.dart)
# and Environment (windows/vr_mode/layout.h).
$names = 'none', 'cinema', 'space', 'sunset', 'studio', 'aurora', 'city', 'beach', 'light', 'passthrough'

$exe = (Resolve-Path $Exe).Path
$out = Join-Path $PSScriptRoot '..\cb_file_manager\assets\images\vr_surroundings'
New-Item -ItemType Directory -Force $out | Out-Null
$work = Join-Path ([IO.Path]::GetTempPath()) "cb_vr_previews_$PID"
New-Item -ItemType Directory -Force $work | Out-Null

$jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$params = New-Object Drawing.Imaging.EncoderParameters 1
$params.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]$Quality)

# A line drawing of a living room seen through the headset's cameras.
function Save-PassthroughPreview([string]$Target) {
    $w = 480; $h = 338
    $bitmap = New-Object Drawing.Bitmap $w, $h
    $g = [Drawing.Graphics]::FromImage($bitmap)
    $g.SmoothingMode = 'AntiAlias'
    $fill = { param($color, [Drawing.PointF[]]$points)
        $brush = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($color))
        $g.FillPolygon($brush, $points); $brush.Dispose() }
    $at = { param($x, $y) New-Object Drawing.PointF $x, $y }
    # Ceiling, side walls, back wall, floor.
    & $fill '#8FA0AB' @((& $at 0 0), (& $at $w 0), (& $at 370 70), (& $at 110 70))
    & $fill '#6F818D' @((& $at 0 0), (& $at 110 70), (& $at 110 215), (& $at 0 300))
    & $fill '#667884' @((& $at $w 0), (& $at 370 70), (& $at 370 215), (& $at $w 300))
    & $fill '#7C8F9B' @((& $at 110 70), (& $at 370 70), (& $at 370 215), (& $at 110 215))
    & $fill '#54636D' @((& $at 110 215), (& $at 370 215), (& $at $w 300), (& $at $w $h), (& $at 0 $h), (& $at 0 300))
    # Window, with its light on the floor.
    & $fill '#DCEBF2' @((& $at 140 92), (& $at 210 92), (& $at 210 165), (& $at 140 165))
    & $fill '#687983' @((& $at 150 222), (& $at 215 222), (& $at 225 258), (& $at 130 258))
    $line = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml('#EAF2F6')), 3
    $line.LineJoin = 'Round'; $line.StartCap = 'Round'; $line.EndCap = 'Round'
    $g.DrawRectangle($line, 140, 92, 70, 73)
    $g.DrawLine($line, 175, 92, 175, 165)
    $g.DrawLine($line, 140, 128, 210, 128)
    # Edges of the room.
    $g.DrawRectangle($line, 110, 70, 260, 145)
    $g.DrawLine($line, 0, 0, 110, 70); $g.DrawLine($line, $w, 0, 370, 70)
    $g.DrawLine($line, 0, 300, 110, 215); $g.DrawLine($line, $w, 300, 370, 215)
    # Sofa and floor lamp.
    & $fill '#3F4C55' @((& $at 235 165), (& $at 345 165), (& $at 345 240), (& $at 235 240))
    $g.DrawRectangle($line, 235, 165, 110, 42)
    $g.DrawRectangle($line, 224, 190, 18, 50); $g.DrawRectangle($line, 338, 190, 18, 50)
    $g.DrawRectangle($line, 242, 207, 96, 33); $g.DrawLine($line, 290, 207, 290, 240)
    $g.DrawLine($line, 75, 150, 75, 268); $g.DrawLine($line, 57, 268, 93, 268)
    & $fill '#F3D9A0' @((& $at 60 118), (& $at 90 118), (& $at 102 152), (& $at 48 152))
    $g.DrawPolygon($line, [Drawing.PointF[]]@((& $at 60 118), (& $at 90 118), (& $at 102 152), (& $at 48 152)))
    $line.Dispose(); $g.Dispose()
    $bitmap.Save($Target, $jpeg, $params)
    $bitmap.Dispose()
}

# --vr runs as given only when the app started it (see the doc).
$env:CB_FILE_HUB_VR_FROM_APP = '1'
try {
    for ($i = 0; $i -lt $names.Count; $i++) {
        if ($names[$i] -eq 'passthrough') {
            $target = Join-Path $out 'passthrough.jpg'
            Save-PassthroughPreview $target
            '{0,-8} {1,6:N0} bytes' -f $names[$i], (Get-Item $target).Length
            continue
        }
        $log = Join-Path $work 'probe.log'
        $p = Start-Process $exe -ArgumentList @('--vr', '--probe-scene', "$i", '--probe-beam', '0', '--log', "`"$log`"") `
            -WorkingDirectory (Split-Path $exe) -PassThru -Wait
        if ($p.ExitCode -ne 0) { throw "scene ${i}: probe exit $($p.ExitCode), see $log" }
        $source = [Drawing.Image]::FromFile("$log.scene$i.bmp")
        try {
            $height = [int][Math]::Round($source.Height * $Width / $source.Width)
            $bitmap = New-Object Drawing.Bitmap $Width, $height
            $g = [Drawing.Graphics]::FromImage($bitmap)
            $g.InterpolationMode = 'HighQualityBicubic'
            $g.DrawImage($source, 0, 0, $Width, $height)
            $g.Dispose()
            $target = Join-Path $out "$($names[$i]).jpg"
            $bitmap.Save($target, $jpeg, $params)
            $bitmap.Dispose()
            '{0,-8} {1,6:N0} bytes' -f $names[$i], (Get-Item $target).Length
        } finally {
            $source.Dispose()
        }
    }
} finally {
    Remove-Item Env:CB_FILE_HUB_VR_FROM_APP -ErrorAction SilentlyContinue
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
