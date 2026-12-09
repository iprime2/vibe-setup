## Paper trading only

This project trades on paper against real broker market data. These rules hold for every change:

- Never place, modify or cancel a real order, and never add code that calls a broker's order, position-modify or
  funds endpoints, even behind a flag, in a test, or "for later".
- Outbound network calls are limited to read-only market-data calls (any HTTP method, since some brokers' quote
  APIs use POST), the broker's daily token call, and notification webhooks, each listed in the endpoint allowlist.
  Anything else needs the owner's yes first, and goes into the allowlist with its test.
- Simulated fills use the real best bid for a sell and the real best ask for a buy: never the last traded price or
  the mid. Size beyond the top level fills at the next real depth levels, or partly; never at a better price.
- A quote with a zero or missing side, only one side, bid above ask (crossed), bid equal to ask (locked), or an
  exchange timestamp older than the set limit is unusable: no fill and no signal from it.
- Secrets live only in a gitignored `.env`. Never print, log, commit or echo them, including in error messages and
  exception text.
- Backtest and paper code share the same pricing and cost functions. When their behaviour diverges, write down
  where and why in the README.
- Use the `paper-trading-safety` skill's checklist before calling a change done.
