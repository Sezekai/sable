Sable 1.5.3

Scrolling
- Rebuilt how the mouse wheel moves the library and lists. Before, each wheel notch moved most of the way in the first frame and then crept the rest, so a run of notches looked like "a bit, then a jump". Now the list speeds up smoothly from a stop, keeps its speed while you keep turning the wheel, and slows to a stop without going past.
- It goes further per notch, and further still when you turn the wheel quickly.
- Covers fade in without an extra animation, and the hover zoom no longer adds a shadow, so there's less to draw while scrolling.

Updates
- Settings → About shows which Sable you have, with "Check for updates".
- A little after Sable starts (PC and phone), it checks GitHub. If there's a newer version, a bar at the bottom says so, with an Update button that opens the download page so you can install it yourself. × hides it until the next start.

Library
- Hovering over any book in the library now zooms it a touch, the same as in Continue reading.

History, Stats and Settings
- These screens have margins at the left, right and top, and their content is centred (up to a comfortable width) on wide windows.

Window
- The top bar is a little thinner, and the maximise button's icon is the same size as the others.

Search
- Typing in a search box can no longer trigger a one-key shortcut (such as hiding the side bar) as the box loses focus. Single-key shortcuts wait a moment after you've typed.

Settings on each device
- Reader settings (including each book's own settings) and Look settings are kept separately on the PC and on the phone. Sync only shares books, reading progress, history, tags, bookmarks and series details.

PC: replace the `App` folder in `E:\Pictures\Sable\` with the new one. Phone: install `Sable-v1.5.3-android.apk` over the old one.
