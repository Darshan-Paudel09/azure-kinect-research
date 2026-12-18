# Project Notes

## Goals (2026-12-16)
Figure out:
- What every sensor does and how to read from it
- All the settings options
- Specs: resolution, range, frame rate, accuracy per sensor
- Data rate (how much data per second)
- Transport protocol: how data is transmitted, encoded, and decoded

## Findings
- **2026-12-17**: Device is plugged in and recognized by Windows 11 with built-in drivers.
  Serial 000549301312. All devices OK: Depth Camera (PID 097C), 4K Camera (PID 097D),
  Microphone Array + HID (PID 097E), USB 3 hub (097A) + USB 2 hub (097B).
- Microsoft retired Azure Kinect DK in Aug 2024. SDK 1.4.2 is the final version but still works.
  The successor is the Orbbec Femto Bolt, which uses the same sensor.

## Firmware versions
| Date | RGB | Depth | Audio | Depth config | Notes |
|---|---|---|---|---|---|
| 2026-12-17 (as received) | 1.6.110 | 1.6.79 | 1.6.14 | 6109.7 | Production build, Microsoft cert |
| SDK 1.4.2 bundled file | 1.6.110 | 1.6.80 | 1.6.14 | 6109.7 | `AzureKinectDK_Fw_1.6.110_80_14_6109.07_5006.27.bin` |

| 2026-12-17 (after update) | 1.6.110 | 1.6.80 | 1.6.14 | 6109.7 | Updated with AzureKinectFirmwareTool, SUCCESS |

## Measurements
- **2026-12-17 test recording**: k4arecorder, 5 s, color 1080p (MJPEG) + depth NFOV unbinned + IR + IMU @30 fps
  → 302.6 MB ≈ **60 MB/s** on disk. Rough split: depth 22 MB/s + IR 22 MB/s (raw 16-bit),
  which leaves ~16 MB/s for compressed 1080p MJPEG color. Confirmed by the per-mode test below
  (depth+IR 42.3 + color 1080p 19.7 ≈ 62 MB/s).
- **Per-mode data rates** (10 s each): see the SPECS.md table. All uncompressed modes match theory
  within 0.1 MB/s, so the device sends raw 16-bit depth/IR. MJPEG varies by scene: 1536p (18.0 MB/s)
  came out lower than 1080p (19.7 MB/s) on the same scene. Worth retesting with a busier scene.
- **Mic format** (Windows): 7 channels, 48 kHz, 32-bit, ≈1.3 MB/s.
- Depth is computed **on the PC's GPU** (the device sends raw IR). That matters for CPU/GPU load.

- **Protocol research (SDK source v1.4.2)**: see `docs/PROTOCOL.md`. Key points:
  - Depth and IMU use a Microsoft-specific bulk-transfer protocol; color is UVC; mics are UAC2.
  - The depth camera sends raw sensor frames (5.3 MB each in NFOV), so the USB cable carries up to
    ~152 MB/s for depth alone. My earlier "worst case ~120 MB/s" was wrong; it's ~210 MB/s.
  - NFOV binned and unbinned send identical raw data; binning is done on the PC.
  - The raw depth bit format is decoded by the closed-source `depthengine_2_0.dll`, so it can't be
    fully documented from the source.
- **Only one program can open the Kinect at a time.** `code/read_imu.ps1` failed with "device(s) are
  all unavailable" because Azure Kinect Viewer had the device open. Close the device in the Viewer first.

- **IMU measurement** (`code/read_imu.ps1`, 5 s at rest on the desk, 8,289 samples):
  - Rate 1,658 Hz; timestamp gaps 600 μs (5,969×), 611 μs (2,057×), 612 μs (258×). So all 1.6 kHz
    samples reach the PC, 8 per packet at 208 packets/s. IMU data rate ≈ 52 kB/s (earlier 6 kB/s was wrong).
  - Accel steps cluster at ≈0.0047 m/s² = 0.478 mg/count → ±16 g. Gyro steps at multiples of
    ≈0.0006 rad/s = 34.3 mdps/count → ±1000 °/s. Measured steps are ~2% under the datasheet values,
    which fits the per-device calibration matrix scaling the output.
  - Mean accel (−0.700, −0.163, −9.647) m/s², magnitude 9.67 (1.4% under 9.81). Gyro bias up to 0.009 rad/s.
  - Noise std: accel 0.028 / 0.027 / 0.026 m/s² (x/y/z); gyro 0.0015 / 0.0018 / 0.0017 rad/s. Temp 19.2 °C.
  - Method caveat: ranges are inferred from step sizes in calibrated output, not read from the raw
    packet. The LSM6DSM sensitivity table in the script is from memory; check it against ST's datasheet.

- **Datasheet check**: ST LSM6DSM datasheet (DocID028165 Rev 7, Table 3) confirms the sensitivity table
  used by `read_imu.ps1`. Noise density: gyro 3.8 mdps/√Hz, accel 130 μg/√Hz at ±16 g (the table text
  extracted scrambled, so the per-range noise rows are my best reading of it).
- **Factory calibration** (`docs/factory_calibration.json`): color camera at (−32.0, −2.2, 4.0) mm from
  the depth camera, rotation ≈ 5.1° about X (docs say 6° nominal). Accelerometer at (−50.9, 3.5, 1.4) mm.
  Color focal length 0.4789 × 4096 ≈ 1,961 px. Both lenses use the Brown-Conrady model.
- **Sync ports**: Microsoft's multi-camera sync page gives the trigger spec (5 V TTL, active high,
  > 8 μs, ≥ 8 mA, exactly 30/15/5 Hz) but says the sync-out pulse hasn't been characterized.
  The page contradicts itself on how many depth cameras can interleave at 160 μs (9 additional vs 10 total).

- **Modern build checks (2026-12-17)**: k4a.dll 65 exports, k4arecord.dll 40, same names as original.
  All four packaged binaries: ASLR + high-entropy + DEP on, CFG off, no vcruntime/msvcp imports.
- **Python bindings** (wheel k4a-0.0.2, Python 3.15.2, numpy 2.5.5): opens device, 30/30 captures,
  depth/IR/color/IMU read. Depth engine is loaded from `C:\Program Files\Azure Kinect SDK v1.4.2\...\bin`
  via `os.add_dll_directory`; k4a.dll searches only its own folder + added folders, **not PATH**.
- **Python functional tests**: `calibration_color_2d_to_depth_2d` returns valid=0 because the scene was
  closer than 0.5 m (NFOV minimum); retest with a target 1–3 m away. `depth_image_to_color_camera_custom`
  segfaults Python with both the original and modern k4a.dll; cause not found yet.
- **Python API transformation tests** are scene-dependent: "unexpectedly None" = the test pixel has no
  valid depth. `pixel_2d_to_pixel_2d`: original DLL 5 subtest fails, modern 0, same scene a minute apart.
- **Depth engine** SHA-256 34e514fab4186218aaf3d2875af434b610eb8786ace952b69b10c2b7fe125989,
  signed by Microsoft. Not redistributable; never in `modern-sdk/` or `dist/`.

## Still unknown
- ToF modulation frequencies (not in docs or SDK source)
- Raw depth frame bit layout (inside the closed-source depth engine)
- Sync-out voltage and pulse width (would need an oscilloscope)
- Actual USB-cable data rates are calculated from the SDK source, not captured

## Open questions
- What's the end goal for the data (body tracking, point clouds, recording)?
- Is it okay to update the device firmware?
