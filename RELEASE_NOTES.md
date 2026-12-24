Sable 1.6.0

**This is the last version you need to install by hand.** From now on, Sable updates itself.

Updates from inside Sable (PC and phone)
- A few seconds after Sable starts, and twice a day while it runs, it checks for a newer version. When there is one, a bar at the bottom says so (and, on the PC, "Update to X" in the status bar).
- **Update** shows the new version, its size and what's new, then downloads it with the full progress display: a bar, percentage, MB done of MB total, speed, time elapsed and time left, and **Stop**. It's a job in the status bar too.
- The download is checked (exact size, GitHub's SHA-256 fingerprint, every file unzips, and the new copy says the right version).
- PC: **Restart now** or **When I quit Sable**. Sable closes, the new version goes in place of the `App` folder, and Sable opens again. Your library, history, settings and covers aren't touched. If anything goes wrong, the old version is put back and Sable tells you why the next time it opens.
- Phone: the APK downloads, then Android's installer opens. The first time, Android asks you to allow installing apps from Sable.
- After an update, Sable says "Updated to X".
- Settings → About shows your version, **Check for updates** and **Update to X**.
- Nothing is downloaded without asking, and there's no "Windows protected your PC" warning (that only comes with browser downloads).

Tether
- Tether can now update Sable from the phone: Sable's tile shows "Update: X", and Tether downloads it on the PC, closes Sable properly, swaps it in and reopens it. Sable also shows up in Tether's "Found on this PC" list.
- `Sable.exe --quit` closes a running Sable properly (the book you're reading is saved first), and opens nothing if Sable isn't running.

PC: replace the `App` folder in `E:\Pictures\Sable\` with the new one. Phone: install `Sable-v1.6.0-android.apk` over the old one. After this, press Update instead.
