# PureBio Watch Twin

A Flutter prototype for a "mobile digital twin" that reads Samsung Watch vitals after they sync through:

`Samsung Watch -> Samsung Health -> Health Connect -> Flutter app`

## What is included

- A dashboard UI for heart rate, SpO2, blood pressure, and temperature
- A Health Connect service built with the Flutter `health` package
- Status labels (`Normal`, `Warning`, `Critical`, `Unavailable`)
- Recent history on each card
- Android Health Connect manifest and `MainActivity` changes

## Project status

This workspace did not have Flutter installed when the prototype was created, so the native Flutter boilerplate could not be generated or executed here.

The Dart source and Android Health Connect files are ready. On your machine:

1. Install Flutter and Android Studio.
2. From this folder, run `flutter create .` if you need the missing generated Flutter/Android files.
3. Run `flutter pub get`.
4. Make sure the generated Android package name matches the Kotlin path in `android/app/src/main/kotlin/com/purebio/digitaltwin/MainActivity.kt`.
5. Connect your Samsung phone, then run `flutter run`.

## Samsung phone setup

1. Update Samsung Health.
2. Install or update Health Connect.
3. Open Samsung Health and enable data sharing with Health Connect.
4. Launch the app and grant the requested Health Connect permissions.

## Notes

- This sample reads data that has already been synchronized to Health Connect.
- It is not direct real-time watch streaming.
- Temperature and blood pressure availability depends on what the watch, Samsung Health, and Health Connect actually expose on the phone.
- The threshold labels in the UI are sample monitoring ranges, not medical advice.
