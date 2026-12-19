#Requires -Version 7.4
# Integration tests use ffmpeg-generated media and a new temporary directory.
$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot '../Get-MediaInfo.ps1'
$probe = (Get-Command ffprobe.exe -CommandType Application | Select-Object -First 1).Source
$encoder = (Get-Command ffmpeg.exe -CommandType Application | Select-Object -First 1).Source
$work = [IO.Directory]::CreateTempSubdirectory('media-probe-').FullName
$audio = Join-Path $work '合成 音频 [1].wav'
$video = Join-Path $work 'test clip.mp4'
$broken = Join-Path $work 'bad.wav'
$playlist = Join-Path $work 'list.m3u8'

function Assert-True([bool] $Condition, [string] $Label) {
    if (!$Condition) { throw "FAIL $Label" }
    Write-Host "PASS $Label"
}
function Assert-Rejected([string] $File, [string] $Label, [string] $Tool = $probe) {
    $failed = $false
    try { $null = & $scriptPath -Path $File -FfprobePath $Tool }
    catch { $failed = $true }
    Assert-True $failed $Label
}

try {
    & $encoder -nostdin -loglevel error -f lavfi -i 'sine=frequency=440:sample_rate=24000:duration=1' -metadata 'title=OMIT_THIS_TAG' -c:a pcm_s16le $audio
    if ($LASTEXITCODE) { throw 'WAV generation failed.' }
    & $encoder -nostdin -loglevel error -f lavfi -i 'color=blue:s=160x90:r=10:d=1' -c:v mpeg4 $video
    if ($LASTEXITCODE) { throw 'MP4 generation failed.' }
    [IO.File]::WriteAllText($broken, 'not media')
    [IO.File]::WriteAllText($playlist, '#EXTM3U')

    $before = (Get-FileHash -LiteralPath $audio).Hash
    $json = & $scriptPath $audio
    $wav = $json | ConvertFrom-Json
    Assert-True ($wav.format.format_name -eq 'wav' -and [double]$wav.format.duration -eq 1) 'WAV duration, Unicode and literal path'
    Assert-True ($wav.streams[0].sample_rate -eq '24000' -and $wav.streams[0].channels -eq 1) 'audio stream'
    Assert-True ($json -notmatch 'OMIT_THIS_TAG|filename|合成') 'path and tags omitted'
    Assert-True ($before -eq (Get-FileHash -LiteralPath $audio).Hash) 'input unchanged'
    $mp4 = & $scriptPath -Path $video -FfprobePath $probe | ConvertFrom-Json
    Assert-True ($mp4.streams[0].width -eq 160 -and $mp4.streams[0].height -eq 90) 'video dimensions and explicit ffprobe'
    Assert-Rejected $broken 'corrupt media'
    Assert-Rejected $playlist 'playlist'
    Assert-Rejected (Join-Path $work 'missing.wav') 'missing file'
    Assert-Rejected $work 'directory'
    Assert-Rejected './sample.wav' 'relative path'
    Assert-Rejected 'https://example.invalid/media.wav' 'URL'
    Assert-Rejected '\\example.invalid\share\media.wav' 'UNC path'
    Assert-Rejected ($audio + ':stream') 'alternate data stream'
    Assert-Rejected $audio 'wrong executable' $encoder
}
finally {
    foreach ($file in @($audio, $video, $broken, $playlist)) {
        if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
    }
    [IO.Directory]::Delete($work, $false)
}
