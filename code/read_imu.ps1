# Reads live IMU samples (accelerometer + gyroscope + temperature) from the Azure Kinect
# by calling the SDK's k4a.dll directly. Saves samples to a CSV and prints the sample rate
# and the smallest value steps (which reveal the sensor's resolution / range setting).
# Keep the Kinect still while this runs.
# Usage:  powershell -ExecutionPolicy Bypass -File code\read_imu.ps1 [-Seconds 5]
param([int]$Seconds = 5)

$bin = 'C:\Program Files\Azure Kinect SDK v1.4.2\sdk\windows-desktop\amd64\release\bin'
$env:PATH = "$bin;$env:PATH"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class K4A {
    [StructLayout(LayoutKind.Sequential)]
    public struct Config {
        public int color_format, color_resolution, depth_mode, camera_fps;
        [MarshalAs(UnmanagedType.U1)] public bool synchronized_images_only;
        public int depth_delay_off_color_usec;
        public int wired_sync_mode;
        public uint subordinate_delay_off_master_usec;
        [MarshalAs(UnmanagedType.U1)] public bool disable_streaming_indicator;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct ImuSample {
        public float temperature;
        public float ax, ay, az;
        public ulong acc_ts_usec;
        public float gx, gy, gz;
        public ulong gyro_ts_usec;
    }
    [DllImport("k4a.dll")] public static extern int k4a_device_open(uint index, out IntPtr handle);
    [DllImport("k4a.dll")] public static extern void k4a_device_close(IntPtr handle);
    [DllImport("k4a.dll")] public static extern int k4a_device_start_cameras(IntPtr handle, ref Config config);
    [DllImport("k4a.dll")] public static extern void k4a_device_stop_cameras(IntPtr handle);
    [DllImport("k4a.dll")] public static extern int k4a_device_start_imu(IntPtr handle);
    [DllImport("k4a.dll")] public static extern void k4a_device_stop_imu(IntPtr handle);
    [DllImport("k4a.dll")] public static extern int k4a_device_get_imu_sample(IntPtr handle, out ImuSample sample, int timeout_ms);
}
"@

$h = [IntPtr]::Zero
if ([K4A]::k4a_device_open(0, [ref]$h) -ne 0) { throw 'Could not open the Kinect (is another app using it?)' }
try {
    # The IMU only runs while a camera runs. Passive IR at 30 fps is the lightest option (laser off).
    $cfg = New-Object K4A+Config
    $cfg.depth_mode = 5; $cfg.camera_fps = 2
    if ([K4A]::k4a_device_start_cameras($h, [ref]$cfg) -ne 0) { throw 'start_cameras failed' }
    if ([K4A]::k4a_device_start_imu($h) -ne 0) { throw 'start_imu failed' }

    $samples = New-Object System.Collections.Generic.List[object]
    $s = New-Object K4A+ImuSample
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
        if ([K4A]::k4a_device_get_imu_sample($h, [ref]$s, 1000) -eq 0) { $samples.Add($s) }
    }
    [K4A]::k4a_device_stop_imu($h); [K4A]::k4a_device_stop_cameras($h)
} finally { [K4A]::k4a_device_close($h) }

$n = $samples.Count
$span = ($samples[$n-1].acc_ts_usec - $samples[0].acc_ts_usec) / 1e6
"Samples: $n over {0:N3} s  ->  {1:N1} Hz" -f $span, (($n - 1) / $span)
$m = $samples | Measure-Object ax, ay, az, gx, gy, gz, temperature -Average
"Mean accel (m/s^2): x={0:N3} y={1:N3} z={2:N3}" -f $m[0].Average, $m[1].Average, $m[2].Average
"Mean gyro (rad/s):  x={0:N5} y={1:N5} z={2:N5}" -f $m[3].Average, $m[4].Average, $m[5].Average
"Temperature: {0:N1} C" -f $m[6].Average

# The raw sensor values are whole counts, so consecutive samples differ by multiples of one count (LSB).
# The smallest real step (ignoring tiny float jitter from the calibration) is one LSB, and the LSB
# size tells us which range the LSM6DSM is set to (datasheet sensitivities below).
function Lsb($vals, $floor) {
    $d = for ($i = 1; $i -lt $vals.Count; $i++) { [math]::Abs($vals[$i] - $vals[$i-1]) }
    $d = @($d | Where-Object { $_ -gt $floor } | Sort-Object)
    $low = $d[0..([int]($d.Count * 0.1))]          # lowest 10% = the one-count steps
    $low[[int]($low.Count / 2)]                     # their median
}
function Nearest($value, $table) { $table.GetEnumerator() | Sort-Object { [math]::Abs($_.Key - $value) } | Select-Object -First 1 }

$accLsb  = (Lsb @($samples | ForEach-Object { $_.az }) 0.0005) / 9.81 * 1000        # mg per count
$gyroLsb = (Lsb @($samples | ForEach-Object { $_.gz }) 0.0001) * 180 / [math]::PI * 1000  # mdps per count
$accTable  = @{ 0.061 = '+/-2 g'; 0.122 = '+/-4 g'; 0.244 = '+/-8 g'; 0.488 = '+/-16 g' }
$gyroTable = @{ 4.375 = '+/-125 dps'; 8.75 = '+/-250 dps'; 17.5 = '+/-500 dps'; 35.0 = '+/-1000 dps'; 70.0 = '+/-2000 dps' }
$a = Nearest $accLsb $accTable; $g = Nearest $gyroLsb $gyroTable
"Accel step: {0:N3} mg/count   -> nearest datasheet setting {1} mg/count = {2}" -f $accLsb, $a.Key, $a.Value
"Gyro  step: {0:N2} mdps/count -> nearest datasheet setting {1} mdps/count = {2}" -f $gyroLsb, $g.Key, $g.Value

$csv = Join-Path (Split-Path $PSScriptRoot -Parent) ("recordings\imu_{0}.csv" -f (Get-Date -Format 'yyyy-MM-dd'))
$samples | Select-Object acc_ts_usec, ax, ay, az, gyro_ts_usec, gx, gy, gz, temperature | Export-Csv $csv -NoTypeInformation
"Saved $csv"
