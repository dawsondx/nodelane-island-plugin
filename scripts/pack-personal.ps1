# 在本地复用已验签包的未改动 DLL，图标来自当前源码，签名身份由本机凭据管理器保存。
param(
    [Parameter(Mandatory)] [string] $Cli,
    [string] $Version,
    [ValidateSet('quota', 'qq')] [string] $Plugin = 'quota'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$Plugin = $Plugin.ToLowerInvariant()
$source = [IO.File]::ReadAllText((Join-Path $root "plugins/$Plugin.lua"))
if (!$Version) { $Version = [regex]::Match($source, '(?m)^@version +([0-9.]+)').Groups[1].Value }
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw '需要三段数字版本号' }
$target = Join-Path $root 'target/personal'
$stage = Join-Path $target ([guid]::NewGuid().ToString())
$file = Join-Path $target "$Plugin-personal-$Version.island"
if (Test-Path -LiteralPath $file) { throw '目标版本已经存在，请先提高版本号' }
[void][IO.Directory]::CreateDirectory($stage)
$store = Join-Path $root "plugins/$Plugin.store"
$assets = Join-Path $stage "$Plugin.store"
if ($Plugin -eq 'quota') {
    $base = Join-Path $root 'plugins/packages/quota-0.2.4.island'
    if ((& $Cli verify $base) -ne 'quota-0.2.4.island' -or $LASTEXITCODE) { throw '基础包验签失败' }
    $archive = [IO.Compression.ZipFile]::OpenRead($base)
    try {
        $zip = [IO.Compression.ZipArchive]::new($archive.GetEntry('content/plugin.zip').Open())
        try {
            [IO.Compression.ZipFileExtensions]::ExtractToDirectory($zip, $stage)
        } finally { $zip.Dispose() }
    } finally { $archive.Dispose() }
    Get-ChildItem -LiteralPath (Join-Path $store 'logos') -File |
        Where-Object { $_.Extension -eq '.png' -or $_.Name -eq 'NOTICE.txt' } |
        Copy-Item -Destination (Join-Path $assets 'logos') -Force
    $source = $source -replace '(?m)^(background_cli|agy|codex|claude|environment)( = .*default = )true', '$1$2false'
    if ($source -notmatch 'background_cli = .*default = false') { throw '请核对个人版开关' }
} else {
    [void][IO.Directory]::CreateDirectory($assets)
    Copy-Item -LiteralPath (Join-Path $store 'mail.png') -Destination $assets
}
Copy-Item -LiteralPath (Join-Path $store 'icon.png') -Destination $assets -Force

$source = $source -replace "(?m)^@id +$Plugin\s*$", "@id          $Plugin-personal"
$source = $source -replace '(?m)^(@name +[^\r\n]+)', '$1（个人版）'
$source = $source -replace '(?m)^@author +NodeLane\s*$', '@author      dawsondx (based on NodeLane)'
$source = $source -replace '(?m)^@version +[0-9.]+\s*$', "@version     $Version"
if ($source -notmatch "@id +$Plugin-personal") { throw '请核对上游 Header' }
[IO.File]::WriteAllText((Join-Path $stage 'init.lua'), $source, [Text.UTF8Encoding]::new($false))
& $Cli pack $stage --output $file
if ($LASTEXITCODE) { throw '签名失败' }
if ((& $Cli verify $file) -ne "$Plugin-personal-$Version.island" -or $LASTEXITCODE) { throw '个人版验签失败' }
Get-FileHash -LiteralPath $file -Algorithm SHA256
