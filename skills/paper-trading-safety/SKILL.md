---
name: paper-trading-safety
description: Safety checklist for a paper-trading project that reads real broker market data but must never trade for real - an outbound endpoint allowlist with a test that fails on any POST, PUT or DELETE outside it, no order paths, atomic state writes, one-instance locking (a new broker token kills the old one), stale-quote detection (zero, one-sided, crossed, locked or old quotes), exchange holidays and trading hours, and an injected clock for tests. Use when writing, reviewing or deploying code in a paper-trading project, adding a broker or data endpoint, or debugging fills, state or a dead session. Not for strategy research or live execution systems (the quant pack's skills cover those).
---

# Paper Trading Safety

## Overview

A paper trader runs against a real broker account and real market data, so one wrong call can place a real
order, and one wrong price makes every result fiction. This checklist keeps it on paper and keeps the paper
honest. The project's `CLAUDE.md` carries the short rules; this is how to meet them.

## 1. Outbound endpoint allowlist

- Keep one allowlist in code: method, host and path pattern for each permitted call. It covers read-only market-data
  calls (by any method: some brokers' quote APIs are POST), the daily token call and notification webhooks, and
  nothing else. A POST is allowed only as an exact method, host and path entry, never by a wildcard.
- Every HTTP call goes through one client that checks the allowlist before sending, and refuses anything else
  with an error that names the method and path (never the headers or body, which may hold secrets).
- **A test that fails when code introduces a write call outside the allowlist.** Two parts:
  - a static scan of the source tree for POST, PUT, PATCH and DELETE (`requests.post`, `httpx.post`,
    `method="POST"`, `session.request("DELETE", ...)`, `fetch(..., {method: "POST"})`) outside the allowlisted
    client, failing with file:line;
  - a runtime test that drives the client with a mocked transport and asserts that a call to a path outside the
    allowlist raises before anything is sent.
- Adding an endpoint is a reviewed change: the allowlist, its test and a one-line reason in the same pull
  request, after the owner's yes.

## 2. No order paths

- No function, class or module that builds or sends an order, a position change or a funds transfer, and no
  call to any broker SDK method or endpoint that sends to an order, position or funds endpoint (for example
  `place_order`, `modify_order`, `cancel_order`, `exit_position`, `convert_position`, `payout`, or a `/orders`,
  `/positions` or `/funds` path). Add the project's broker's names and paths to the static scan above. Keep the
  scan to broker calls: the paper engine's own simulated orders and margin model are fine.
- Simulated orders are plain data handled by the paper engine; they never reach the broker client.
- Credentials with trading permission are a risk even when unused: prefer a data-only key or a read-only
  permission set where the broker offers one.

## 3. Prices and fills

- Fill a simulated buy at the best ask and a sell at the best bid at the moment of the decision, plus the
  modelled costs. Never the last traded price or the mid.
- Size against the quoted depth; a fill larger than the top-of-book quantity walks the book or is partial.
- Pricing and cost functions are shared with the backtest (one module). A divergence is written down in the
  README with the reason.

## 4. Stale and bad quotes

- Treat a quote as unusable when bid or ask is zero or missing, only one side is present, bid > ask (crossed) or
  bid = ask (locked), or the quote's exchange timestamp is older than a set limit (seconds, per instrument).
- An unusable quote means no fill and no signal from it; count it in a metric, and alert when the rate jumps.
- Tests cover each case with fixed quotes.

## 5. State

- Write state atomically: write to a temporary file in the same directory, flush and fsync it, then `os.replace`
  it over the old file. A crash leaves the old state or the new one, never half of one.
- State has a schema version; reading an unknown version is an error, not a guess.
- Positions, cash and open simulated orders are rebuilt from state at start, and checked against the trade log.

## 6. One instance only

- A new broker token invalidates the previous one, so two running instances log each other out.
- Take an exclusive lock at start (an `fcntl.flock` on a lock file, or the equivalent) and exit with a clear message
  if it is held. Release it on exit; a stale lock from a dead process must not block a restart forever
  (`flock` releases on process death).
- Schedulers and restarts must not start a second copy: one service unit or one cron entry, not both.

## 7. Calendar and hours

- Load exchange holidays and special sessions from the exchange's published calendar, stored with its source
  and date. Never hard-code a list silently.
- Check trading hours and the pre-open and closing sessions in the exchange's time zone (`zoneinfo`), not the
  machine's.
- Expiry days move when they fall on a holiday; read them from the instrument master, not from a weekday rule.

## 8. Time is injected

- Every component takes a clock (a function returning an aware datetime) instead of calling `datetime.now()` or
  `time.time()` directly.
- Tests drive the clock: market open and close, a holiday, an expiry day, a token expiring mid-session, a quote
  going stale.

## 9. Secrets and logs

- Secrets only from the gitignored `.env`, read at start; `.env.example` lists the names with no values.
- Logs and error messages never contain tokens, keys or full request headers; redact before logging.
- CI runs with no secrets and no network (the pack's `.github/workflows/tests.yml`).

## Verify Before Done

- [ ] The allowlist test and the static write-call scan pass, and a deliberate POST outside the list fails them.
- [ ] No order, position-modify or funds call exists anywhere in the code.
- [ ] Fills use bid for sells and ask for buys, deeper levels for size; zero, one-sided, crossed, locked and stale
  quotes give no fill (tested).
- [ ] State writes are atomic; a second instance exits on the lock.
- [ ] Holidays, hours and expiry come from the exchange calendar and instrument master; the clock is injected.
- [ ] No secret in code, logs, errors or the repository; tests pass with no network and no secrets.
