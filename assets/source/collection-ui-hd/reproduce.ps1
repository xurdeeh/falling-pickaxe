[CmdletBinding()]param([string]$ProjectRoot=(Join-Path $PSScriptRoot '..\..\..'))
$ErrorActionPreference='Stop'
$r=(Resolve-Path -LiteralPath $ProjectRoot).Path
$a=(Join-Path $r 'assets\source\collection-ui-hd')
if(!(Test-Path -LiteralPath (Join-Path $r 'project.godot'))){throw 'Project root expected'}
New-Item -ItemType Directory -Force -Path $a,"$r\assets\collection_glyphs\large","$r\assets\collection_glyphs\small"|Out-Null
Add-Type -AssemblyName System.Drawing
$source=[IO.File]::ReadAllText((Join-Path $a 'CollectionCube.cs'))
Add-Type -ReferencedAssemblies @([Drawing.Bitmap].Assembly.Location,[Drawing.Color].Assembly.Location,[Runtime.InteropServices.Marshal].Assembly.Location,(Join-Path $PSHOME 'System.Private.Windows.GdiPlus.dll'),(Join-Path $PSHOME 'System.Private.Windows.Core.dll')) -TypeDefinition $source
$ord=Get-Content "$r\assets\source\hd_056\ordinary\manifest.json" -Raw -Encoding UTF8|ConvertFrom-Json -AsHashtable
$late=Get-Content "$r\assets\source\hd_056\late\HD-late-world-manifest.json" -Raw -Encoding UTF8|ConvertFrom-Json -AsHashtable
$oldManifest=Get-Content "$r\assets\source\hd_056\resources\docs\r29-hd-resource-glyphs-manifest.json" -Raw -Encoding UTF8|ConvertFrom-Json -AsHashtable
$records=@()
foreach($p in (Get-ChildItem "$r\assets\workshop_r202_resources" -Filter *.png)){
    $id=$p.BaseName;$key='assets/'+$p.Name;$official=$oldManifest.files['assets/workshop_r202_resources/'+$p.Name]
    $texturePath="$r\assets\$($p.Name)"; $texHash=(Get-FileHash $texturePath).Hash
    $of=$ord.files[$key];$lf=$late.files[$key];$basis='current gameplay terrain';$source=$texturePath;$coords=$null
    if($of -and $of.sha256 -ieq $texHash -and $of.source_box){
        $filename=if($of.source){$of.source}else{'approved-B-source-atlas.png'}
        $source="$r\assets\source\hd_056\ordinary\sources\$filename";$coords=$of.source_box;$basis='verified ordinary HD crop'
    }elseif($lf -and $lf.sha256 -ieq $texHash -and $lf.source_crop_xyxy){
        $source="$r\assets\source\hd_056\late\$($lf.source_atlas.Replace('/','\'))";$coords=$lf.source_crop_xyxy;$basis='verified late HD crop'
    }
    $im=[Drawing.Bitmap]::new($source);$original=[Drawing.Bitmap]::new($p.FullName)
    $crop=if($coords){[Drawing.Rectangle]::new($coords[0],$coords[1],$coords[2]-$coords[0],$coords[3]-$coords[1])}else{[Drawing.Rectangle]::new(0,0,$im.Width,$im.Height)}
    $preserve=$id -in @('grass','crimson_nylium','warped_nylium','end_portal_frame','tnt')
    $new=[CollectionCube]::Render($im,$crop,$original,$preserve)
    $large="$r\assets\collection_glyphs\large\$($p.Name)";$small="$r\assets\collection_glyphs\small\$($p.Name)"
    $new.Save($large,[Drawing.Imaging.ImageFormat]::Png)
    $mini=[Drawing.Bitmap]::new(232,232,[Drawing.Imaging.PixelFormat]::Format32bppArgb);$g=[Drawing.Graphics]::FromImage($mini);$g.Clear([Drawing.Color]::Transparent);$g.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic;$g.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::HighQuality;$g.DrawImage($new,[Drawing.Rectangle]::new(0,0,232,232));$g.Dispose();$mini.Save($small,[Drawing.Imaging.ImageFormat]::Png)
    $records += [ordered]@{id=$id;basis=$basis;terrain_sha256=$texHash.ToLowerInvariant();source=$source.Substring($r.Length+1).Replace('\','/');source_sha256=(Get-FileHash $source).Hash.ToLowerInvariant();crop=@($crop.X,$crop.Y,$crop.Width,$crop.Height);preserved_top=$preserve;preserved_top_sha256=$(if($preserve){(Get-FileHash $p.FullName).Hash.ToLowerInvariant()}else{$null});large_sha256=(Get-FileHash $large).Hash.ToLowerInvariant();small_sha256=(Get-FileHash $small).Hash.ToLowerInvariant();large_dimensions=@(464,464);small_dimensions=@(232,232)}
    $im.Dispose();$original.Dispose();$new.Dispose();$mini.Dispose()
}
$manifest=[ordered]@{schema=1;geometry='Identical orthogonal voxel, three planar UV faces; 2x2 supersampling, transparent corners, gains top 1.045 left .93 right .73. For approved special top, sample existing top interior with no added shading.';source_policy='Current terrain SHA must match historical HD manifest before using the verified original crop. Otherwise read the exact current gameplay material. Legacy unique top source retained for grass, nyliums, TNT and portal eye. No new external art.';files=$records}
$manifest|ConvertTo-Json -depth 8|Set-Content "$a\manifest.json" -Encoding utf8
$records |Group-Object {$_.basis} |% {"$($_.Name): $($_.Count)"}
$sum=Get-ChildItem "$r\assets\collection_glyphs" -Recurse -Filter *.png | Measure-Object Length -Sum; "count=$($sum.Count) bytes=$($sum.Sum)"