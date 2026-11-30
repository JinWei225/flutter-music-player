# Writes windows/runner/resources/app_icon.ico: the same tile make_icons.py
# draws for the other platforms (dark Sleeve tile, rounded corners, and
# Mewsic's orange cat-head mark), without needing Python or Flutter.
#
#   powershell -File packaging\make_icon_windows.ps1
#
# Keep colours and geometry in step with packaging/make_icons.py and
# _MarkPainter in lib/ui/widgets/sleeve_widgets.dart.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$markColor = [System.Drawing.Color]::FromArgb(255, 138, 91)  # #FF8A5B
$top = [System.Drawing.Color]::FromArgb(32, 30, 40)          # #201E28
$bottom = [System.Drawing.Color]::FromArgb(20, 19, 25)       # #141319
$sizes = 16, 24, 32, 48, 64, 128, 256

function New-Tile([int]$size) {
  # Supersampled, then scaled down, so the corners and mark stay clean.
  $scale = if ($size -le 128) { 4 } else { 2 }
  $s = $size * $scale
  $big = New-Object System.Drawing.Bitmap $s, $s, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($big)
  $g.SmoothingMode = 'AntiAlias'

  $r = [int]($s * 0.22)
  $d = $r * 2
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $path.AddArc(0, 0, $d, $d, 180, 90)
  $path.AddArc($s - $d, 0, $d, $d, 270, 90)
  $path.AddArc($s - $d, $s - $d, $d, $d, 0, 90)
  $path.AddArc(0, $s - $d, $d, $d, 90, 90)
  $path.CloseFigure()

  $rect = New-Object System.Drawing.Rectangle 0, 0, $s, $s
  $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $top, $bottom, 90
  $g.FillPath($brush, $path)

  # Cat-head "m" mark on the 32-unit grid, scaled to 74% of the tile.
  $unit = ([single]($s * 0.74)) / 32.0
  $ox = ($s - 32.0 * $unit) / 2.0
  $oy = ($s - 32.0 * $unit) / 2.0 + 0.5 * $unit

  $pts = [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF ($ox + 5.0 * $unit), ($oy + 27.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 5.0 * $unit), ($oy + 9.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 10.0 * $unit), ($oy + 4.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 14.0 * $unit), ($oy + 10.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 18.0 * $unit), ($oy + 10.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 22.0 * $unit), ($oy + 4.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 27.0 * $unit), ($oy + 9.0 * $unit)),
    (New-Object System.Drawing.PointF ($ox + 27.0 * $unit), ($oy + 27.0 * $unit))
  )
  $pen = New-Object System.Drawing.Pen $markColor, ([single](3.0 * $unit))
  $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
  $g.DrawLines($pen, $pts)

  $eyeBrush = New-Object System.Drawing.SolidBrush $markColor
  $eyeR = [single](1.8 * $unit)
  $eyeD = $eyeR * 2
  $g.FillEllipse($eyeBrush, ($ox + 12.0 * $unit - $eyeR), ($oy + 17.0 * $unit - $eyeR), $eyeD, $eyeD)
  $g.FillEllipse($eyeBrush, ($ox + 20.0 * $unit - $eyeR), ($oy + 17.0 * $unit - $eyeR), $eyeD, $eyeD)

  $pen.Dispose(); $eyeBrush.Dispose(); $brush.Dispose(); $path.Dispose(); $g.Dispose()

  $out = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $og = [System.Drawing.Graphics]::FromImage($out)
  $og.InterpolationMode = 'HighQualityBicubic'
  $og.PixelOffsetMode = 'HighQuality'
  $og.DrawImage($big, 0, 0, $size, $size)
  $og.Dispose(); $big.Dispose()
  return $out
}

$pngs = foreach ($size in $sizes) {
  $bmp = New-Tile $size
  $ms = New-Object System.IO.MemoryStream
  $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
  if ($size -eq 256) { $bmp.Save((Join-Path $env:TEMP 'mewsic-icon-preview.png'), [System.Drawing.Imaging.ImageFormat]::Png) }
  $bmp.Dispose()
  , @{ Size = $size; Bytes = $ms.ToArray() }
}

# .ico: a header, one 16-byte entry per image, then the PNG data itself.
$dest = Join-Path (Split-Path $PSScriptRoot) 'windows\runner\resources\app_icon.ico'
$stream = [System.IO.File]::Create($dest)
$w = New-Object System.IO.BinaryWriter $stream
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$pngs.Count)
$offset = 6 + 16 * $pngs.Count
foreach ($p in $pngs) {
  $dim = if ($p.Size -ge 256) { 0 } else { $p.Size }
  $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
  $w.Write([uint16]1); $w.Write([uint16]32)
  $w.Write([uint32]$p.Bytes.Length); $w.Write([uint32]$offset)
  $offset += $p.Bytes.Length
}
foreach ($p in $pngs) { $w.Write($p.Bytes) }
$w.Dispose()
"wrote $dest ($($pngs.Count) sizes)"
