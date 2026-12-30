# Native SD reference silhouettes, paths/facets rendered at 6x, not a resampling filter.
# HUD cube and trophy reuse the project's original approved resource/badge art.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$Root=Split-Path $PSScriptRoot -Parent
$Scale=6
function C([string]$hex) { [Drawing.ColorTranslator]::FromHtml($hex) }
function P([float]$x,[float]$y) { [Drawing.PointF]::new($x,$y) }
function Poly([float[]]$xy) {
    $out=[Collections.Generic.List[Drawing.PointF]]::new()
    for($i=0;$i -lt $xy.Count;$i+=2){$out.Add((P $xy[$i] $xy[$i+1]))}
    return ,$out.ToArray()
}
function Canvas([int]$w,[int]$h,[int]$s=$Scale) {
    $b=[Drawing.Bitmap]::new($w*$s,$h*$s,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g=[Drawing.Graphics]::FromImage($b)
    $g.Clear([Drawing.Color]::Transparent)
    $g.SmoothingMode=[Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.ScaleTransform($s,$s)
    return @{b=$b;g=$g}
}
function Save($ctx,[string]$relative) {
    $ctx.g.Dispose()
    $ctx.b.Save((Join-Path $Root $relative),[Drawing.Imaging.ImageFormat]::Png)
    $ctx.b.Dispose()
}
function FillPoly($g,[float[]]$xy,[string]$color) {
    $b=[Drawing.SolidBrush]::new((C $color));$g.FillPolygon($b,(Poly $xy));$b.Dispose()
}
function Rect($g,[float]$x,[float]$y,[float]$w,[float]$h,[string]$color) {
    $b=[Drawing.SolidBrush]::new((C $color))
    $g.FillRectangle($b,$x,$y,$w,$h);$b.Dispose()
}
# Pause is two metal ingots: the old pixel geometry becomes hard rectilinear facets.
$ctx=Canvas 25 25;$g=$ctx.g
foreach($x in @(4,15)){
    Rect $g $x 3 6 18 '#252a2a'
    Rect $g ($x+1) 4 4 16 '#a8a7a1'
    FillPoly $g @(($x+1),4,($x+5),4,($x+4),5,($x+2),5) '#e4dfd1'
    FillPoly $g @(($x+1),4,($x+2),5,($x+2),19,($x+1),20) '#d3cfc0'
    FillPoly $g @(($x+4),5,($x+5),4,($x+5),20,($x+4),19) '#747b7c'
    FillPoly $g @(($x+1),20,($x+2),19,($x+4),19,($x+5),20) '#5a6062'
}
Save $ctx 'assets/workshop_ui_glyphs/pause_metal.png'
# Replace only the two overlaid HUD symbols, retaining the current panel and rule.
# The shared approved HD stone glyph is the actual game resource art.
$ctx=Canvas 59 57 4;$g=$ctx.g
$stone=[Drawing.Image]::FromFile((Join-Path $Root 'assets/collection_glyphs/small/stone.png'))
$g.DrawImage($stone,[Drawing.RectangleF]::new(4.5,2.5,50,53));$stone.Dispose()
$arrow=Poly @(24,24.5,35.6,24.5,35.6,37.5,42.4,37.5,43.0,39.6,29.8,52.5,16.8,39.6,17.4,37.5,24,37.5)
$dark=[Drawing.Pen]::new((C '#161719'),2.1);$dark.LineJoin=[Drawing.Drawing2D.LineJoin]::Round
$g.DrawPolygon($dark,$arrow);$dark.Dispose()
$gold=[Drawing.Drawing2D.LinearGradientBrush]::new((P 22 24),(P 38 53),(C '#fff0d0'),(C '#ceaf7b'))
$g.FillPolygon($gold,$arrow);$gold.Dispose()
$ink=[Drawing.Pen]::new((C '#8f7953'),.65);$ink.LineJoin=[Drawing.Drawing2D.LineJoin]::Round;$g.DrawPolygon($ink,$arrow);$ink.Dispose()
$hi=[Drawing.Pen]::new((C '#fff3d4'),.72)
$g.DrawLines($hi,(Poly @(25.0,37.5,25.0,25.3,34.4,25.3)));$hi.Dispose()
Save $ctx 'assets/depth_hud/depth-icon.png'
# Existing approved trophy is already transparent and genuinely detailed.
$ctx=Canvas 62 50 4;$g=$ctx.g
$trophy=[Drawing.Image]::FromFile((Join-Path $Root 'assets/badges.png'))
$g.DrawImage($trophy,[Drawing.RectangleF]::new(1.5,.9,59,48),[Drawing.RectangleF]::new(10,267,240,240),[Drawing.GraphicsUnit]::Pixel)
$trophy.Dispose()
Save $ctx 'assets/depth_hud/record-icon.png'
