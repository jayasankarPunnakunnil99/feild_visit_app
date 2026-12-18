# Fieldlog

A two-screen Android app for recording shop visits during a route. Built with Flutter and Codex. Each visit has a shop name, one of four outcomes, an optional note, an optional shop-front photo and an automatic timestamp.

## Demo

[Watch the screen recording](screen_record.mp4)

## Run

Use Flutter 3.50.3 (Dart 3.14.3), a configured Android SDK and one running Android emulator or USB-connected device. From the repository root run **`flutter run`**. The first build needs internet for dependencies. No account, server or API key is needed.

## Try an outage

1. Enable airplane mode and turn off Wi-Fi. Tap **Log visit**, enter a shop, choose an outcome, attach a photo using **Camera** or **Gallery**, then save. Look for **Pending**.
2. Force-stop the app and reopen it offline on the same day. The visit should still be there.
3. Restore connectivity. The visit should change to **Synced**. Pull down or tap the sync icon to retry immediately.
4. To try a failed delivery while connected, enable **Simulate sync failure** in the overflow menu, log another visit, then turn the switch off. This demo switch resets on restart.

## How it works

Photos are resized to fit 1280 × 1280 and limited to 1 MiB after processing. The app saves the image as Base64 in the same SQLite row and includes it in the stub receipt. This trades extra storage for a single atomic save. Existing visits migrate without photos. Camera and gallery access still need an Android device check.

The form waits for a SQLite insert before closing. If saving fails, the form retains the entered values. The list uses local midnight boundaries, newest first. Its counts cover today only.

In [visits.dart](lib/visits.dart), every unsynced row doubles as a queued job, including older days. One worker sends in insertion order and stops on failure. A concurrent trigger requests another pass. [main.dart](lib/main.dart) triggers retries on startup, save, resume, connectivity changes, manual refresh and every 15 seconds while active.

The local stub uses network interface availability as a signal and writes a receipt keyed by visit ID before marking the visit synced. Replaying after an interruption cannot create a second receipt. **Synced** means the stub acknowledged the visit. No data leaves the phone and clearing app storage removes both tables.

## Checks

Run `flutter test` and `flutter analyze`. The storage tests reopen a real SQLite file after failure, verify the same photo is retried after a failed send, check that success stops retries and check the midnight boundary. The widget test checks form validation and the values passed to storage. These checks passed locally. An Android device run remains unverified because ADB was inaccessible.

## What I’d change next

For longer routes I’d move retries into Android WorkManager with network constraints and exponential backoff. Currently a visit saved just before the app closes waits for the next launch. A real service would also need a globally unique visit ID for safe retries across devices.
