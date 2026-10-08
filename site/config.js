// Site settings: edit this file when you deploy (docs/WEBSITE.md). No build step.
window.STRINGS_SITE = {
  // Address players type in the "Server" field of the game's login screen.
  serverAddress: "stringsmmo.duckdns.org",
  // Website API (WebApi on the game server). "/api" when Caddy serves the site and the API
  // on the same domain; a full URL ("https://api.exemplo.com/api") otherwise.
  apiBase: "/api",
  // Client downloads. Files go in site/downloads/ (not committed) or any URL (GitHub Releases).
  downloads: [
    { id: "android", label: "Android", detail: "APK · Android 7 ou mais novo", file: "downloads/strings-android.apk" },
    { id: "windows", label: "Windows", detail: "ZIP · Windows 10/11, 64 bits", file: "downloads/strings-windows.zip" }
  ],
  // Where the wiki lives (tools/wiki/build_wiki.py output, published next to the site).
  wikiUrl: "wiki/index.html",
  // Community links. Leave a URL empty to hide it.
  links: {
    discord: "https://discord.gg/M8xWqWCbnh",
    youtube: "",
    instagram: ""
  }
};
