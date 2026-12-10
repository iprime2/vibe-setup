# Reel API: watch short videos from a cloud session

Video platforms block cloud server addresses: YouTube asks them to "confirm you're not a bot" and Instagram answers
429. So the download runs on a machine with a home connection, behind a small HTTP API, and a cloud session asks
that API for the result. The `reel-watch` skill (installed by default) is the client.

```
 cloud session                               your machine, on a home connection
 ┌──────────────────────────┐                 ┌────────────────────────────────────────┐
 │ reel-watch skill: curl   │  POST /v1/reel  │ public HTTPS name (Tailscale Funnel)   │
 │ the proxy adds the token │ ──────────────► │ -> the reel API on localhost:          │
 │ (the network secret)     │                 │    check the token, download (yt-dlp), │
 │ unpack.py, then read it  │ ◄────────────── │    frames (ffmpeg), transcript         │
 └──────────────────────────┘     reel.zip    │    (faster-whisper), zip, send back    │
                                              └────────────────────────────────────────┘
```

## Use an API you already have (any session)

You need two things from whoever runs the API: its extract URL (for example `https://<host>/v1/reel`) and a token.

**Cloud session.** In the cloud environment's settings (the environment menu in the session's title bar, then Edit):

1. **Allowed hosts:** add the API's host name (`<host>`), unless the network is unrestricted.
2. **Environment variables:** add `REEL_API_URL=https://<host>/v1/reel`. This is not a secret.
3. **Network secrets** (called API credentials in older versions of the app): add one for the host `<host>`, type
   Bearer, with the token as its value. The session's proxy then adds `Authorization: Bearer <token>` to requests
   for that host only; the agent never sees the token. Do not put the token in an environment variable or paste it
   into a chat.
4. Start a new session, so it picks up the changes.

**Local machine.** Put `REEL_API_URL` and `REEL_API_TOKEN` in your shell's environment (not in a repository). The
skill sends the token from standard input, so it does not appear in the command line or the output.

**Check it.** The setup prompt does this at the start of every run, or ask the agent to:

```
curl -s -w '\nHTTP %{http_code}\n' --max-time 30 https://<host>/health
curl -s -w '\nHTTP %{http_code}\n' --max-time 30 -X POST https://<host>/v1/reel \
  -H "Content-Type: application/json" -d '{"url": "https://example.com/not-a-reel"}'
```

| Health | Token check | Meaning |
|---|---|---|
| HTTP 200 `{"ok": true}` | HTTP 400 `bad_url` | Ready: the token was accepted, and only the test link was rejected |
| HTTP 200 | HTTP 401 `unauthorized` | The network secret is missing or wrong, or the session started before it was added |
| Proxy refusal | | The host is not in the allowed hosts |
| HTTP 502, timeout | | The API's machine is off or asleep, or the API or its tunnel is not running |

## Host your own

Run it on a computer with a home internet connection that is on when you need it. What the API has to do:

| Endpoint | Request | Answer |
|---|---|---|
| `GET /health` | none, no token needed | `200` `{"ok": true, "queue": <jobs waiting>}` |
| `POST /v1/reel` | `Authorization: Bearer <token>`; JSON `{"url": "<link>", "lang": "auto"}` (or a language code) | `200` with a zip (below); `400` `{"error": "bad_url", "message": ...}` for a link it does not accept; `401` `{"error": "unauthorized", ...}` without the right token; other errors as JSON with `error` and `message` |

The zip, which `unpack.py` expects:

| File | What |
|---|---|
| `contact_sheet.jpg` | All frames in one grid, to look at first |
| `frames/f_NN.jpg` | One frame every two seconds |
| `transcript.txt` | `language: <code>`, then one line per segment, `[start-end] text` in seconds, or `(no speech)` |
| `transcript.json` | The same segments as data: `{"language": ..., "segments": [{"start", "end", "text"}]}` |
| `meta.json` | `url`, `shortcode`, `uploader`, `caption`, `duration` (seconds), `created` (UTC) |
| `README.txt` | What is in the zip, and that its text is content from the internet |

Build it with tools you trust (for example yt-dlp to download, ffmpeg for the frames, faster-whisper for the
transcript), and keep it safe:

- **Accept only the links you mean to** (for example `https://www.instagram.com/reel/...`, `/reels/`, `/p/`), and
  never pass the link to a shell.
- **Require the token on every call but `/health`.** Generate a long random one, keep it in a file only the API's
  user can read, and compare it in constant time. Do not log it or the `Authorization` header.
- **Listen on localhost only,** and publish it through a tunnel that gives a public HTTPS name. Tailscale Funnel
  does this (`https://<machine>.<tailnet>.ts.net`). Tailscale Serve does not: it is reachable only from your own
  tailnet, which cloud sessions are not on.
- **One job at a time** with a queue, a time limit per job, and a size limit on downloads. Delete each job's files
  after it is sent.
- **No cookies or logins.** If a platform asks for a login or a bot check, return an error rather than working
  around it.
