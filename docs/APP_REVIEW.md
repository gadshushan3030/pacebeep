# App Review

What App Store Connect asks for under **App Review Information**.

## How the reviewer gets in

Every new account starts with three unscheduled workouts (`addStarterWorkouts` in `web/lib/workouts.ts`), so a reviewer who signs in with Apple or Google sees workouts right away, with no assistant and no demo credentials. "Try a 2-minute test first" on the sign-in screen works without any account.

If Apple asks for a demo account anyway, make one with a password (sign-up is closed while Google or Apple sign-in is on, so a script writes it). Against production, with the Neon connection string from Vercel → Storage:

```bash
DATABASE_URL='<Neon URL>' npm --prefix web run demo:account
```

It prints the email (`appreview@pacebeep.example`) and, the first time, a password, to put under **Sign-in required**. Safe to re-run: it resets the workouts, recreates the account if a reviewer deleted it, and keeps the password (set `DEMO_PASSWORD` to replace it).

## App Store Connect fields

- **Sign-in required**: off.
- **Notes**:

```
PaceBeep plays interval running workouts. Users plan them with their personal AI assistant (connected to our server), and the app plays them. No assistant is needed to review it: every new account starts with three workouts.

1. Tap "Sign in to PaceBeep", then "Continue with Apple" (or Google), and tap Allow.
2. Tap Start on "First intervals" (about 5 minutes). Beeps and voice cues mark the changes between running and resting.
3. Lock the screen: the cues continue, and a Live Activity shows the current interval on the Lock Screen and in the Dynamic Island.
4. At the end, rate how hard it felt; the run is sent back to the server.

"Try a 2-minute test first" on the sign-in screen works without an account.

Background audio (UIBackgroundModes audio): each workout is rendered into one audio track with the beeps at their exact times. The cues are what the runner listens to while running with the phone locked or in a pocket, so they must keep playing in the background. Audio plays only during a workout.

Apple Watch and HealthKit: if a paired Apple Watch has PaceBeep installed, starting a workout on the iPhone starts a workout session on the Watch (HKWorkoutSession), which shows the current interval (as on the Live Activity), its countdown and the heart rate, and taps the wrist as each interval begins. At the end, the average and maximum heart rate (for the run and each interval) and the distance are sent to our server with the run, so the runner's coach sees them, and the workout is saved in Health with the calories the Watch measured (PaceBeep reads active and resting energy only so they are saved with the workout; they are not sent to the server). PaceBeep reads no other Health data. The Watch app is optional; without a Watch the app works as before.

Connect an assistant and Paste a plan (new in 1.0.4): two optional ways to get workouts from the user's own AI assistant. Neither is needed to review the app. "Connect an assistant" (Home, under Built in) creates a private link and copies it to the clipboard; the user pastes it into a chat with their assistant, which can then read that user's runs (with heart rate, when a Watch recorded it) and suggest workouts. Only the user can create and share the link, a workout added through it waits for the user's approval in the app, and the link stops working after 30 days without use or when the user disconnects it on pacebeep.vercel.app. "Paste a plan" copies a text prompt to give to any chat and takes the chat's answer back with the system Paste button; Undo removes what was added.

Account deletion: Home → "Delete account" opens the account page on pacebeep.vercel.app, where "Delete my account" removes the account and all its data.
```
