# Original project lines; local development voices, replaceable with performances.
$ErrorActionPreference = 'Stop'
$greetingRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$greetingOut = Join-Path $greetingRoot 'tools/audio/generated/resident_greetings'
$greetingData = Get-Content -Raw -Encoding UTF8 (Join-Path $greetingRoot 'brave-and-cold/data/resident_greetings.json') | ConvertFrom-Json
New-Item -ItemType Directory -Force -Path $greetingOut | Out-Null
Add-Type -AssemblyName System.Speech
$greetingSynth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$greetingReceipt = @{}
try {
 foreach ($greetingResident in $greetingData.PSObject.Properties) {
  $greetingSynth.SelectVoice($greetingResident.Value.voice)
  $greetingSynth.Rate = $greetingResident.Value.rate
  foreach ($greetingPool in $greetingResident.Value.lines.PSObject.Properties) {
   foreach ($greetingLine in $greetingPool.Value) {
    $greetingPath = Join-Path $greetingOut ($greetingLine.id + '.wav')
    $greetingSynth.SetOutputToWaveFile($greetingPath, (New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050,[System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,[System.Speech.AudioFormat.AudioChannel]::Mono)))
    $greetingSynth.Speak($greetingLine.text)
    $greetingSynth.SetOutputToNull()
    $greetingReceipt[$greetingLine.id] = @{voice=$greetingSynth.Voice.Name;rate=$greetingSynth.Rate;text=$greetingLine.text;resident=$greetingResident.Name;context=$greetingPool.Name}
   }
  }
 }
} finally { $greetingSynth.Dispose() }
$greetingReceipt | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 (Join-Path $greetingOut 'speech_manifest.json')
Write-Output ('RESIDENT_SPEECH_GENERATED ' + $greetingReceipt.Count)
