# TOJI ROBOTICS — HC-06

This app matches the uploaded Arduino sketch `robot_car_v2.ino`.

## Arduino protocol implemented
- `F`, `B`, `L`, `R`: manual movement
- `S`: stop
- `X`: manual mode
- `Y`: obstacle avoidance mode
- `Z`: line following mode
- `0` through `9`: speed level
- `V`: manual horn ON
- `v`: manual horn OFF

Serial speed: **9600 baud**. Commands are sent as single ASCII characters (no newline required).

## Important behavior
- Direction controls are press-and-hold. Releasing the button sends `S`.
- Manual mode is selected by default after connection.
- The speed slider sends a single digit, not `V65` or another numeric string.
- Avoidance and line-following modes disable manual direction buttons in the UI.
- The STOP button sends `S`. In autonomous modes the Arduino sketch's loop continues driving according to that mode; choose Manual mode to stop autonomous movement.

## Cloud APK build (no local Flutter installation)
1. Create a GitHub repository.
2. Upload the contents of this folder, including the hidden `.github` folder.
3. Open the repository's Actions tab and enable GitHub Actions if asked.
4. Run **Build TOJI ROBOTICS APK** with **Run workflow**, or push to `main`.
5. When complete, open the workflow run and download the `TOJI-ROBOTICS-APK` artifact.
6. Unzip the artifact to get `app-release.apk`.

## Pairing
Pair HC-06 in Android Bluetooth settings first. Common PINs are `1234` or `0000`, depending on module configuration. The app lists already-paired devices.

## Notes / limitations
- This is the Flutter source project, not a prebuilt APK.
- The sketch's comment says HC05, but the serial protocol is compatible with HC-06 when wired/configured for 9600 baud.
- The Arduino's speed mapping is `maxSpd = 70 + level * 20` (except level 0 sets zero); levels 1–9 therefore change the PWM ceiling.
- The buzzer is a toggle protocol: app sends `V` once to turn on and `v` to turn off.
- Test with wheels lifted off the ground first. Check motor direction and STOP behavior before floor testing.
- `flutter_bluetooth_serial` compatibility can vary with newer Android/Flutter versions; verify cloud build and test on target phone.
