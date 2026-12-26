# Disegna l'icona di Orbit (control/cachywin-control/assets/orbit.ico): un pianeta e la sua orbita, verde acqua su fondo scuro.
param([string]$Out = "$PSScriptRoot\..\control\cachywin-control\assets\orbit.ico")
Add-Type -AssemblyName System.Drawing
$pngs = foreach ($n in 16, 24, 32, 48, 64, 128, 256) {
  $b = New-Object Drawing.Bitmap $n, $n
  $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'; $g.ScaleTransform($n / 256, $n / 256)
  $p = New-Object Drawing.Drawing2D.GraphicsPath
  foreach ($c in @(8, 8, 180), @(136, 8, 270), @(136, 136, 0), @(8, 136, 90)) { $p.AddArc($c[0], $c[1], 112, 112, $c[2], 90) }; $p.CloseFigure()
  $g.FillPath((New-Object Drawing.Drawing2D.LinearGradientBrush ([Drawing.Point]::new(0, 0)), ([Drawing.Point]::new(256, 256)), ([Drawing.Color]::FromArgb(28, 40, 52)), ([Drawing.Color]::FromArgb(11, 16, 22))), $p)
  $teal = [Drawing.Color]::FromArgb(45, 212, 191); $w = if ($n -le 32) { 20 } else { 13 }
  $g.TranslateTransform(128, 128); $g.RotateTransform(-28)
  $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(150, 226, 240, 245)), $w
  $g.DrawArc($pen, -98, -40, 196, 80, 180, 180)          # meta' dietro
  $g.FillEllipse((New-Object Drawing.Drawing2D.LinearGradientBrush ([Drawing.Point]::new(-56, -56)), ([Drawing.Point]::new(56, 56)), $teal, ([Drawing.Color]::FromArgb(14, 116, 144))), -52, -52, 104, 104)
  $pen.Color = [Drawing.Color]::FromArgb(240, 246, 250)
  $g.DrawArc($pen, -98, -40, 196, 80, 0, 180)            # meta' davanti
  $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(96, 165, 250))), 68, 8, 38, 38)
  $m = New-Object IO.MemoryStream; $b.Save($m, 'Png'); , $m.ToArray()
}
$o = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $o
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$pngs.Count); $at = 6 + 16 * $pngs.Count; $i = 0
foreach ($n in 16, 24, 32, 48, 64, 128, 256) { $w.Write([byte]($n % 256)); $w.Write([byte]($n % 256)); $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$at); $at += $pngs[$i].Length; $i++ }
$pngs | ForEach-Object { $w.Write([byte[]]$_) }
[IO.File]::WriteAllBytes([IO.Path]::GetFullPath($Out), $o.ToArray())
[IO.File]::WriteAllBytes("$env:TEMP\orbit.png", $pngs[-1])
