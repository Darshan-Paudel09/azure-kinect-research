# Azure Kinect DK: Sensors & Specs

Legend: ✅ verified against Microsoft's official docs · 📏 measured on our device (serial 000549301312)
· ❓ not in the official docs, still to research.

Sources (all checked 2026-12-17; pages last updated 2024-08-28):
- [Hardware specification](https://learn.microsoft.com/en-us/previous-versions/azure/kinect-dk/hardware-specification)
- [Depth camera](https://learn.microsoft.com/en-us/previous-versions/azure/kinect-dk/depth-camera)
- [Coordinate systems](https://learn.microsoft.com/en-us/previous-versions/azure/kinect-dk/coordinate-systems)

## Overview of sensors
| Sensor | Part / technology | USB device (VID 0x045E) |
|---|---|---|
| Depth camera | 1 MP AMCW Time-of-Flight, 850 nm NIR, two laser diodes (narrow + wide) ✅ | PID 0x097C, USB 3.0 ✅ |
| Color camera | OV12A10 12 MP CMOS, rolling shutter ✅ | PID 0x097D, USB 3.0, UVC (works as a normal webcam) ✅ |
| IMU | LSM6DSMUS accelerometer + gyroscope ✅ | via SDK ❓ which interface |
| Microphones | 7-mic circular array ✅ | PID 0x097E, High-Speed USB, USB Audio Class 2.0 ✅ |
| Hubs | USB 3.1 Gen2 hub (0x097A) + USB 2.0 hub (0x097B) ✅ | |
| Sync ports | 3.5 mm sync in / sync out (daisy-chain several Kinects) ✅ | see "Sync ports" below |

## Depth camera ✅
| Mode | Resolution | FoV | FPS | Operating range* | Exposure |
|---|---|---|---|---|---|
| NFOV unbinned | 640×576 | 75°×65° | 0, 5, 15, 30 | 0.5–3.86 m | 12.8 ms |
| NFOV 2×2 binned (done in software) | 320×288 | 75°×65° | 0, 5, 15, 30 | 0.5–5.46 m | 12.8 ms |
| WFOV 2×2 binned | 512×512 | 120°×120° | 0, 5, 15, 30 | 0.25–2.88 m | 12.8 ms |
| WFOV unbinned | 1024×1024 | 120°×120° | 0, 5, 15 | 0.25–2.21 m | 20.3 ms |
| Passive IR | 1024×1024 | n/a | 0, 5, 15, 30 | n/a | 1.6 ms |

\*At 15–95% reflectivity at 850 nm, 2.2 μW/cm²/nm ambient. Depth may still be reported outside this range.

- **Accuracy**: systematic error < 11 mm + 0.1% of distance (without multipath); random error σ ≤ 17 mm
- **Pixel**: 3.5 μm × 3.5 μm; global shutter; automatic per-pixel gain
- **Timing** (per frame): 9 IR pulses, 125 μs pulse width, 8 idle periods (1450 μs idle; 2390 μs in WFOV unbinned)
- **How depth is made**: the camera sends *raw modulated IR* to the PC, and the SDK's **depth engine runs
  on the GPU** to compute depth. That's why the SDK needs a GPU.
- **Output**: 16-bit depth in millimetres, plus 16-bit IR ("clean IR") image
- **Invalid pixels** (reported as 0): outside the illumination mask (hexagon in NFOV, circle in WFOV),
  saturated IR, too-weak IR, outlier filter, multipath interference (corners, edges, fast motion)
- Modulation frequencies ❓ (docs only say "higher modulation frequencies")

## Color camera ✅
| Resolution | Aspect | Formats | FPS | FoV (H×V) |
|---|---|---|---|---|
| 3840×2160 | 16:9 | MJPEG | 0, 5, 15, 30 | 90°×59° |
| 2560×1440 | 16:9 | MJPEG | 0, 5, 15, 30 | 90°×59° |
| 1920×1080 | 16:9 | MJPEG | 0, 5, 15, 30 | 90°×59° |
| 1280×720 | 16:9 | MJPEG / YUY2 / NV12 | 0, 5, 15, 30 | 90°×59° |
| 4096×3072 | 4:3 | MJPEG | 0, 5, 15 | 90°×74.3° |
| 2048×1536 | 4:3 | MJPEG | 0, 5, 15, 30 | 90°×74.3° |

- Color space BT.601 full range [0–255]; MJPEG uses 4:2:2 chroma subsampling
- **BGRA32** is *not* a device format: the SDK decodes MJPEG to BGRA on the PC's CPU (extra CPU load)
- Settings: exposure (auto, or manual 2 μs–200,000 μs), gain (0–255), white balance, brightness, contrast,
  saturation, sharpness, backlight compensation, powerline frequency (50/60 Hz)

## IMU
- LSM6DSMUS; accel and gyro sampled together at **1.6 kHz**, reported to the PC at **208 Hz** ✅
- 📏 The SDK delivers **every 1.6 kHz sample**: 1,658 samples/s measured, timestamps 600–612 μs apart.
  The "208 Hz" is the USB *packet* rate: each packet carries 8 samples (208 × 8 = 1,664)
- 📏 **Accelerometer range ±16 g** (measured step 0.478 mg/count; LSM6DSM ±16 g setting is 0.488)
- 📏 **Gyroscope range ±1000 °/s** (measured step 34.3 mdps/count; LSM6DSM ±1000 dps setting is 35)
- 📏 Noise at rest on a desk, full 1.6 kHz rate (std dev): accel ≈ 0.027 m/s² (2.8 mg) per axis;
  gyro ≈ 0.0017 rad/s (0.10 °/s) per axis. Includes any vibration of the desk
- 📏 At rest it read (−0.70, −0.16, −9.65) m/s², magnitude 9.67. Z is negative because +Z points down
- Axes (right-handed): +X backward, +Y left, +Z down ✅. Gyro origin = depth camera origin ✅
- Raw samples are signed 16-bit counts; the device sends the scale factor with every packet (SDK source)
- Temperature is reported at 52 Hz (SDK source comment)
- Ranges were worked out with `code/read_imu.ps1` from the step size between samples, matched against
  the ST LSM6DSM datasheet (DocID028165 Rev 7, Table 3) ✅: accel 0.061 / 0.122 / 0.244 / 0.488 mg/LSB for
  ±2 / 4 / 8 / 16 g; gyro 4.375 / 8.75 / 17.5 / 35 / 70 mdps/LSB for ±125 / 250 / 500 / 1000 / 2000 dps
- Datasheet noise density: gyro 3.8 mdps/√Hz; accel 130 μg/√Hz at ±16 g. Our measured noise
  (0.10 °/s, 2.8 mg) is about what those predict over a few hundred Hz of bandwidth
- 1.66 kHz and 208 Hz are both standard LSM6DSM output data rates ✅

## Microphone array
- 7 channels, USB Audio Class 2.0, all 7 channels accessible ✅
- Sensitivity −22 dBFS (94 dB SPL, 1 kHz) · SNR > 65 dB · acoustic overload point 116 dB ✅
- Format: **48 kHz, 7 channels, 32-bit samples** 📏 (as Windows reports it; not given in the docs)

## Geometry ✅
- Camera axes: +X right, +Y down, +Z forward; units in mm
- The depth camera is tilted **6° down** relative to the color camera; the WFOV illuminator tilts another 1.3°
- 📏 Factory calibration of our device (`code/dump_calibration.ps1` → `docs/factory_calibration.json`),
  positions relative to the depth camera:
  - Color camera: offset (−32.0, −2.2, 4.0) mm, i.e. **32 mm to the side**; tilted **5.1°** (nominal 6°)
  - Accelerometer: offset (−50.9, 3.5, 1.4) mm, about 51 mm away. Gyro: treated as at the depth camera origin
  - Color lens: focal length ≈ 1,961 px at 4096×3072 (≈ 92° horizontal FoV). Lens model: Brown-Conrady,
    for both cameras

## Sync ports ✅
Source: [Multi-camera sync](https://learn.microsoft.com/en-us/previous-versions/azure/kinect-dk/multi-camera-sync)
- Two 3.5 mm jacks, Sync in and Sync out (under the plastic cover). Standard 3.5 mm audio cable,
  mono or stereo, under 10 m. Signal is on the tip; ring and sleeve are grounded
- Sync out is the color camera's VSync. Daisy chain: 1 master + up to 8 subordinates.
  Star (with a headphone splitter): 1 master + up to 2 subordinates. Start the master last
- External trigger into Sync in: active high, 5 V TTL/CMOS, pulse wider than 8 μs, able to drive ≥ 8 mA,
  at exactly 30, 15 or 5 Hz
- To stop depth lasers interfering, offset each camera's capture by ≥ 160 μs
- Manual exposure recommended (auto exposure pushes cameras out of sync)
- Sync-out voltage and pulse width ❓ (Microsoft says it hasn't characterized them)

## Data rates 📏
Measured 2026-12-17 with `code/measure_data_rates.ps1` (10 s clip per mode, file size ÷ length).
Raw CSV: `recordings/data_rates_2026-12-17.csv`. 1 MB = 1,048,576 bytes.

| Mode | FPS | Measured MB/s | Theory (uncompressed) |
|---|---|---|---|
| Depth+IR NFOV unbinned | 30 | 42.3 | 640×576×2 B×2 streams×30 = 42.2 |
| Depth+IR NFOV 2×2 binned | 30 | 10.5 | 10.5 |
| Depth+IR WFOV 2×2 binned | 30 | 30.1 | 30.0 |
| Depth+IR WFOV unbinned | 15 | 60.0 | 60.0 |
| Passive IR (IR only) | 30 | 60.0 | 1024×1024×2 B×30 = 60.0 |
| Color 720p NV12 | 30 | 39.6 | 1280×720×1.5 B×30 = 39.6 |
| Color 720p YUY2 | 30 | 52.7 | 1280×720×2 B×30 = 52.7 |
| Color 720p MJPEG | 30 | 10.2 | compressed, depends on the scene |
| Color 1080p MJPEG | 30 | 19.7 | compressed |
| Color 1440p MJPEG | 30 | 32.1 | compressed |
| Color 2160p MJPEG | 30 | 56.2 | compressed |
| Color 1536p MJPEG | 30 | 18.0 | compressed |
| Color 3072p MJPEG | 15 | 39.1 | compressed |
| Microphones | n/a | ≈1.3 | 7 ch × 48,000 × 4 B |
| Color 2160p as BGRA (on PC, after decode) | 30 | n/a | 3840×2160×4 B×30 ≈ 949 |

Takeaways:
- The table above is **what gets recorded on the PC**, after the SDK has processed the data.
  Depth/IR/NV12/YUY2 match the math exactly: 16-bit depth and IR images, uncompressed.
- MJPEG rates depend on what the camera sees. Ours were measured on a fixed indoor scene.

### What actually travels over the USB cable (from the SDK source, not measured)
The depth camera sends raw sensor frames, which are much bigger than the finished depth image:

| Depth mode | Raw frame | On the wire at max FPS | Recorded (above) |
|---|---|---|---|
| NFOV unbinned / NFOV 2×2 binned | 5,310,760 B | 151.9 MB/s @30 | 42.3 / 10.5 |
| WFOV 2×2 binned | 3,777,232 B | 108.1 MB/s @30 | 30.1 |
| WFOV unbinned | 9,438,664 B | 135.0 MB/s @15 | 60.0 |
| Passive IR | 1,678,024 B | 48.0 MB/s @30 | 60.0 |

- Color (MJPEG/NV12/YUY2) and audio travel as recorded. IMU is about 52 kB/s.
- Worst case on the cable ≈ 152 (NFOV depth) + 56 (2160p MJPEG) + 1.3 (mics) ≈ **210 MB/s**,
  about half of USB 3.0's real-world ~400 MB/s. This is why the Kinect needs USB 3 and a good host controller.

## Transport / "serial protocol"
Full write-up: [docs/PROTOCOL.md](docs/PROTOCOL.md) (from the SDK source code). Summary:
- USB 3 composite device; the depth and color cameras are separate USB 3.0 devices, mics on High-Speed USB ✅
- Color: standard UVC video, so any webcam app can read it without the SDK ✅
- Mics: standard USB Audio Class 2.0 ✅
- Depth and IMU: a Microsoft-specific protocol over USB bulk transfers. Commands are a 20-byte header
  (type 0x06022009, transaction ID, payload size, command code) + data + a 16-byte status response.
- Depth frames: one bulk transfer = one raw frame ("12-bit compressed", or "8-bit compressed" in WFOV
  unbinned). The closed-source depth engine on the PC's GPU decodes them to depth (mm) + IR.
- IMU packets: ≤ 252 bytes, a 28-byte header (scale factors, sample counts) + up to 8 gyro and 8 accel
  samples of 14 bytes each (64-bit timestamp + 3 × int16).
- All sensors share one 90 kHz device clock for timestamps.
- Factory calibration is stored on the device as JSON.
- LED status: solid white = OK; flashing white = no USB 3 data link; flashing amber = not enough power ✅

## Power & physical ✅
- Up to 5.9 W; barrel jack (4.5 mm OD / 3.0 mm ID / 0.6 mm pin) or a USB-C cable that carries power
  (≤ 1.5 m passive, ≥ 1.5 A)
- 103 × 39 × 126 mm, 440 g · 10–25 °C · 8–90% RH non-condensing · don't block the cooling channel
