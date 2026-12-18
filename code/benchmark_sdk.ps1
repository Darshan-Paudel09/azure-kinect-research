# Benchmarks an Azure Kinect SDK build: startup time, delivered frame rate, dropped frames,
# CPU use, and which GPU the depth engine runs on. Point -BinDir at the folder holding k4a.dll
# to compare the original SDK against the modernized one.
# Usage:  powershell -ExecutionPolicy Bypass -File code\benchmark_sdk.ps1 [-BinDir <folder>] [-Seconds 10]
param(
    [string]$BinDir = 'C:\Program Files\Azure Kinect SDK v1.4.2\sdk\windows-desktop\amd64\release\bin',
    [int]$Seconds = 10,
    [string]$Label = 'original'
)
$env:PATH = "$BinDir;$env:PATH"

Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class K4ABench {
    [StructLayout(LayoutKind.Sequential)]
    public struct Config {
        public int color_format, color_resolution, depth_mode, camera_fps;
        [MarshalAs(UnmanagedType.U1)] public bool synchronized_images_only;
        public int depth_delay_off_color_usec;
        public int wired_sync_mode;
        public uint subordinate_delay_off_master_usec;
        [MarshalAs(UnmanagedType.U1)] public bool disable_streaming_indicator;
    }
    [DllImport("k4a.dll")] static extern int k4a_device_open(uint index, out IntPtr handle);
    [DllImport("k4a.dll")] static extern void k4a_device_close(IntPtr handle);
    [DllImport("k4a.dll")] static extern int k4a_device_start_cameras(IntPtr handle, ref Config config);
    [DllImport("k4a.dll")] static extern void k4a_device_stop_cameras(IntPtr handle);
    [DllImport("k4a.dll")] static extern int k4a_device_get_capture(IntPtr handle, out IntPtr capture, int timeout_ms);
    [DllImport("k4a.dll")] static extern IntPtr k4a_capture_get_depth_image(IntPtr capture);
    [DllImport("k4a.dll")] static extern IntPtr k4a_capture_get_color_image(IntPtr capture);
    [DllImport("k4a.dll")] static extern ulong k4a_image_get_device_timestamp_usec(IntPtr image);
    [DllImport("k4a.dll")] static extern UIntPtr k4a_image_get_size(IntPtr image);
    [DllImport("k4a.dll")] static extern void k4a_image_release(IntPtr image);
    [DllImport("k4a.dll")] static extern void k4a_capture_release(IntPtr capture);

    public class Result {
        public double OpenMs, StartMs, FirstCaptureMs, Seconds, CpuSeconds, StopMs;
        public int Captures, DepthFrames, ColorFrames, DepthGaps, ColorGaps, Timeouts;
        public double DepthFps, ColorFps, MaxDepthGapMs, MaxColorGapMs, ColorMBps;
    }

    // colorFormat: 0=MJPG 3=BGRA32; colorRes: 0=off 1=720p 2=1080p 3=1440p 4=1536p 5=2160p 6=3072p
    // depthMode: 0=off 1=NFOV_2X2 2=NFOV_UNBINNED 3=WFOV_2X2 4=WFOV_UNBINNED 5=PASSIVE_IR; fps: 0=5 1=15 2=30
    public static Result Run(int colorFormat, int colorRes, int depthMode, int fps, double seconds) {
        var r = new Result(); var sw = Stopwatch.StartNew(); IntPtr h;
        if (k4a_device_open(0, out h) != 0) throw new Exception("Could not open the Kinect (is another app using it?)");
        r.OpenMs = sw.Elapsed.TotalMilliseconds;
        try {
            var cfg = new Config { color_format = colorFormat, color_resolution = colorRes, depth_mode = depthMode, camera_fps = fps };
            sw.Restart();
            if (k4a_device_start_cameras(h, ref cfg) != 0) throw new Exception("start_cameras failed");
            r.StartMs = sw.Elapsed.TotalMilliseconds;
            double framePeriodUs = fps == 2 ? 33333 : fps == 1 ? 66666 : 200000;
            ulong lastDepth = 0, lastColor = 0; long colorBytes = 0; IntPtr cap;
            var proc = Process.GetCurrentProcess(); TimeSpan cpu0 = TimeSpan.Zero; Stopwatch run = null;
            while (run == null || run.Elapsed.TotalSeconds < seconds) {
                int w = k4a_device_get_capture(h, out cap, 2000);
                if (w != 0) { r.Timeouts++; if (r.Timeouts > 5) break; continue; }
                if (run == null) { r.FirstCaptureMs = sw.Elapsed.TotalMilliseconds; run = Stopwatch.StartNew(); proc.Refresh(); cpu0 = proc.TotalProcessorTime; }
                r.Captures++;
                IntPtr d = k4a_capture_get_depth_image(cap);
                if (d != IntPtr.Zero) {
                    ulong ts = k4a_image_get_device_timestamp_usec(d); r.DepthFrames++;
                    if (lastDepth != 0) { double gap = ts - lastDepth; if (gap > r.MaxDepthGapMs * 1000) r.MaxDepthGapMs = gap / 1000; if (gap > framePeriodUs * 1.5) r.DepthGaps += (int)Math.Round(gap / framePeriodUs) - 1; }
                    lastDepth = ts; k4a_image_release(d);
                }
                IntPtr c = k4a_capture_get_color_image(cap);
                if (c != IntPtr.Zero) {
                    ulong ts = k4a_image_get_device_timestamp_usec(c); r.ColorFrames++; colorBytes += (long)k4a_image_get_size(c).ToUInt64();
                    if (lastColor != 0) { double gap = ts - lastColor; if (gap > r.MaxColorGapMs * 1000) r.MaxColorGapMs = gap / 1000; if (gap > framePeriodUs * 1.5) r.ColorGaps += (int)Math.Round(gap / framePeriodUs) - 1; }
                    lastColor = ts; k4a_image_release(c);
                }
                k4a_capture_release(cap);
            }
            if (run != null) {
                r.Seconds = run.Elapsed.TotalSeconds; proc.Refresh(); r.CpuSeconds = (proc.TotalProcessorTime - cpu0).TotalSeconds;
                r.DepthFps = r.DepthFrames / r.Seconds; r.ColorFps = r.ColorFrames / r.Seconds; r.ColorMBps = colorBytes / 1048576.0 / r.Seconds;
            }
            sw.Restart(); k4a_device_stop_cameras(h); r.StopMs = sw.Elapsed.TotalMilliseconds;
        } finally { k4a_device_close(h); }
        return r;
    }
}
"@

# name, colorFormat, colorRes, depthMode, fps
$tests = @(
    @('Depth NFOV unbinned @30 (no color)',        0, 0, 2, 2),
    @('Depth WFOV unbinned @15 (no color)',        0, 0, 4, 1),
    @('NFOV + color 1080p MJPEG @30',              0, 2, 2, 2),
    @('NFOV + color 2160p MJPEG @30',              0, 5, 2, 2),
    @('NFOV + color 1080p BGRA @30 (CPU decode)',  3, 2, 2, 2),
    @('NFOV + color 2160p BGRA @30 (CPU decode)',  3, 5, 2, 2)
)

$gpuSeen = @{}
$rows = foreach ($t in $tests) {
    $name, $cf, $cr, $dm, $fps = $t
    # While the test runs, a background job asks nvidia-smi whether this process is on the NVIDIA GPU
    $job = $null
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        $job = Start-Job -ArgumentList $PID -ScriptBlock { param($p) Start-Sleep 4; (nvidia-smi --query-compute-apps=pid --format=csv,noheader 2>$null) + (nvidia-smi 2>$null | Select-String " $p ") | Out-String }
    }
    $r = [K4ABench]::Run($cf, $cr, $dm, $fps, $Seconds)
    if ($job) { $o = Receive-Job $job -Wait; Remove-Job $job; $gpuSeen[$name] = [bool]($o -match "\b$PID\b") }
    $target = @{2 = 30; 1 = 15; 0 = 5}[$fps]
    [pscustomobject]@{
        Label = $Label; Test = $name; TargetFps = $target
        DepthFps = [math]::Round($r.DepthFps, 2); ColorFps = [math]::Round($r.ColorFps, 2)
        DroppedDepth = $r.DepthGaps; DroppedColor = $r.ColorGaps
        MaxGapMs = [math]::Round([math]::Max($r.MaxDepthGapMs, $r.MaxColorGapMs), 1)
        CpuPct1Core = [math]::Round($r.CpuSeconds / $r.Seconds * 100, 0)
        OpenMs = [math]::Round($r.OpenMs); StartMs = [math]::Round($r.StartMs); FirstFrameMs = [math]::Round($r.FirstCaptureMs); StopMs = [math]::Round($r.StopMs)
        ColorMBps = [math]::Round($r.ColorMBps, 1); OnNvidia = $gpuSeen[$name]
    }
    Start-Sleep -Milliseconds 800
}
$rows | Format-Table Test, DepthFps, ColorFps, DroppedDepth, DroppedColor, MaxGapMs, CpuPct1Core, StartMs, FirstFrameMs, OnNvidia -AutoSize | Out-String -Width 220
$csv = Join-Path (Split-Path $PSScriptRoot -Parent) ("recordings\benchmark_{0}_{1}.csv" -f $Label, (Get-Date -Format 'yyyy-MM-dd'))
$rows | Export-Csv $csv -NoTypeInformation
"Saved $csv"
