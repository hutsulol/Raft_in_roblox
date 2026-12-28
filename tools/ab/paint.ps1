# Рендер исходного дерева по общей палитре. Учитываем вертикальную прокрутку.
param($file,$folder)
$ErrorActionPreference="Stop"
$ps=Get-Content -Raw -Encoding UTF8 tools/ally/defense_preview.ps1
$ps=$ps.Substring(0,$ps.IndexOf('$folder=New-Item')).Replace('out/layout.json','$file')
$ps=$ps.Replace('if(!$n.scroll -or $child.y -lt $h){PaintNode $child $x $y}', 'if(!$n.scroll -or ($child.y-$n.offset -lt $h -and $child.y+$child.h -gt $n.offset)){PaintNode $child $x ($y-$n.offset)}')
. ([scriptblock]::Create($ps))
foreach($frame in $frames.PSObject.Properties){
    foreach($width in 812,844,1920){
        $height=@{812=375;844=390;1920=1080}[$width]
        $factor=@{812=1.0;844=(750/732);1920=1.65}[$width]
        $bmp=[Drawing.Bitmap]::new($width,$height)
        $g=[Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode='AntiAlias'
        $g.InterpolationMode='HighQualityBicubic'
        $g.TextRenderingHint='AntiAliasGridFit'
        $g.Clear((PaintColor '174669'))
        $g.TranslateTransform((($width-732*$factor)/2),(($height-363*$factor)/2))
        $g.ScaleTransform($factor,$factor)
        PaintNode $frame.Value 0 0
        $bmp.Save((Join-Path $folder ($frame.Name+'-'+$width+'.png')),[Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose()
        $bmp.Dispose()
    }
}
foreach($image in $icons.Values){$image.Dispose()}
