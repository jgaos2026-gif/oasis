# AVA Three-Room Console

**Status:** interactive control-plane UI prototype; runtime integration pending.  
**Platforms:** Windows and Linux user-space (Next.js / Node.js).  

## Rooms

- **Controller (blue):** AVA command surface, Clip Brick dispatch, IronLink route visibility, owner approvals.
- **Proof (green):** SB688/SB689 admission, independent verification, integrity and recovery evidence.
- **Braid (purple):** Universal Braid topology, HOT/WARM/COLD/VAULT memory visualization, Stitch Bricks, Watchdog and Phoenix Patrol.

## Trust boundaries

Controller proposes; Proof independently verifies; Braid records and visualizes. The browser UI cannot execute operating-system commands. The included injection control is a synthetic local test only. It intentionally demonstrates fail-closed behavior when no authenticated AVA adapter is configured. It does not claim to connect to a running AVA process or create certified ledger evidence.

## AVA adapter work still required

Implement a versioned, authenticated local IPC adapter with request IDs, monotonic sequence numbers, replay rejection, bounded payloads/queues, timeouts, capability-scoped authorization, owner approval for protected actions, and independently recorded proof outcomes. Prefer a platform-neutral localhost transport or Unix domain socket abstraction with Windows named-pipe support behind one interface. Do not expose an unauthenticated network listener. Store credentials outside the repository.

## Linux compatibility

The console itself uses standard Next.js, React and Node.js APIs and contains no PowerShell dependency. The full OASIS foundation installer remains Windows-only. Linux support requires a separate Linux user-space installer/service adapter and CI job; this UI commit does not claim the whole system installs on Linux.

## Run and verify

From repository root:

```sh
npm ci
npm run typecheck
npm test
npm run build
npm run dev
```

Open the local Next.js URL and use the room tabs and synthetic injection test. A successful UI test is not an end-to-end AVA integration test.
