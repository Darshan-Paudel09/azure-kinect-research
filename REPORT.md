# Azure Kinect DK: Sensor Report

**Author:** Darshan Paudel · **Date:** 2026-12-17 · **Device serial:** 000549301312

## Summary
The device is working on Windows 11 with Azure Kinect SDK 1.4.2 and current firmware. It has four
sensors: a time-of-flight depth camera, a 12 MP color camera, an IMU and a 7-microphone array.
The main findings:

- **Depth is computed on the PC, not the device.** The camera sends raw sensor frames over USB and
  the SDK turns them into depth on the graphics card. Depth alone puts up to ~152 MB/s on the cable.
- **Everything is USB 3; there is no serial port.** Color is a standard webcam (UVC), audio is a
  standard USB audio device, and depth + IMU use a Microsoft-specific protocol over USB bulk transfers.
- **Worst-case load is about 210 MB/s on the cable** (calculated), roughly half of what USB 3.0 carries in practice.
- **The IMU delivers 1.6 kHz samples** at ±16 g and ±1000 °/s. Microsoft's docs don't state the ranges; I measured them.

Sources are marked: **[doc]** Microsoft's official documentation, **[src]** the open-source SDK code,
**[meas]** measured on this device.

## 1. Setup status
- Windows uses built-in drivers. Installed Azure Kinect SDK 1.4.2, the final release (Microsoft
  discontinued the product in August 2024).
- Firmware: updated the depth camera from 1.6.79 to 1.6.80. Now RGB 1.6.110, depth 1.6.80, audio 1.6.14.
- Only one program can open the device at a time.

## 2. Depth camera [doc]
1 MP time-of-flight sensor (amplitude-modulated continuous wave), 850 nm infrared, two laser
illuminators (narrow and wide), global shutter, 3.5 μm pixels.

| Mode | Resolution | Field of view | Max FPS | Range | Exposure |
|---|---|---|---|---|---|
| NFOV unbinned | 640×576 | 75°×65° | 30 | 0.5–3.86 m | 12.8 ms |
| NFOV 2×2 binned | 320×288 | 75°×65° | 30 | 0.5–5.46 m | 12.8 ms |
| WFOV 2×2 binned | 512×512 | 120°×120° | 30 | 0.25–2.88 m | 12.8 ms |
| WFOV unbinned | 1024×1024 | 120°×120° | 15 | 0.25–2.21 m | 20.3 ms |
| Passive IR | 1024×1024 | n/a | 30 | n/a | 1.6 ms |

- Frame rates: 5, 15 or 30 FPS (WFOV unbinned: 5 or 15).
- **Accuracy:** systematic error < 11 mm + 0.1% of distance; random error ≤ 17 mm (std dev). These
  hold for 15–95% reflective surfaces and exclude multipath interference.
- **Output:** 16-bit depth in millimetres plus a 16-bit IR image. Invalid pixels are 0 (out of the
  lit area, IR too strong or too weak, multipath, filtered outliers).
- **Settings:** mode, frame rate, and depth delay relative to color. Exposure is fixed per mode.

## 3. Color camera [doc]
OV12A10 12 MP CMOS sensor, rolling shutter.

| Resolution | Aspect | Formats | Max FPS | Field of view |
|---|---|---|---|---|
| 3840×2160 | 16:9 | MJPEG | 30 | 90°×59° |
| 2560×1440 | 16:9 | MJPEG | 30 | 90°×59° |
| 1920×1080 | 16:9 | MJPEG | 30 | 90°×59° |
| 1280×720 | 16:9 | MJPEG, YUY2, NV12 | 30 | 90°×59° |
| 4096×3072 | 4:3 | MJPEG | 15 | 90°×74.3° |
| 2048×1536 | 4:3 | MJPEG | 30 | 90°×74.3° |

- BGRA output is available from the SDK, but it is decoded from MJPEG on the PC's CPU.
- **Settings:** exposure (auto or manual), gain, white balance, brightness, contrast, saturation,
  sharpness, backlight compensation, powerline frequency (50/60 Hz).

## 4. IMU
LSM6DSMUS accelerometer + gyroscope [doc].

| | Value | Source |
|---|---|---|
| Sample rate delivered to the PC | 1,658 samples/s, 600–612 μs apart | [meas] |
| USB packet rate | 208 Hz, 8 samples per packet | [doc] + [meas] |
| Accelerometer range | ±16 g (step 0.478 mg/count; datasheet 0.488) | [meas] |
| Gyroscope range | ±1000 °/s (step 34.3 mdps/count; datasheet 35) | [meas] |
| Accelerometer noise at rest | ≈ 0.027 m/s² (2.8 mg) per axis | [meas] |
| Gyroscope noise at rest | ≈ 0.0017 rad/s (0.10 °/s) per axis | [meas] |
| Temperature sensor | included, reported at 52 Hz | [src] |

- Microsoft's "reported at 208 Hz" is the packet rate; every 1.6 kHz sample reaches the application.
- The ranges are inferred from the step size between consecutive samples, matched against the ST
  datasheet. They aren't read directly from the raw packet.
- Noise was measured over 5 seconds on a desk and includes any desk vibration. It is in line with
  the datasheet's noise density (130 μg/√Hz, 3.8 mdps/√Hz).
- Axes: +X backward, +Y left, +Z down [doc]. No user settings.

## 5. Microphone array
- 7 microphones in a circle, USB Audio Class 2.0, all channels accessible [doc]
- Sensitivity −22 dBFS (94 dB SPL, 1 kHz), SNR > 65 dB, overload point 116 dB [doc]
- 48 kHz, 32-bit samples, 7 channels, as Windows reports it [meas]

## 6. Data rates
**Recorded on the PC** [meas], 10-second clips, 1 MB = 1,048,576 bytes:

| Stream | FPS | MB/s |
|---|---|---|
| Depth + IR, NFOV unbinned | 30 | 42.3 |
| Depth + IR, NFOV 2×2 binned | 30 | 10.5 |
| Depth + IR, WFOV 2×2 binned | 30 | 30.1 |
| Depth + IR, WFOV unbinned | 15 | 60.0 |
| Passive IR | 30 | 60.0 |
| Color 720p NV12 / YUY2 (uncompressed) | 30 | 39.6 / 52.7 |
| Color 720p / 1080p / 1440p / 2160p MJPEG | 30 | 10.2 / 19.7 / 32.1 / 56.2 |
| Color 1536p MJPEG | 30 | 18.0 |
| Color 3072p MJPEG | 15 | 39.1 |
| Microphones | n/a | ≈ 1.3 (calculated) |
| IMU | n/a | ≈ 0.05 (calculated) |

The uncompressed rates match resolution × bytes per pixel × FPS to within 0.1 MB/s. MJPEG rates
depend on the scene; these are from one fixed indoor scene.

**On the USB cable** [src], calculated from the raw frame sizes in the SDK source, not measured:

| Depth mode | Raw frame | MB/s at max FPS |
|---|---|---|
| NFOV (binned or unbinned) | 5,310,760 bytes | 151.9 |
| WFOV 2×2 binned | 3,777,232 bytes | 108.1 |
| WFOV unbinned | 9,438,664 bytes | 135.0 |
| Passive IR | 1,678,024 bytes | 48.0 |

Color and audio travel as recorded. Worst case ≈ 152 + 56 + 1.3 ≈ 210 MB/s.

## 7. How the data is transmitted and encoded [src]
The device is a USB 3 hub with three devices behind it (vendor ID 0x045E):

| Device | Carries | Protocol |
|---|---|---|
| Depth processor (PID 0x097C) | raw depth frames, depth commands | Microsoft-specific, USB bulk transfers |
| Color + IMU processor (0x097D) | color video; IMU; sync settings | UVC for video; same Microsoft protocol for IMU |
| Microphones (0x097E) | 7-channel audio | USB Audio Class 2.0 |

- **Commands:** the PC sends a 20-byte header (type 0x06022009, transaction counter, payload size,
  command code, reserved) plus arguments, then an optional data phase, then the device returns a
  16-byte status (type 0x0A6FE000, same transaction counter, status code).
- **Depth frames:** each bulk read returns one raw frame, labelled "12-bit compressed" in the source
  ("8-bit compressed" for WFOV unbinned). The frame sizes fit 9 raw sensor images per depth frame
  (my inference; Microsoft documents 9 IR pulses per frame). NFOV binned sends the same data as
  unbinned; binning happens on the PC.
- **Depth decoding:** done by `depthengine_2_0.dll` on the GPU. It is closed source, so the exact bit
  layout of a raw frame can't be documented.
- **IMU packets:** at most 252 bytes. A 28-byte header (temperature, scale factors, sample periods,
  sample counts), then up to 8 gyro and 8 accelerometer samples of 14 bytes each: a 64-bit timestamp
  and three signed 16-bit values. The SDK multiplies by the scale factor, then applies a per-device calibration.
- **Timestamps:** all sensors use one 90 kHz device clock. Depth is stamped at the centre of exposure.
- **Calibration:** stored on the device as JSON and read over the command protocol.

Full detail, including command codes and endpoint numbers: [docs/PROTOCOL.md](docs/PROTOCOL.md).

## 8. Geometry and sync
- Factory calibration of this device [meas]: the color camera sits 32 mm to the side of the depth
  camera and is tilted 5.1° relative to it (Microsoft's nominal figure is 6° [doc]). The
  accelerometer is about 51 mm from the depth camera.
- Sync ports [doc]: two 3.5 mm jacks (in and out) using ordinary audio cables under 10 m. Daisy chain
  of 1 master + up to 8 subordinates. External trigger: 5 V TTL, active high, pulse > 8 μs, at exactly
  30, 15 or 5 Hz. Depth captures on different devices should be offset by ≥ 160 μs.

## 9. Power and physical [doc]
Up to 5.9 W; USB-C for data, barrel jack or USB-C for power. 103 × 39 × 126 mm, 440 g. Operating
range 10–25 °C, 8–90% relative humidity.

## 10. What I couldn't determine
- The depth sensor's modulation frequencies (not in the docs or the source)
- The bit-level format of raw depth frames (closed-source depth engine)
- Sync-out voltage and pulse width (Microsoft says it hasn't characterized them)
- USB cable data rates are calculated from the source, not captured with a USB analyzer

## Files
| File | Contents |
|---|---|
| [SPECS.md](SPECS.md) | Full spec sheet with sources |
| [docs/PROTOCOL.md](docs/PROTOCOL.md) | USB protocol and encoding detail |
| [NOTES.md](NOTES.md), [CHANGELOG.md](CHANGELOG.md) | Working notes and log |
| `code/measure_data_rates.ps1` | Measures the recorded data rate of each mode |
| `code/read_imu.ps1` | Reads live IMU samples, reports rate and ranges |
| `code/dump_calibration.ps1` | Saves the factory calibration JSON |
| `recordings/`, `docs/factory_calibration.json` | Raw measurements |
