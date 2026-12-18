# Reads the factory calibration stored on the Azure Kinect (a JSON document) and saves it to docs\.
# The calibration holds each camera's lens parameters and the position of every sensor relative
# to the depth camera. The device must not be open in another program.
# Usage:  powershell -ExecutionPolicy Bypass -File code\dump_calibration.ps1

$bin = 'C:\Program Files\Azure Kinect SDK v1.4.2\sdk\windows-desktop\amd64\release\bin'
$env:PATH = "$bin;$env:PATH"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class K4ACal {
    [DllImport("k4a.dll")] public static extern int k4a_device_open(uint index, out IntPtr handle);
    [DllImport("k4a.dll")] public static extern void k4a_device_close(IntPtr handle);
    [DllImport("k4a.dll")] public static extern int k4a_device_get_raw_calibration(IntPtr handle, byte[] data, ref UIntPtr size);
}
"@

$h = [IntPtr]::Zero
if ([K4ACal]::k4a_device_open(0, [ref]$h) -ne 0) { throw 'Could not open the Kinect (is another app using it?)' }
try {
    $size = [UIntPtr]::Zero
    [void][K4ACal]::k4a_device_get_raw_calibration($h, $null, [ref]$size)   # first call returns the size needed
    $buf = New-Object byte[] ([int]$size.ToUInt64())
    if ([K4ACal]::k4a_device_get_raw_calibration($h, $buf, [ref]$size) -ne 0) { throw 'get_raw_calibration failed' }
} finally { [K4ACal]::k4a_device_close($h) }

$json = [Text.Encoding]::UTF8.GetString($buf).TrimEnd([char]0)
$out = Join-Path (Split-Path $PSScriptRoot -Parent) 'docs\factory_calibration.json'
[IO.File]::WriteAllText($out, $json)
"Saved $out ($($json.Length) characters)"

$cal = ($json | ConvertFrom-Json).CalibrationInformation
foreach ($c in $cal.Cameras) {
    "{0}: {1}x{2}, model {3}" -f $c.Purpose, $c.SensorWidth, $c.SensorHeight, $c.Intrinsics.ModelType
    "   translation (mm): " + (($c.Rt.Translation | ForEach-Object { '{0:N2}' -f ($_ * 1000) }) -join ', ')
    "   rotation: " + (($c.Rt.Rotation | ForEach-Object { '{0:N4}' -f $_ }) -join ', ')
    "   intrinsics: " + (($c.Intrinsics.ModelParameters | ForEach-Object { '{0:N5}' -f $_ }) -join ', ')
}
foreach ($s in $cal.InertialSensors) {
    "{0}:" -f $s.SensorType
    "   translation (mm): " + (($s.Rt.Translation | ForEach-Object { '{0:N2}' -f ($_ * 1000) }) -join ', ')
    "   rotation: " + (($s.Rt.Rotation | ForEach-Object { '{0:N4}' -f $_ }) -join ', ')
}
