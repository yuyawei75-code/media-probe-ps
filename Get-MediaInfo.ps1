#Requires -Version 7.4
<#
.SYNOPSIS
Reads selected audio/video metadata from one local file on Windows.
.EXAMPLE
./Get-MediaInfo.ps1 -Path (Resolve-Path './sample.wav').Path | ConvertFrom-Json
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string] $Path,
    [string] $FfprobePath
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'This script requires Windows.' }

function Get-RegularLocalFile([string] $Name) {
    if ($Name -notmatch '^[A-Za-z]:[\\/][^:]*$') {
        throw 'Use an absolute drive path, without a URL, network share or data stream.'
    }
    $full = [IO.Path]::GetFullPath($Name)
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($full))
    if ($drive.DriveType -notin 'Fixed', 'Removable') {
        throw 'A fixed or removable local drive is required.'
    }
    $current = $drive.RootDirectory.FullName
    foreach ($part in $full.Substring($current.Length).Split('\')) {
        if (!$part -or $part -match '[. ]$') { throw 'Invalid file name.' }
        $current = [IO.Path]::Combine($current, $part)
        if ([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Links and reparse points are not supported.'
        }
    }
    if (![IO.File]::Exists($full)) { throw 'Expected a regular file.' }
    return $full
}

$inputFile = Get-RegularLocalFile $Path
$extensions = '.wav','.flac','.mp3','.aac','.m4a','.ogg','.opus','.mp4','.mov','.mkv','.webm','.avi','.m4v'
if ([IO.Path]::GetExtension($inputFile) -notin $extensions) {
    throw 'Unsupported file extension.'
}
if (!$FfprobePath) {
    $FfprobePath = (Get-Command ffprobe.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
}
$exe = Get-RegularLocalFile $FfprobePath
if ([IO.Path]::GetFileName($exe) -ine 'ffprobe.exe') { throw 'Select a trusted ffprobe.exe.' }

# Pass native arguments individually. Keep paths and free-form tags out of the JSON.
$start = [Diagnostics.ProcessStartInfo]::new($exe)
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$null = $start.Environment.Remove('FFREPORT')
$fields = 'format=format_name,duration,size:stream=index,codec_type,codec_name,duration,width,height,channels,sample_rate'
foreach ($arg in @(
    '-v', 'error', '-protocol_whitelist', 'file',
    '-format_whitelist', 'wav,flac,mp3,aac,ogg,mov,mp4,m4a,3gp,3g2,mj2,matroska,webm,avi',
    '-show_entries', $fields, '-of', 'json', '-i', $inputFile
)) { $start.ArgumentList.Add($arg) }

$probe = [Diagnostics.Process]::Start($start)
try {
    $stdout = $probe.StandardOutput.ReadToEndAsync()
    $stderr = $probe.StandardError.ReadToEndAsync()
    if (!$probe.WaitForExit(30000)) {
        $probe.Kill()
        throw 'ffprobe timed out after 30 seconds.'
    }
    $payload = $stdout.GetAwaiter().GetResult()
    $null = $stderr.GetAwaiter().GetResult()
    if ($probe.ExitCode -ne 0) { throw 'ffprobe could not read this media file.' }
    $info = $payload | ConvertFrom-Json
    if (!$info.format -or !$info.streams) { throw 'No media streams found.' }
    $payload.Trim()
}
finally {
    $probe.Dispose()
}
