# Tracker sign-in setup (AniList, MyAnimeList, Trakt, Simkl)

To sign in to a tracker, SkyStream needs an **API app** (a client ID, and
sometimes a secret) registered with that tracker. Official builds get these from
GitHub repository secrets when they're built. **A fork's builds have none.**
GitHub doesn't copy secrets to forks, so every tracker sign-in fails until
somebody adds them.

There are two fixes. You can use either one, or both.

| | Who does it | Rebuild needed |
|---|---|---|
| **A. In the app** | each person, once | no |
| **B. Repository secrets** | the repository owner, once | yes (run *Build & Release*) |

---

## A. In the app: "Use your own API app"

1. Go to **Settings → Accounts**.
2. A tracker that this build has no app for says *"Not set up in this build. Tap to add your own API app"*.
   Tap it, or tap the 🔑 key button on any tracker.
3. Follow the three steps in the dialog: open the page, create an app with the redirect URI shown, then paste the values and **Save**.
4. Tap the tracker again to sign in.

**Use built-in** in the same dialog deletes your own app's values and goes back to the build's.
The values are kept in the device's secure storage.

---

## Creating the API apps

Each app is free and takes about a minute. The **redirect URI must match exactly**.

| Tracker | Create the app at | Redirect URI | Values |
|---|---|---|---|
| AniList | <https://anilist.co/settings/developer> → *Create New Client* | `http://localhost` | Client ID (a number) |
| MyAnimeList | <https://myanimelist.net/apiconfig> → *Create ID* | `http://localhost` | Client ID, plus the Client Secret (optional) |
| Trakt | <https://trakt.tv/oauth/applications> → *New Application* | `urn:ietf:wg:oauth:2.0:oob` | Client ID **and** Client Secret |
| Simkl | <https://simkl.com/settings/developer/> → *Create new app* | `urn:ietf:wg:oauth:2.0:oob` | Client ID |

Notes:

- **MyAnimeList:** choose App Type **"other"**. Then the secret is optional and sign-in uses PKCE.
  If you choose "web", you must also enter the secret.
- **Trakt:** leave the *Javascript (CORS) origins* empty. No permissions are needed beyond the defaults.
- **Simkl:** SkyStream tries Simkl's newer device sign-in first. If Simkl doesn't accept the app there, SkyStream falls back to the PIN sign-in with the same Client ID.
- **AnimeSkip** (skip segments, optional): the client ID comes from <https://www.anime-skip.com/>. It is only set through secret B (`ANIMESKIP_CLIENT_ID`).

---

## B. Repository secrets (for official builds)

1. Open the repository on GitHub.
2. Go to **Settings → Secrets and variables → Actions → New repository secret**.
3. Add each value below. Use the exact names; leave out any you don't use.

| Secret | Value |
|---|---|
| `ANILIST_CLIENT_ID` | AniList Client ID |
| `MAL_CLIENT_ID` | MyAnimeList Client ID |
| `MAL_CLIENT_SECRET` | MyAnimeList Client Secret (only for a "web" app) |
| `TRAKT_CLIENT_ID` | Trakt Client ID |
| `TRAKT_CLIENT_SECRET` | Trakt Client Secret |
| `SIMKL_CLIENT_ID` | Simkl Client ID (used by the PIN sign-in) |
| `SIMKL_V2_CLIENT_ID` | Simkl Client ID for the newer device sign-in, if your app supports it (otherwise leave it out) |
| `SIMKL_CLIENT_SECRET` | Simkl Client Secret (optional) |
| `ANIMESKIP_CLIENT_ID` | AnimeSkip client ID (optional) |
| `TMDB_API_KEY` | TMDB key (optional; people can also enter one in the app) |
| `OPENSUBTITLES_API_KEY` | OpenSubtitles key (optional) |

4. Go to **Actions → Build & Release → Run workflow**.
   The workflow writes these secrets into `dart-defines.json` and builds every platform with them (see `.github/workflows/release.yml`).

The *CI* workflow builds without secrets on purpose. Its builds can't sign in to trackers unless people add their own app (A).

---

## Troubleshooting

| What you see | Usual cause |
|---|---|
| *"Not set up in this build"* | No client ID. Use A or B. |
| *"Couldn't sign in to X. Check the API app's client ID and redirect URI"* | A wrong client ID or secret, or a redirect URI that doesn't match the table above |
| AniList or MAL shows its own error page after login | The redirect URI isn't exactly `http://localhost` |
| Trakt code page says the code is invalid | It expired (10 minutes). Tap Trakt again. |
| MyAnimeList shows *Not logged in* after about a month | Its refresh token expired, and SkyStream signed you out. Sign in again. |
