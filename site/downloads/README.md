Client builds served by the website (not committed; see docs/WEBSITE.md). tools/upload_builds.ps1
puts them here:

- `strings-android-v<build>.apk`, `strings-windows-v<build>.zip`: one name per release, never
  overwritten, so a download in progress never mixes two releases. The two newest stay.
- `latest.json`: `{"build": 8, "android": "...", "windows": "..."}`; the site's buttons use it.
- `strings-android.apk`, `strings-windows.zip`: the same files under the plain names from
  `site/config.js` (old links), swapped atomically.
