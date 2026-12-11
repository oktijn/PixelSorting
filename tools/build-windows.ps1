[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $OpenFrameworksRoot,
    [Parameter(Mandatory)] [string] $OpenCvBuild,
    [string] $OutputDirectory = (Join-Path $PSScriptRoot '..\..\PixelSortium-Windows-x64')
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$ofRoot = (Resolve-Path $OpenFrameworksRoot).Path
$opencvRoot = (Resolve-Path $OpenCvBuild).Path
$opencv = Join-Path $opencvRoot 'x64\vc16'
$addon = Join-Path $ofRoot 'addons\ofxDatGui'
$generator = Join-Path $ofRoot 'projectGenerator\resources\app\app\projectGenerator.exe'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) { throw 'Visual Studio 2022 C++ Build Tools were not found.' }
$msbuild = Join-Path $vs 'MSBuild\Current\Bin\amd64\MSBuild.exe'

$addonPatch = Join-Path $PSScriptRoot 'ofxDatGui-windows.patch'
& git -C $addon apply --reverse --check $addonPatch 2>$null
if ($LASTEXITCODE -ne 0) {
    & git -C $addon apply $addonPatch
    if ($LASTEXITCODE -ne 0) { throw 'Could not patch the ofxDatGui checkout.' }
}

$app = Join-Path $ofRoot 'apps\myApps\PixelSortium'
New-Item -ItemType Directory -Force $app | Out-Null
$sources = @('src', 'bin', 'resource.h') | ForEach-Object { Join-Path $projectRoot $_ }
Copy-Item -LiteralPath $sources -Destination $app -Recurse -Force
& $generator "-o$ofRoot" '-pvs' '-aofxOpenCv,ofxDatGui' $app
if ($LASTEXITCODE -ne 0) { throw 'openFrameworks project generation failed.' }

$project = Join-Path $app 'PixelSortium.vcxproj'
$projectXml = [IO.File]::ReadAllText($project)
$staticOpenCv = 'ittnotify.lib;libprotobuf.lib;opencv_img_hash4110.lib;opencv_world4110.lib;zlib.lib'
$importLibrary = (Resolve-Path (Join-Path $opencv 'lib\opencv_world4110.lib')).Path
$projectXml = $projectXml.Replace($staticOpenCv, [Security.SecurityElement]::Escape($importLibrary))
$projectXml = $projectXml.Replace('<SubSystem>Console</SubSystem>', '<SubSystem>Windows</SubSystem>')
[IO.File]::WriteAllText($project, $projectXml)

& $msbuild (Join-Path $app 'PixelSortium.sln') /m /v:minimal /p:Configuration=Release /p:Platform=x64
if ($LASTEXITCODE -ne 0) { throw 'Pixel Sortium build failed.' }

$output = (New-Item -ItemType Directory -Force $OutputDirectory).FullName
$notices = (New-Item -ItemType Directory -Force (Join-Path $output 'licenses')).FullName
$packageFiles = @(
    (Join-Path $app 'bin\PixelSortium.exe')
    (Join-Path $projectRoot 'bin\data')
    (Join-Path $opencv 'bin\opencv_world4110.dll')
    (Join-Path $opencv 'bin\opencv_videoio_ffmpeg4110_64.dll')
)
Copy-Item -LiteralPath $packageFiles -Destination $output -Recurse -Force

$crt = Get-ChildItem (Join-Path $vs 'VC\Redist\MSVC') -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending |
    ForEach-Object { Join-Path $_.FullName 'x64\Microsoft.VC143.CRT' } |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ($crt) {
    Copy-Item (Join-Path $crt '*.dll') -Destination $output -Force
} else {
    Write-Warning 'Install the Microsoft Visual C++ x64 Redistributable before running PixelSortium.exe.'
}

Copy-Item (Join-Path $ofRoot 'LICENSE.md') (Join-Path $notices 'openFrameworks.md') -Force
Copy-Item (Join-Path $opencvRoot '..\LICENSE.txt') (Join-Path $notices 'OpenCV.txt') -Force
Copy-Item (Join-Path $opencvRoot '..\LICENSE_FFMPEG.txt') (Join-Path $notices 'OpenCV-FFmpeg.txt') -Force
Copy-Item (Join-Path $addon 'license.txt') (Join-Path $notices 'ofxDatGui.txt') -Force
Write-Output (Join-Path $output 'PixelSortium.exe')
