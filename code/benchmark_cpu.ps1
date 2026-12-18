# Benchmarks the SDK's own image maths: depth -> 3D point cloud (runs on the CPU inside k4a.dll)
# and depth -> color-camera mapping (runs through the depth engine on the GPU).
# Uses the device only to read its calibration; the depth image is synthetic so results repeat.
# Usage:  powershell -ExecutionPolicy Bypass -File code\benchmark_cpu.ps1 [-BinDir <folder>] [-Label name] [-Iterations 300]
param(
    [string]$BinDir = 'C:\Program Files\Azure Kinect SDK v1.4.2\sdk\windows-desktop\amd64\release\bin',
    [string]$Label = 'original',
    [int]$Iterations = 300
)
$env:PATH = "$BinDir;$env:PATH"

Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class K4ACpu {
    [DllImport("k4a.dll")] static extern int k4a_device_open(uint index, out IntPtr handle);
    [DllImport("k4a.dll")] static extern void k4a_device_close(IntPtr handle);
    [DllImport("k4a.dll")] static extern int k4a_device_get_calibration(IntPtr handle, int depthMode, int colorRes, IntPtr calibration);
    [DllImport("k4a.dll")] static extern IntPtr k4a_transformation_create(IntPtr calibration);
    [DllImport("k4a.dll")] static extern void k4a_transformation_destroy(IntPtr tr);
    [DllImport("k4a.dll")] static extern int k4a_image_create(int format, int w, int h, int stride, out IntPtr image);
    [DllImport("k4a.dll")] static extern IntPtr k4a_image_get_buffer(IntPtr image);
    [DllImport("k4a.dll")] static extern void k4a_image_release(IntPtr image);
    [DllImport("k4a.dll")] static extern int k4a_transformation_depth_image_to_point_cloud(IntPtr tr, IntPtr depth, int camera, IntPtr xyz);
    [DllImport("k4a.dll")] static extern int k4a_transformation_depth_image_to_color_camera(IntPtr tr, IntPtr depth, IntPtr transformed);

    static IntPtr MakeDepth(int w, int h) {
        IntPtr img; if (k4a_image_create(4, w, h, w * 2, out img) != 0) throw new Exception("image_create failed");
        short[] px = new short[w * h];
        for (int i = 0; i < px.Length; i++) px[i] = (short)(500 + ((i * 7 + (i / w) * 13) % 3000));   // 0.5-3.5 m ramp
        Marshal.Copy(px, 0, k4a_image_get_buffer(img), px.Length); return img;
    }

    // depthMode: 2=NFOV_UNBINNED(640x576) 4=WFOV_UNBINNED(1024x1024); colorRes: 2=1080p 5=2160p
    public static string Run(int depthMode, int dw, int dh, int colorRes, int cw, int ch, int iterations) {
        IntPtr h; if (k4a_device_open(0, out h) != 0) throw new Exception("Could not open the Kinect (is another app using it?)");
        IntPtr cal = Marshal.AllocHGlobal(4096);
        try {
            if (k4a_device_get_calibration(h, depthMode, colorRes, cal) != 0) throw new Exception("get_calibration failed");
        } finally { k4a_device_close(h); }
        IntPtr tr = k4a_transformation_create(cal); if (tr == IntPtr.Zero) throw new Exception("transformation_create failed");
        IntPtr depth = MakeDepth(dw, dh), xyz, mapped;
        if (k4a_image_create(8, dw, dh, dw * 6, out xyz) != 0) throw new Exception("xyz image failed");
        if (k4a_image_create(4, cw, ch, cw * 2, out mapped) != 0) throw new Exception("mapped image failed");

        for (int i = 0; i < 20; i++) k4a_transformation_depth_image_to_point_cloud(tr, depth, 0, xyz);   // warm up
        var sw = Stopwatch.StartNew(); int bad = 0;
        for (int i = 0; i < iterations; i++) if (k4a_transformation_depth_image_to_point_cloud(tr, depth, 0, xyz) != 0) bad++;
        double pcMs = sw.Elapsed.TotalMilliseconds / iterations;
        short[] check = new short[6]; Marshal.Copy(k4a_image_get_buffer(xyz) + (dw * (dh / 2) + dw / 2) * 6, check, 0, 3);   // centre pixel x,y,z

        for (int i = 0; i < 10; i++) k4a_transformation_depth_image_to_color_camera(tr, depth, mapped);
        sw.Restart(); int bad2 = 0; int n2 = Math.Max(20, iterations / 3);
        for (int i = 0; i < n2; i++) if (k4a_transformation_depth_image_to_color_camera(tr, depth, mapped) != 0) bad2++;
        double mapMs = sw.Elapsed.TotalMilliseconds / n2;

        k4a_image_release(depth); k4a_image_release(xyz); k4a_image_release(mapped); k4a_transformation_destroy(tr); Marshal.FreeHGlobal(cal);
        return String.Format("{0:F3};{1:F3};{2};{3};{4},{5},{6}", pcMs, mapMs, bad, bad2, check[0], check[1], check[2]);
    }
}
"@

$tests = @(
    @('NFOV 640x576 -> 1080p',    2, 640, 576,   2, 1920, 1080),
    @('NFOV 640x576 -> 2160p',    2, 640, 576,   5, 3840, 2160),
    @('WFOV 1024x1024 -> 1080p',  4, 1024, 1024, 2, 1920, 1080)
)
$rows = foreach ($t in $tests) {
    $p = ([K4ACpu]::Run($t[1], $t[2], $t[3], $t[4], $t[5], $t[6], $Iterations)) -split ';'
    [pscustomobject]@{ Label = $Label; Test = $t[0]; PointCloudMs = [double]$p[0]; DepthToColorMs = [double]$p[1]
                       Errors = [int]$p[2] + [int]$p[3]; CentrePixelXYZmm = $p[4] }
}
$rows | Format-Table -AutoSize | Out-String -Width 200
$csv = Join-Path (Split-Path $PSScriptRoot -Parent) ("recordings\benchmark_cpu_{0}_{1}.csv" -f $Label, (Get-Date -Format 'yyyy-MM-dd'))
$rows | Export-Csv $csv -NoTypeInformation
"Saved $csv"
