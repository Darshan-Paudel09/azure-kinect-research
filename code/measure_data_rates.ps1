# Measures the recorded data rate of each Azure Kinect sensor mode.
# Records a short clip per mode with k4arecorder, divides file size by length, saves a CSV.
# Note: depth modes record BOTH the depth and IR tracks (that's how k4arecorder works).
# Usage:  powershell -ExecutionPolicy Bypass -File code\measure_data_rates.ps1 [-Seconds 10]
param([int]$Seconds = 10)

$recorder = 'C:\Program Files\Azure Kinect SDK v1.4.2\tools\k4arecorder.exe'
$project  = Split-Path $PSScriptRoot -Parent
$tmp      = Join-Path $env:TEMP 'k4a_rate_test'
New-Item -ItemType Directory -Force $tmp | Out-Null
$csv      = Join-Path $project ("recordings\data_rates_{0}.csv" -f (Get-Date -Format 'yyyy-MM-dd'))

# name, color mode, depth mode, fps
$tests = @(
  @('Depth+IR NFOV unbinned',  'OFF',       'NFOV_UNBINNED',  30),
  @('Depth+IR NFOV 2x2 binned','OFF',       'NFOV_2X2BINNED', 30),
  @('Depth+IR WFOV 2x2 binned','OFF',       'WFOV_2X2BINNED', 30),
  @('Depth+IR WFOV unbinned',  'OFF',       'WFOV_UNBINNED',  15),
  @('Passive IR',              'OFF',       'PASSIVE_IR',     30),
  @('Color 720p NV12',         '720p_NV12', 'OFF',            30),
  @('Color 720p YUY2',         '720p_YUY2', 'OFF',            30),
  @('Color 720p MJPEG',        '720p',      'OFF',            30),
  @('Color 1080p MJPEG',       '1080p',     'OFF',            30),
  @('Color 1440p MJPEG',       '1440p',     'OFF',            30),
  @('Color 2160p MJPEG',       '2160p',     'OFF',            30),
  @('Color 1536p MJPEG',       '1536p',     'OFF',            30),
  @('Color 3072p MJPEG',       '3072p',     'OFF',            15)
)

$results = foreach ($t in $tests) {
  $name, $color, $depth, $fps = $t
  $file = Join-Path $tmp 'clip.mkv'
  Remove-Item $file -ErrorAction SilentlyContinue
  & $recorder -l $Seconds -c $color -d $depth -r $fps --imu OFF $file *> $null
  $mb = if (Test-Path $file) { (Get-Item $file).Length / 1MB } else { 0 }
  Remove-Item $file -ErrorAction SilentlyContinue
  $row = [pscustomobject]@{ Mode = $name; FPS = $fps; Seconds = $Seconds
                            MB = [math]::Round($mb, 1); MB_per_s = [math]::Round($mb / $Seconds, 1) }
  Write-Host ("{0,-26} {1,3} fps  {2,7:N1} MB/s" -f $name, $fps, $row.MB_per_s)
  $row
}
$results | Export-Csv $csv -NoTypeInformation
Write-Host "Saved $csv"
