# Security

## Supported versions

Only the [latest release](https://github.com/cloudleide/Talky/releases/latest) gets fixes. Please update before reporting.

## Reporting a vulnerability

Report it privately through [**Report a vulnerability**](https://github.com/cloudleide/Talky/security/advisories/new). Do not open a public issue for it.

Please include the Talky version, the system, what an attacker needs and what they gain. Leave out private speech, transcripts and credentials. You will get an answer once a maintainer has looked at the report, and credit in the release notes if you want it.

## What matters most here

Talky records the microphone, holds the permission to send keystrokes to other apps, reads the text field it pasted into and downloads models. Reports in these areas are especially welcome:

- Text or audio leaving the machine, or being written somewhere it should not be.
- A way to make Talky paste into, or read from, something the user did not choose.
- A model or runtime download that is accepted without matching its pinned size and SHA-256 digest.
- Anything that lets a snippet, a dictionary entry or a settings file run code.

The public packages are not notarized and the Windows and Linux packages are unsigned. That is known and documented in the README. Compare downloads with `SHA256SUMS`.
