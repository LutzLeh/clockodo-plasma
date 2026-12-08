# Clockodo for Omarchy

This port runs the upstream Clockodo daemon as a systemd user service and connects
the Omarchy bar to it over the session bus. The same daemon handles the Clockodo
API, time calculations and safeguards around starting, stopping and switching
bookings. The Omarchy plugin uses Quickshell and works without KDE Plasma.

## Install

On Omarchy, with `uv`, Python 3.12 or later and a Secret Service provider
such as GNOME Keyring, run this from the checkout:

```sh
bash omarchy/install.sh
```

The script installs a user-local Python environment, systemd and D-Bus service
files and the bar plugin. It adds the widget to the right section of the bar.
Rerun the same command after updating the checkout.

Open the stopwatch icon in the bar. Enter your Clockodo email and the API key
from **Personal data**. The plugin passes the key through standard input to
the local bridge, and the daemon saves it in Secret Service after verification.
Choose a customer and service, optionally a project and description, and start
the timer. The popup also supports stopping and switching a running booking.
The bar takes its time from Clockodo, and the popup can turn scheduled network
sync on or off. With it turned off, refresh manually when needed.

## Dictate completed work

Open **Zeit diktieren** (Dictate time), start the microphone and stop it once
you have described one completed interval. For example, say “Gestern von neun
bis zehn Uhr Support für Musterkunde.” Voxtype transcribes the German dictation
on the computer in local Whisper mode. It uses an already installed
multilingual `small` or `base` model without changing the regular Voxtype
settings. PipeWire provides the microphone input. Each clip lasts at most
60 seconds and is discarded after processing or cancellation.

Review the draft, choose or correct the customer, project and service, and
click **Buchen** (Book time). Only this confirmation sends the structured
entry and its description to Clockodo. The form shows the Clockodo time zone
if available. Verify the date for a recording without an explicit date.
Overnight work, multiple tasks and breaks need separate drafts.

Fresh installations require connecting a Clockodo account before they can read
or book time. The upstream screen-lock reminder depends on the desktop emitting
`org.freedesktop.ScreenSaver.ActiveChanged`, which is not part of this port.

Use the Omarchy bar editor to move or remove the widget. To check the local
connection, run `omarchy-shell io.github.lutzleh.clockodo diagnostic`. It reports
the panel state without including account details.
