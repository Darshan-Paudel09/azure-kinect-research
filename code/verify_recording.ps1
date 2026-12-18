# Opens a Kinect .mkv recording with a chosen SDK build and reads every frame back,
# to prove the recording is valid and that playback works.
# Usage:  powershell -ExecutionPolicy Bypass -File code\verify_recording.ps1 -File <recording.mkv> [-BinDir <folder with k4arecord.dll>]
param(
    [Parameter(Mandatory)][string]$File,
    [string]$BinDir = 'C:\Program Files\Azure Kinect SDK v1.4.2\sdk\windows-desktop\amd64\release\bin'
)
$env:PATH = "$BinDir;$env:PATH"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class K4APlay {
    [DllImport("k4arecord.dll", CharSet = CharSet.Ansi)] static extern int k4a_playback_open(string path, out IntPtr handle);
    [DllImport("k4arecord.dll")] static extern void k4a_playback_close(IntPtr handle);
    [DllImport("k4arecord.dll")] static extern ulong k4a_playback_get_recording_length_usec(IntPtr handle);
    [DllImport("k4arecord.dll")] static extern int k4a_playback_get_next_capture(IntPtr handle, out IntPtr capture);
    [DllImport("k4arecord.dll")] static extern int k4a_playback_get_raw_calibration(IntPtr handle, byte[] data, ref UIntPtr size);
    [DllImport("k4a.dll")] static extern IntPtr k4a_capture_get_depth_image(IntPtr capture);
    [DllImport("k4a.dll")] static extern IntPtr k4a_capture_get_color_image(IntPtr capture);
    [DllImport("k4a.dll")] static extern IntPtr k4a_capture_get_ir_image(IntPtr capture);
    [DllImport("k4a.dll")] static extern int k4a_image_get_width_pixels(IntPtr image);
    [DllImport("k4a.dll")] static extern int k4a_image_get_height_pixels(IntPtr image);
    [DllImport("k4a.dll")] static extern UIntPtr k4a_image_get_size(IntPtr image);
    [DllImport("k4a.dll")] static extern IntPtr k4a_image_get_buffer(IntPtr image);
    [DllImport("k4a.dll")] static extern void k4a_image_release(IntPtr image);
    [DllImport("k4a.dll")] static extern void k4a_capture_release(IntPtr capture);

    public static string Run(string path) {
        IntPtr h;
        if (k4a_playback_open(path, out h) != 0) return "FAILED to open " + path;
        int captures = 0, depth = 0, color = 0, ir = 0, dw = 0, dh = 0, cw = 0, ch = 0; long depthSum = 0, depthPixels = 0;
        UIntPtr calSize = UIntPtr.Zero; k4a_playback_get_raw_calibration(h, null, ref calSize);
        double len = k4a_playback_get_recording_length_usec(h) / 1e6; IntPtr cap;
        while (k4a_playback_get_next_capture(h, out cap) == 0) {   // 0 = succeeded, 1 = end of file
            captures++;
            IntPtr d = k4a_capture_get_depth_image(cap);
            if (d != IntPtr.Zero) {
                depth++; dw = k4a_image_get_width_pixels(d); dh = k4a_image_get_height_pixels(d);
                if (depth == 10) {   // sample one frame: average of the valid depth values, in mm
                    int n = dw * dh; short[] px = new short[n]; Marshal.Copy(k4a_image_get_buffer(d), px, 0, n);
                    foreach (short v in px) if (v != 0) { depthSum += (ushort)v; depthPixels++; }
                }
                k4a_image_release(d);
            }
            IntPtr c = k4a_capture_get_color_image(cap);
            if (c != IntPtr.Zero) { color++; cw = k4a_image_get_width_pixels(c); ch = k4a_image_get_height_pixels(c); k4a_image_release(c); }
            IntPtr i = k4a_capture_get_ir_image(cap);
            if (i != IntPtr.Zero) { ir++; k4a_image_release(i); }
            k4a_capture_release(cap);
        }
        k4a_playback_close(h);
        return String.Format("OK  length {0:F2} s | captures {1} | depth {2} ({3}x{4}) | IR {5} | color {6} ({7}x{8}) | calibration {9} bytes | frame 10: {10} valid depth pixels, mean {11:F0} mm",
            len, captures, depth, dw, dh, ir, color, cw, ch, calSize.ToUInt64(), depthPixels, depthPixels > 0 ? (double)depthSum / depthPixels : 0);
    }
}
"@
[K4APlay]::Run((Resolve-Path $File).Path)
