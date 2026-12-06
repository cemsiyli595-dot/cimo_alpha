param(
    [string]$TextFile,
    [string]$Lang = "tr"
)

# 1. Dosya Kontrolü
if (-not (Test-Path $TextFile)) {
    Write-Output "HATA: Dosya bulunamadi: $TextFile"
    exit 1
}

# 2. Metni Oku
$text = Get-Content -Path $TextFile -Raw -Encoding UTF8
if ([string]::IsNullOrWhiteSpace($text)) {
    Write-Output "BOS METIN"
    exit 0
}

# 3. edge-tts Kurulu mu?
$edgeTtsCheck = Get-Command edge-tts -ErrorAction SilentlyContinue
if (-not $edgeTtsCheck) {
    Write-Output "HATA: edge-tts bulunamadi. Lutfen 'pip install edge-tts' komutunu calistirin."
    exit 1
}

# 4. Dil ve Ses Eşleştirmesi
$voiceMap = @{
    'tr' = 'tr-TR-AhmetNeural'
    'en' = 'en-US-GuyNeural'
    'de' = 'de-DE-ConradNeural'
    'fr' = 'fr-FR-HenriNeural'
    'es' = 'es-ES-AlvaroNeural'
    'it' = 'it-IT-DiegoNeural'
    'ja' = 'ja-JP-KeitaNeural'
    'ko' = 'ko-KR-InJoonNeural'
    'ru' = 'ru-RU-DmitryNeural'
    'pt' = 'pt-PT-DuarteNeural'
    'zh' = 'zh-CN-YunxiNeural'
    'ar' = 'ar-SA-HamedNeural'
}

$voice = $voiceMap[$Lang]
if (-not $voice) { $voice = 'en-US-GuyNeural' }

$tempDir = [System.IO.Path]::GetTempPath()
$mp3Path = Join-Path $tempDir "cimo_tts_$(Get-Random).mp3"

try {
    # 5. Seslendirme (edge-tts)
    $edgeArgs = @(
        '--voice', $voice,
        '--text', $text,
        '--write-media', $mp3Path
    )

    $edgeResult = & edge-tts @edgeArgs 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $mp3Path)) {
        Write-Output "HATA: edge-tts basarisiz: $edgeResult"
        exit 1
    }

    # 6. Ses Çalma (MediaPlayer)
    Add-Type -AssemblyName PresentationCore
    $player = New-Object System.Windows.Media.MediaPlayer
    $player.Open([Uri]::new($mp3Path))
    $player.Volume = 1.0
    $player.Play()

    # Sesin çalınmasını beklerken Flutter'ı dondurmamak için süreyi kısıtladık
    # (En fazla 30 saniye bekler, sonra kapatır)
    $elapsed = 0
    $timeout = 30 
    while ($elapsed -lt $timeout) {
        if ($player.NaturalDuration.HasTimeSpan -and $player.Position -ge $player.NaturalDuration.TimeSpan) {
            break
        }
        Start-Sleep -Milliseconds 100
        $elapsed += 0.1
    }

    $player.Stop()
    $player.Close()
    [System.Windows.Media.MediaPlayer]::CloseAll()

    Write-Output "BITTI (Ses: $voice)"
}
catch {
    Write-Output "HATA: $($_.Exception.Message)"
    exit 1
}
finally {
    # 7. Temizlik
    if (Test-Path $mp3Path) {
        Remove-Item $mp3Path -Force -ErrorAction SilentlyContinue
    }
}param(
    [string]$TextFile,
    [string]$Lang = "tr"
)

# 1. Dosya Kontrolü
if (-not (Test-Path $TextFile)) {
    Write-Output "HATA: Dosya bulunamadi: $TextFile"
    exit 1
}

# 2. Metni Oku
$text = Get-Content -Path $TextFile -Raw -Encoding UTF8
if ([string]::IsNullOrWhiteSpace($text)) {
    Write-Output "BOS METIN"
    exit 0
}

# 3. edge-tts Kurulu mu?
$edgeTtsCheck = Get-Command edge-tts -ErrorAction SilentlyContinue
if (-not $edgeTtsCheck) {
    Write-Output "HATA: edge-tts bulunamadi. Lutfen 'pip install edge-tts' komutunu calistirin."
    exit 1
}

# 4. Dil ve Ses Eşleştirmesi
$voiceMap = @{
    'tr' = 'tr-TR-AhmetNeural'
    'en' = 'en-US-GuyNeural'
    'de' = 'de-DE-ConradNeural'
    'fr' = 'fr-FR-HenriNeural'
    'es' = 'es-ES-AlvaroNeural'
    'it' = 'it-IT-DiegoNeural'
    'ja' = 'ja-JP-KeitaNeural'
    'ko' = 'ko-KR-InJoonNeural'
    'ru' = 'ru-RU-DmitryNeural'
    'pt' = 'pt-PT-DuarteNeural'
    'zh' = 'zh-CN-YunxiNeural'
    'ar' = 'ar-SA-HamedNeural'
}

$voice = $voiceMap[$Lang]
if (-not $voice) { $voice = 'en-US-GuyNeural' }

$tempDir = [System.IO.Path]::GetTempPath()
$mp3Path = Join-Path $tempDir "cimo_tts_$(Get-Random).mp3"

try {
    # 5. Seslendirme (edge-tts)
    $edgeArgs = @(
        '--voice', $voice,
        '--text', $text,
        '--write-media', $mp3Path
    )

    $edgeResult = & edge-tts @edgeArgs 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $mp3Path)) {
        Write-Output "HATA: edge-tts basarisiz: $edgeResult"
        exit 1
    }

    # 6. Ses Çalma (MediaPlayer)
    Add-Type -AssemblyName PresentationCore
    $player = New-Object System.Windows.Media.MediaPlayer
    $player.Open([Uri]::new($mp3Path))
    $player.Volume = 1.0
    $player.Play()

    # Sesin çalınmasını beklerken Flutter'ı dondurmamak için süreyi kısıtladık
    # (En fazla 30 saniye bekler, sonra kapatır)
    $elapsed = 0
    $timeout = 30 
    while ($elapsed -lt $timeout) {
        if ($player.NaturalDuration.HasTimeSpan -and $player.Position -ge $player.NaturalDuration.TimeSpan) {
            break
        }
        Start-Sleep -Milliseconds 100
        $elapsed += 0.1
    }

    $player.Stop()
    $player.Close()
    [System.Windows.Media.MediaPlayer]::CloseAll()

    Write-Output "BITTI (Ses: $voice)"
}
catch {
    Write-Output "HATA: $($_.Exception.Message)"
    exit 1
}
finally {
    # 7. Temizlik
    if (Test-Path $mp3Path) {
        Remove-Item $mp3Path -Force -ErrorAction SilentlyContinue
    }
}