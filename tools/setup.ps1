$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$runtime = Join-Path $root 'runtime.exe'
if (Test-Path -LiteralPath $runtime) { return }

$version = '4.7.2-stable'
$binary = "Godot_v${version}_win64.exe"
$url = "https://github.com/godotengine/godot/releases/download/$version/$binary.zip"
$expected = '731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'
$id = [guid]::NewGuid().ToString('N')
$archive = Join-Path $root "runtime-$id.zip"
$staging = Join-Path $root "runtime-$id.exe"
Add-Type -AssemblyName System.IO.Compression.FileSystem
try {
    Write-Host "Downloading Godot $version for Windows x64 from GitHub..."
    curl.exe --fail --location --proto '=https' --proto-redir '=https' --retry 2 --output $archive $url
    if ($LASTEXITCODE -ne 0) { throw 'Godot download failed.' }
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $expected) {
        throw 'Godot archive failed SHA-256 verification.'
    }
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($binary), $staging)
    } finally {
        $zip.Dispose()
    }
    [IO.File]::Move($staging, $runtime)
} finally {
    foreach ($file in @($archive, $staging)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
}
