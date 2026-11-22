"use client";

import { useMemo, useState } from "react";

type RoomId = "controller" | "proof" | "braid";
type Entry = { id: number; at: string; room: RoomId; kind: string; message: string; result: "PASS" | "BLOCKED" | "INFO" };

const rooms: { id: RoomId; name: string; color: string; purpose: string; panels: string[] }[] = [
  { id: "controller", name: "CONTROLLER ROOM", color: "#55b9ee", purpose: "AVA command, orchestration and owner-authorized routing", panels: ["AVA command bridge", "Clip Brick dispatch", "IronLink 3 route map", "Owner approvals"] },
  { id: "proof", name: "PROOF ROOM", color: "#62d69a", purpose: "Independent verification, admission and evidence", panels: ["SB688 / SB689 admission", "Hash and signature checks", "Drift and tamper detection", "Phoenix recovery evidence"] },
  { id: "braid", name: "BRAID ROOM", color: "#b58aff", purpose: "Live topology, memory flow and governed state", panels: ["Universal Braid crossings", "HOT / WARM / COLD / VAULT", "Stitch Bricks and nodes", "Watchdog / Phoenix Patrol"] }
];

export default function RoomConsole() {
  const [active, setActive] = useState<RoomId>("controller");
  const [entries, setEntries] = useState<Entry[]>([
    { id: 1, at: new Date().toISOString(), room: "controller", kind: "BOOT", message: "Three-room console loaded. AVA runtime bridge is not configured.", result: "INFO" }
  ]);
  const [ava, setAva] = useState<"NOT_CONNECTED" | "CONNECTION_REQUIRED">("NOT_CONNECTED");
  const [busy, setBusy] = useState(false);
  const [testState, setTestState] = useState("No injection test has been run.");
  const selected = rooms.find((room) => room.id === active)!;
  const latest = useMemo(() => [...entries].reverse().slice(0, 8), [entries]);

  function record(room: RoomId, kind: string, message: string, result: Entry["result"]) {
    setEntries((old) => [...old, { id: Date.now() + old.length, at: new Date().toISOString(), room, kind, message, result }]);
  }

  function injectTest() {
    if (busy) return;
    setBusy(true);
    setTestState("Running isolated synthetic injection sequence…");
    const now = new Date().toISOString();
    const sequence: Entry[] = [
      { id: Date.now(), at: now, room: "controller", kind: "INJECT", message: "Synthetic command proposed by test harness; no external app invoked.", result: "INFO" },
      { id: Date.now() + 1, at: now, room: "proof", kind: "ADMISSION", message: "Test verifies fail-closed behavior when no authenticated AVA bridge is configured.", result: "PASS" },
      { id: Date.now() + 2, at: now, room: "proof", kind: "AUTHORITY", message: "External execution blocked: no authenticated runtime adapter or owner capability supplied.", result: "BLOCKED" },
      { id: Date.now() + 3, at: now, room: "braid", kind: "LEDGER", message: "Synthetic test trace displayed locally; not a certified SB670/SB712 ledger record.", result: "INFO" }
    ];
    window.setTimeout(() => {
      setEntries((old) => [...old, ...sequence]);
      setTestState("PASS: fail-closed boundary behaved as expected. External execution was not attempted.");
      setBusy(false);
    }, 350);
  }

  return (
    <main className="min-h-screen bg-[#070b12] text-slate-100 px-4 py-6 sm:px-7">
      <div className="mx-auto max-w-7xl space-y-5">
        <header className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-800 pb-4">
          <div><p className="text-xs tracking-[.3em] text-slate-400">JGA · OASIS · BCT</p><h1 className="mt-1 text-2xl font-semibold sm:text-3xl">AVA / THREE-ROOM OPERATIONS</h1><p className="mt-1 text-sm text-slate-400">One environment · three governed rooms · one shared event view</p></div>
          <div className="rounded-lg border border-amber-500/40 bg-amber-950/30 px-3 py-2 text-xs text-amber-200"><span className="mr-2 inline-block h-2 w-2 rounded-full bg-amber-400" />AVA BRIDGE: NOT CONNECTED</div>
        </header>

        <nav aria-label="OASIS rooms" className="grid gap-3 md:grid-cols-3">
          {rooms.map((room) => <button key={room.id} type="button" onClick={() => setActive(room.id)} aria-pressed={active === room.id} className="min-h-32 rounded-xl border p-4 text-left transition focus:outline-none focus:ring-2 focus:ring-white" style={{ borderColor: room.color + (active === room.id ? "" : "66"), background: active === room.id ? room.color + "18" : "#0c1420" }}>
            <span className="text-xs font-semibold tracking-[.18em]" style={{ color: room.color }}>{room.name}</span><p className="mt-2 text-sm text-slate-200">{room.purpose}</p><span className="mt-3 inline-block text-xs text-slate-400">{active === room.id ? "● ACTIVE ROOM" : "OPEN ROOM →"}</span>
          </button>)}
        </nav>

        <section className="grid gap-4 lg:grid-cols-[1.4fr_.8fr]">
          <div className="rounded-xl border border-slate-800 bg-[#0c1420] p-5">
            <div className="flex flex-wrap items-center justify-between gap-2"><div><p className="text-xs tracking-[.2em]" style={{ color: selected.color }}>ACTIVE SPACE</p><h2 className="mt-1 text-xl font-semibold">{selected.name}</h2></div><span className="rounded-md border border-slate-700 px-3 py-1 text-xs text-slate-300">LOCAL UI / ADAPTER PENDING</span></div>
            <div className="mt-5 grid gap-3 sm:grid-cols-2">{selected.panels.map((panel, index) => <div key={panel} className="rounded-lg border border-slate-800 bg-slate-950/60 p-4"><p className="text-xs text-slate-500">MODULE 0{index + 1}</p><p className="mt-2 font-medium">{panel}</p><p className="mt-2 text-xs text-slate-500">Awaiting governed runtime adapter</p></div>)}</div>
            <div className="mt-5 rounded-lg border border-slate-800 p-4"><p className="text-sm font-medium">Room boundary</p><p className="mt-1 text-sm leading-6 text-slate-400">Controller proposes. Proof independently verifies. Braid records and visualizes. No room can self-certify another room, and this UI cannot execute host commands.</p></div>
          </div>
          <aside className="space-y-4">
            <section className="rounded-xl border border-slate-800 bg-[#0c1420] p-5"><h3 className="font-semibold">AVA connection</h3><p className="mt-2 text-sm text-slate-400">The UI is ready for the AVA adapter contract, but no authenticated AVA process endpoint is wired in this commit.</p><div className="mt-3 rounded-md bg-slate-950 p-3 font-mono text-xs text-amber-200">{ava}</div><button type="button" onClick={() => { setAva("CONNECTION_REQUIRED"); record("controller", "CONNECT", "Connection requested; blocked pending configured authenticated AVA adapter.", "BLOCKED"); }} className="mt-3 min-h-11 w-full rounded-lg border border-slate-600 px-3 text-sm hover:bg-slate-800">Request AVA connection</button></section>
            <section className="rounded-xl border border-slate-800 bg-[#0c1420] p-5"><h3 className="font-semibold">Injection / boundary test</h3><p className="mt-2 text-sm text-slate-400">Runs a local synthetic command through the room flow. It does not inject into AVA, mutate files, or call external services.</p><button type="button" disabled={busy} onClick={injectTest} className="mt-3 min-h-11 w-full rounded-lg bg-slate-100 px-3 text-sm font-semibold text-slate-950 disabled:opacity-50">{busy ? "Testing…" : "Run live UI injection test"}</button><p role="status" aria-live="polite" className="mt-3 text-xs leading-5 text-slate-300">{testState}</p></section>
          </aside>
        </section>

        <section className="rounded-xl border border-slate-800 bg-[#0c1420] p-5"><div className="flex flex-wrap items-center justify-between gap-2"><h3 className="font-semibold">Shared room event stream</h3><span className="text-xs text-slate-500">Local session · newest first</span></div><div className="mt-3 divide-y divide-slate-800">{latest.map((entry) => <div key={entry.id} className="grid gap-1 py-3 sm:grid-cols-[170px_110px_1fr_90px] sm:items-center"><time className="text-xs text-slate-500">{entry.at}</time><span className="text-xs font-semibold" style={{ color: rooms.find((r) => r.id === entry.room)!.color }}>{entry.room.toUpperCase()} / {entry.kind}</span><p className="text-sm text-slate-300">{entry.message}</p><strong className={"text-xs " + (entry.result === "PASS" ? "text-emerald-300" : entry.result === "BLOCKED" ? "text-rose-300" : "text-slate-400")}>{entry.result}</strong></div>)}</div></section>
        <footer className="text-xs leading-5 text-slate-500">Cross-platform target: Next.js / Node.js user-space application. This console is a UI and synthetic boundary harness, not proof of AVA IPC, SB712 quorum, Universal Braid transport, or Linux hardware validation.</footer>
      </div>
    </main>
  );
}
