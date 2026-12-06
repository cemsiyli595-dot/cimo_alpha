param(
    [string]$TextFile,
    [string]$Lang = "tr"
)

if (-not (Test-Path $TextFile)) {
    Write-Output "HATA: Dosya bulunamadi: $TextFile"
    exit 1
}

Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType=WindowsRuntime]
[void][Windows.Media.Playback.MediaPlayer, Windows.Media.Playback, ContentType=WindowsRuntime]
[void][Windows.Media.Core.MediaSource, Windows.Media.Core, ContentType=WindowsRuntime]

$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and
    $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]

function Await($WinRtTask, $ResultType) {
    $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
    $netTask = $asTask.Invoke($null, @($WinRtTask))
    $netTask.Wait(-1) | Out-Null
    $netTask.Result
}

$text = Get-Content -Path $TextFile -Raw -Encoding UTF8
if ([string]::IsNullOrWhiteSpace($text)) {
    Write-Output "BOS METIN"
    exit 0
}

$langMap = @{
    'tr' = 'tr-TR'; 'en' = 'en-US'; 'de' = 'de-DE'; 'fr' = 'fr-FR';
    'es' = 'es-ES'; 'it' = 'it-IT'; 'ja' = 'ja-JP'; 'ko' = 'ko-KR';
    'ru' = 'ru-RU'; 'pt' = 'pt-PT'; 'zh' = 'zh-CN'; 'ar' = 'ar-SA'
}

$langCode = $langMap[$Lang]
if (-not $langCode) { $langCode = 'en-US' }

$synth = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$voice = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices |
         Where-Object { $_.Language -eq $langCode } | Select-Object -First 1

if (-not $voice) {
    $voice = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices |
             Where-Object { $_.Language -like "$Lang-*" } | Select-Object -First 1
}

if ($voice) {
    $synth.Voice = $voice
    Write-Output "SES: $($voice.DisplayName)"
} else {
    Write-Output "UYARI: $langCode ses bulunamadi, varsayilan kullaniliyor"
}

$stream = $null
$player = $null

try {
    $stream = Await ($synth.SynthesizeTextToStreamAsync($text)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])

    $player = New-Object Windows.Media.Playback.MediaPlayer
    $player.Source = [Windows.Media.Core.MediaSource]::CreateFromStream($stream, $stream.ContentType)
    $player.Play()

    $elapsed = 0
    $timeout = 120
    while ($player.PlaybackSession.PlaybackState -ne [Windows.Media.Playback.MediaPlaybackState]::None -and $elapsed -lt $timeout) {
        Start-Sleep -Milliseconds 200
        $elapsed += 0.2
    }

    Write-Output "BITTI ($([math]::Round($elapsed, 1)) sn)"
}
catch {
    Write-Output "HATA: $_"
    exit 1
}
finally {
    if ($player) { $player.Dispose() }
    if ($stream) { $stream.Dispose() }
    if ($synth) { $synth.Dispose() }
}