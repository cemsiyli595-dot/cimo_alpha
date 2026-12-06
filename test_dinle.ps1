Add-Type -AssemblyName System.Speech
$rec = New-Object System.Speech.Recognition.SpeechRecognitionEngine
$rec.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
$rec.SetInputToDefaultAudioDevice()
Write-Host "7 saniye dinliyorum, konusun..."
$result = $rec.Recognize([TimeSpan]::FromSeconds(7))
if ($result) {
  Write-Host "ANLADIM: $($result.Text)"
} else {
  Write-Host "ANLAMADIM"
}