param(
    [Parameter(Mandatory = $true)]
    [string]$SourceDirectory
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$source = (Resolve-Path -LiteralPath $SourceDirectory).Path
$destination = Join-Path $PSScriptRoot '..\public\work-index'
$images = Join-Path $destination 'images'
$assetDirectory = Join-Path $destination 'files'
New-Item -ItemType Directory -Force -Path $images | Out-Null
New-Item -ItemType Directory -Force -Path $assetDirectory | Out-Null

$categories = [ordered]@{
    BANNER_POPUP = '배너 · 팝업'
    EDM = '이메일 · EDM'
    EVENT = '이벤트'
    LANDING = '랜딩 페이지'
    MOVIE = '영상'
    PAGE = '웹 페이지'
    PLANNING = '기획'
    PRINT = '인쇄물'
    PROJECT = '프로젝트'
}

$items = [System.Collections.Generic.List[object]]::new()
$number = 0
foreach ($category in $categories.Keys) {
    $categoryPath = Join-Path $source $category
    foreach ($folder in (Get-ChildItem -LiteralPath $categoryPath -Directory | Sort-Object Name)) {
        $number++
        $files = @(Get-ChildItem -LiteralPath $folder.FullName -File -Recurse | Where-Object {
            $_.Extension -ne '.log' -and $_.FullName -notmatch '[\\/]\.vscode[\\/]'
        } | Sort-Object FullName)
        $visuals = @($files | Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|gif)$' })
        $preferred = @($visuals | Where-Object { $_.BaseName -like "$($folder.Name)*" -and $_.Name -notmatch 'source|시안|적용|ex\.' })
        if ($preferred.Count -eq 0) { $preferred = $visuals }
        $preview = $preferred | Sort-Object Length -Descending | Select-Object -First 1
        $previewName = $null

        if ($preview) {
            try {
                $original = [System.Drawing.Image]::FromFile($preview.FullName)
                try {
                    $scale = [Math]::Min(1.0, [Math]::Min(960.0 / $original.Width, 720.0 / $original.Height))
                    $width = [Math]::Max(1, [int]($original.Width * $scale))
                    $height = [Math]::Max(1, [int]($original.Height * $scale))
                    $bitmap = [System.Drawing.Bitmap]::new($width, $height)
                    try {
                        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
                        try {
                            $graphics.Clear([System.Drawing.Color]::White)
                            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                            $graphics.DrawImage($original, 0, 0, $width, $height)
                        } finally { $graphics.Dispose() }
                        $previewName = ('{0:D3}.jpg' -f $number)
                        $encoder = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg' | Select-Object -First 1
                        $parameters = [System.Drawing.Imaging.EncoderParameters]::new(1)
                        $parameters.Param[0] = [System.Drawing.Imaging.EncoderParameter]::new([System.Drawing.Imaging.Encoder]::Quality, [long]78)
                        $bitmap.Save((Join-Path $images $previewName), $encoder, $parameters)
                        $parameters.Dispose()
                    } finally { $bitmap.Dispose() }
                } finally { $original.Dispose() }
            } catch {
                Write-Warning "미리보기를 생성하지 못했습니다: $($preview.FullName): $_"
            }
        }

        $parts = $folder.Name -split '_', 3
        $date = $null
        if ($parts[0] -match '^\d{6}$') {
            $year = [int]$parts[0].Substring(0, 2)
            $date = ('{0:D4}.{1}.{2}' -f (2000 + $year), $parts[0].Substring(2, 2), $parts[0].Substring(4, 2))
        }
        $title = if ($parts.Count -ge 3) { $parts[2] -replace '_', ' ' } else { $folder.Name }
        $id = '{0:D3}' -f $number
        $itemDirectory = Join-Path $assetDirectory $id
        New-Item -ItemType Directory -Force -Path $itemDirectory | Out-Null
        $assets = [System.Collections.Generic.List[object]]::new()
        $fileNumber = 0
        foreach ($file in $files) {
            $fileNumber++
            $fileName = ('{0:D3}{1}' -f $fileNumber, $file.Extension.ToLowerInvariant())
            $isImage = $file.Extension -match '^\.(jpg|jpeg|png|gif)$'
            if ($isImage) {
                Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $itemDirectory $fileName)
            }
            $relativeName = $file.FullName.Substring($folder.FullName.Length + 1).Replace('\', '/')
            $assets.Add([ordered]@{
                name = $relativeName
                url = if ($isImage) { "./work-index/files/$id/$fileName" } else { $null }
                type = $file.Extension.TrimStart('.').ToUpperInvariant()
                size = $file.Length
                image = $isImage
            })
        }
        $items.Add([ordered]@{
            id = $id
            category = $category
            categoryLabel = $categories[$category]
            title = $title
            date = $date
            folder = $folder.Name
            preview = $previewName
            images = $visuals.Count
            sources = @($files | Where-Object { $_.Extension -match '^\.(psd|ai)$' }).Count
            files = $files.Count
            assets = $assets
        })
    }
}

$items | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $destination 'items.json') -Encoding utf8
Write-Output "생성 완료: $($items.Count)개 작업, $(@(Get-ChildItem -LiteralPath $images -File).Count)개 미리보기, $(@(Get-ChildItem -LiteralPath $assetDirectory -File -Recurse).Count)개 자료"
