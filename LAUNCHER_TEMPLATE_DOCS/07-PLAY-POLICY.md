# Play policy notes for HOME-role launcher apps

This is planning guidance, not legal advice.

## Be honest about the app

- The Play listing must describe that the app is a launcher/home replacement.
- If it also downloads videos, say so and show real screenshots of that flow.
- If a gate blocks use until the HOME role is granted, describe that setup step
  in the listing or in a clearly linked FAQ.
- Use a support contact and hosted privacy policy/terms. Do not ship a Terms
  HTML file in the source ZIP.

## Permission/role requests

- Request the HOME role through a user action (the gate's Grant permission
  button calls `AppPlatform.requestDefaultHome()`).
- Do not silently set yourself as HOME.
- Do not revoke or replace the user's existing home app without consent.
- Explain why the role is needed: the launcher can only work as a home app.

## No review-time behaviour suppression

Do not implement any of the following:
- detecting Play reviewer accounts, emulator fingerprints, test lab or region;
- showing different functionality to reviewers than to users;
- delayed unlock that only activates after approval;
- hidden flags that change the permission flow after installation.

Those are review-time behaviour suppression / masquerading and can get the app
banned. The v4.1.1 gate is the same for every user and every reviewer.

## Ads

- Use your own AdMob app ID and ad unit IDs.
- Keep demo IDs only for local development.
- Disclose ads in the listing and data-safety form.
- Consent flow must run before ad requests.

## Data handling

- The app reads the installed app list, battery and storage info for launcher
  widgets. Disclose this.
- Firestore config collections are public-read by design; never put user data
  or secrets in them.
- Local launcher preferences (pinned/dock/hidden apps) stay on device.

## Broken-functionality rejections

If Play says "Your app doesn't open or load":
- First confirm the gate is drawn immediately (v4.0.6 fix).
- Then consider whether a first-open experience that shows only a setup gate is
  being interpreted as non-functional.
- The compliant fix is to make the app genuinely usable or clearly explain the
  setup step, not to hide the gate from reviewers.
