# Azure Kinect DK: USB Transport & Data Encoding

How the device sends data to the PC, worked out by reading the open-source SDK
(https://github.com/microsoft/Azure-Kinect-Sensor-SDK, tag v1.4.2, MIT licence) on 2026-12-17.
File names below are paths in that repo. Items marked *(inferred)* are my own deduction from
the numbers, not something the source states.

## 1. The big picture
The Kinect is a USB hub with separate USB devices behind it (all vendor ID 0x045E):

| USB device | PID | What it carries | How the PC talks to it |
|---|---|---|---|
| Depth processor | 0x097C | raw depth-sensor frames + depth commands | custom protocol over **USB bulk transfers** (libusb / WinUSB) |
| Color + IMU processor | 0x097D | color video; IMU samples; sync settings | video: standard **UVC** webcam. IMU + commands: same custom bulk protocol on a second interface |
| Microphone array | 0x097E | 7-channel audio | standard **USB Audio Class 2.0** |

So there is no "serial port". Everything is USB: two standard classes (video, audio) plus one
Microsoft-specific command/stream protocol used for depth and IMU.

## 2. The custom command protocol (depth + IMU)
Source: `src/usbcommand/usbcommand.c`, `usb_cmd_priv.h`. All values little-endian.

Endpoints:
| | Interface | Commands out (PC→device) | Responses in | Streaming data in |
|---|---|---|---|---|
| Depth processor | 0 | 0x02 | 0x81 | 0x83 |
| Color/IMU processor | 2 | 0x04 | 0x83 | 0x82 |

Every command is a 3-step exchange on bulk endpoints (2 s timeout each):
1. **PC sends a command packet**: a 20-byte header + up to 128 bytes of arguments

   | Bytes | Field | Value |
   |---|---|---|
   | 0–3 | packet_type | 0x06022009 |
   | 4–7 | transaction_id | counter, +1 per command |
   | 8–11 | payload_size | size of the data phase |
   | 12–15 | command | command code (see below) |
   | 16–19 | reserved | 0 |
2. **Optional data phase**: payload_size bytes, either to the device or back from it
3. **Device sends a 16-byte response**: packet_type 0x0A6FE000, the same transaction_id, a status
   code (0 = success), reserved 0. The SDK checks that the type and transaction ID match.

Depth processor commands (`src/depth_mcu/depthcommands.h`): reset 0x00, get version 0x02,
depth start 0x09 / stop 0x0A, get NV data 0x22, **set mode 0xE1**, power off 0xEF / on 0xF0,
**stream start 0xF1** / stop 0xF2, **set FPS 0x103**, read calibration 0x111, read serial number 0x115,
component versions 0x201, firmware download 0x202, firmware update status 0x203.

Color/IMU processor commands (`src/color_mcu/colorcommands.h`): reset 0x80000000,
set / get sync config 0x80000001 / 0x80000002, **IMU stream start 0x80000003** / stop 0x80000004,
get sync-jack state 0x80000006.

## 3. Depth streaming
Source: `src/depth_mcu/depth_mcu.c`, `src/depth/depth.c`, `src/usbcommand/usbstreaming.c`, `src/dewrapper/dewrapper.c`.

Start sequence: set mode → read calibration → set FPS (30, 15 or 5) → depth start → stream start.
Then the PC keeps up to 8 bulk-read requests queued on the stream endpoint. **Each request returns
exactly one raw frame** (frame size rounded up to a multiple of 1024 bytes for USB 3).

What comes over the wire is **not** a depth image. It's the raw sensor output, compressed:

| SDK mode | Device mode | Raw frame size | Encoding | On the wire at max FPS |
|---|---|---|---|---|
| NFOV unbinned **and** NFOV 2×2 binned | 4 | 5,310,760 B | 12-bit compressed | 151.9 MB/s @30 |
| WFOV 2×2 binned | 7 | 3,777,232 B | 12-bit compressed | 108.1 MB/s @30 |
| WFOV unbinned | 5 | 9,438,664 B | 8-bit compressed | 135.0 MB/s @15 |
| Passive IR | 3 | 1,678,024 B | 12-bit compressed | 48.0 MB/s @30 |

(1 MB = 1,048,576 bytes, same as SPECS.md.)

- *(inferred)* The sizes match **9 raw sensor images per depth frame** (Microsoft's docs say 9 IR
  pulses per frame) at about 1.6 bytes per pixel, or 1 byte per pixel in WFOV unbinned, plus a
  small amount of metadata. Passive IR is a single image. E.g. NFOV: 9 × 640×576 × 1.6 = 5,308,416.
- NFOV 2×2 binned sends the same raw data as unbinned. The binning happens on the PC.
- The PC's **depth engine** (`depthengine_2_0.dll`, closed source, runs on the GPU) turns each raw
  frame into two 16-bit images: depth in millimetres (DEPTH16) and IR (IR16). It also reports the
  sensor temperature, two laser temperatures and the timestamp.
- The exact bit layout of the "12-bit compressed" raw format is inside the closed-source depth
  engine, so the SDK source can't tell us more than this.

**This changes the data-rate picture**: the depth camera puts 3–15× more data on the USB cable than
ends up in a recording (e.g. 151.9 MB/s on the wire vs 42.3 MB/s recorded for NFOV unbinned).

## 4. IMU streaming
Source: `src/imu/imu.c`, `include/k4ainternal/color_mcu.h`.

After "IMU stream start", the PC reads packets of at most 252 bytes from the stream endpoint.
Each packet (byte-packed, little-endian):

| Bytes | Field |
|---|---|
| 0–3 | temperature reporting period in μs (comment in source: 19.23 ms = 52 Hz) |
| 4–5 | temperature sensitivity |
| 6–7 | temperature raw value (int16). °C = value / 256 + 15 |
| 8–9 | gyro sensitivity (scale factor per count) |
| 10–13 | gyro sample period in μs |
| 14–17 | gyro sample count N (max 8) |
| 18–19 | accel sensitivity (scale factor per count) |
| 20–23 | accel sample period in μs |
| 24–27 | accel sample count M (max 8) |
| 28… | N gyro samples, then M accel samples, 14 bytes each |

Each sample: 8-byte timestamp (90 kHz ticks) + three signed 16-bit values (x, y, z).

Decoding done by the SDK:
- gyro (rad/s) = raw × sensitivity × (π/180) / 1,000,000
- accel (m/s²) = raw × sensitivity × 9.81 / 1,000,000
- then a per-device calibration (bias + mixing matrix, temperature-dependent) is applied
- The scale factor is sent **in every packet**, so the range is set by firmware.

Measured on our device (2026-12-17, `code/read_imu.ps1`):
- 1,658 samples/s reach the application, 600–612 μs apart. So each packet carries 8 gyro + 8 accel
  samples and packets arrive at 208 Hz (Microsoft's "reported at 208 Hz" is the packet rate).
- Step sizes: 0.478 mg/count → **±16 g**; 34.3 mdps/count → **±1000 °/s**.

Data rate: 1,664 samples/s × 2 sensors × 14 B + 208 × 28 B headers ≈ 52 kB/s.

## 5. Color camera
Source: `src/color/mfcamerareader.cpp` (Windows).
- Standard UVC. On Windows the SDK reads it through Media Foundation, like any webcam.
- Native formats MJPEG / NV12 / YUY2. BGRA is produced on the PC by decoding MJPEG.
- Settings (exposure, white balance, brightness…) are standard UVC/Windows camera controls.
  Windows expresses exposure as powers of 2 seconds, which is why the SDK has a lookup table.
- Each frame carries extra metadata with a device timestamp (90 kHz ticks) and the USB
  start-of-frame time, which the SDK uses to line color up with depth.

## 6. Timestamps & synchronization
- Depth, color and IMU all stamp data with the **same 90 kHz device clock**. The SDK converts to
  microseconds: μs = ticks × 100 / 9. Depth timestamps mark the centre of exposure.
- The SDK also adds a PC-side timestamp when each USB transfer completes.
- Sync config sent to the color/IMU processor (command 0x80000001): mode (standalone / master /
  subordinate), subordinate delay off master, depth delay off color (both in 90 kHz ticks),
  and whether the streaming LED is on.
- Command 0x80000006 reports whether a cable is plugged into sync-in (bit 0) and sync-out (bit 1).

## 7. Calibration
- Factory calibration is read from the depth processor (command 0x111) as a **JSON** document and
  parsed by `src/calibration/calibration.c`. It holds camera intrinsics, the offsets between
  sensors, and the IMU calibration. The SDK exposes it via `k4a_device_get_raw_calibration`.
