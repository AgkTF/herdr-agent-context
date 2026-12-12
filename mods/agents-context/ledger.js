// LEDGER (agents-context): the captain's ledger of crewmates, shown in the agents list.
// Not part of the shipped sheet-side mod: scripts/rebuild.sh copies this file unchanged.
// File format: version 1 of the captain skill's ledger file (RECIPE.md, "Captain ledger").
// A captain labels its own terminal crew.ledger=<absolute path>. The file shows only while its
// captain and session match that terminal's address and session key (rowsOf, keyOf). Its direct
// live children that the file lists get "Opus · high" after the name, a tint when they wait on
// the person, and a tooltip. Ledger rows that are closed, or not live children, follow as muted
// rows.
import { div, svg } from "gpui-kit";
import { h_flex } from "gpui-base";
import { readTextFile, watchFolder } from "herdr";

// Status word -> theme colour of the tint. Only rows that wait on the person get one.
const TINT = { blocked: "blocked", "to review": "done" };
const ALPHA = "14";
// Rescans the labels for new or removed ledger files, and polls a file whose watch failed.
const SCAN_MS = 1000;

const str = v => (typeof v === "string" ? v : v == null ? "" : String(v));
const modelText = r => `${str(r.model).trim().split(/\s+/)[0]} · ${r.thinking}`;
const tipOf = r => `${r.id} · ${r.status}\n${r.model} · ${r.thinking}: ${r.reason}`;
// The empty ledger: shows nothing.
const EMPTY = { captain: null, session: null, rows: [] };

// The session key of a terminal record, as the captain writes it into the ledger:
// "<foreground.pid>/<label usage.session>", the label empty when absent. The process ID changes
// when the agent exits; the label, the conversation ID from the status line, changes on /clear
// and stays behind after an exit. Null when the pid is not a number: no key.
function keyOf(k) {
  const pid = k.foreground?.pid;
  if (typeof pid !== "number") return null;
  const id = k.labels?.["usage.session"];
  return `${pid}/${typeof id === "string" ? id : ""}`;
}

// A parsed ledger file as { captain, session, rows }. session is the captain's session key (see
// keyOf), or null when it is not a non-empty string. A JSON object whose version is not 1 (also {}
// or one without rows): EMPTY, so the file shows nothing. Undefined when the JSON is not an
// object, or is version 1 without a rows array: a failed parse, so the last good rows stay. Rows
// without an address cannot match and are dropped.
function parse(data) {
  if (!data || typeof data !== "object") return undefined;
  if (data.version !== 1) return EMPTY;
  if (!Array.isArray(data.rows)) return undefined;
  const rows = data.rows.filter(r => r && typeof r === "object" && typeof r.address === "string" && r.address)
    .map(r => ({
      id: str(r.id), name: str(r.name), address: r.address, status: str(r.status),
      model: str(r.model), thinking: str(r.thinking), reason: str(r.reason),
      ctx: typeof r.ctx === "string" ? r.ctx : null,
    }));
  return {
    captain: typeof data.captain === "string" ? data.captain : null,
    session: typeof data.session === "string" && data.session ? data.session : null,
    rows,
  };
}

export class Ledger {
  // deps: { ctxOf, short, appIcon } from agents.js, so the context value reads the same.
  constructor(cx, persist, deps) {
    this.deps = deps;
    this.files = new Map(); // path -> { path, ledger, raw, watch, stopped, poll }
    this.byCaptain = new Map(); // captain terminal address -> path, from the last render
    this.keys = new Map(); // captain terminal address -> its session key, from the last render
    if (persist) cx.timer.every(SCAN_MS, cx => this.scan(cx));
  }

  // Called by rows() on each render: which terminals carry a ledger, where, and which session
  // runs in them now.
  sync(all) {
    this.byCaptain = new Map();
    this.keys = new Map();
    for (const k of all) {
      const path = k.labels?.["crew.ledger"];
      if (k.state !== "live" || typeof path !== "string" || !path.startsWith("/")) continue;
      this.byCaptain.set(k.address, path);
      this.keys.set(k.address, keyOf(k));
    }
  }

  // A terminal shows a ledger only when the file names it as captain and its session is the
  // terminal's current session key. A label can stay behind: on the old captain after a
  // takeover, and on a terminal where a new session starts after the captain's ended (also
  // after /clear). A file or terminal without a session key shows nothing.
  rowsOf(captain) {
    const ledger = this.files.get(this.byCaptain.get(captain))?.ledger;
    if (!ledger || ledger.captain !== captain || !ledger.session) return [];
    return ledger.session === this.keys.get(captain) ? ledger.rows : [];
  }

  // Starts a reader for each new ledger path and stops the ones no label names any more.
  scan(cx) {
    const wanted = new Set(this.byCaptain.values());
    for (const [path, file] of this.files) {
      if (wanted.has(path)) continue;
      file.stopped = true;
      file.watch?.cancel();
      this.files.delete(path);
    }
    for (const path of wanted) {
      const file = this.files.get(path);
      if (!file) this.start(path, cx);
      else if (file.poll) cx.spawn(async cx => { await this.load(file, cx); });
    }
  }

  start(path, cx) {
    const file = { path, ledger: EMPTY, raw: null, watch: null, stopped: false, poll: false };
    this.files.set(path, file);
    const dir = path.replace(/\/[^/]+$/, "") || "/";
    cx.spawn(async cx => {
      // Start each watch before reading, so a write between two watches is not lost.
      let due = true;
      while (!file.stopped) {
        let paths;
        try {
          file.watch = watchFolder(dir);
          if (due) await this.load(file, cx);
          paths = await file.watch;
        } catch {
          // The folder cannot be watched: scan() polls the file instead.
          file.poll = true;
          return;
        }
        // [] means the watch was released or reclaimed; the folder itself means "refresh all".
        due = !paths.length || paths.some(p => p === path || p === dir);
      }
    });
  }

  // A failed read or parse keeps the last good rows. An absent file shows none: the work-item
  // cleanup deletes it once the merge is proven, and the label can stay.
  async load(file, cx) {
    let text;
    try { text = await readTextFile(file.path); } catch { return; }
    if (file.stopped || text === file.raw) return;
    file.raw = text;
    let ledger = EMPTY;
    if (text != null) {
      try { ledger = parse(JSON.parse(text)); } catch { return; }
      if (ledger === undefined) return;
    }
    file.ledger = ledger;
    cx.notify();
  }

  // The ledger row of a live crewmate row, or null. k is its terminals() record; status its
  // live status. A crewmate is a direct child of a terminal that carries a ledger.
  live(t, k, status) {
    const rows = k.parent ? this.rowsOf(k.parent) : [];
    const r = [...rows].reverse().find(r => r.address === k.address && r.status !== "closed");
    if (!r) return null;
    const colour = status === "blocked" ? "blocked" : TINT[r.status];
    return {
      // The tint and tooltip on the row element.
      paint: el => el.when(Boolean(colour && t[colour]), el => el.bg(t[colour] + ALPHA)).tooltip(tipOf(r)),
      // The name, then the model and thinking, dim. The name truncates first.
      name: el => h_flex().flex_1().min_w(0).gap(6).pr(6).items_center().child(el)
        .child(div().flex_none().max_w(110).truncate().text_size(11).text_color(t.dim).child(modelText(r))),
    };
  }

  // The helper rows of one agent row, with each captain's closed tail after its own live
  // crewmates: ledger rows with status closed, or whose address is not a live child of that
  // captain, in file order. Works at any depth: a crewmate can be a captain too. kids: the
  // agent's helper entries from rows(); program: the agent's, for its tail's icons (crewmates
  // run the same program as a rule, and a closed terminal is gone); sub: draws one helper entry.
  weave(t, top, kids, program, sub) {
    if (!this.byCaptain.size) return kids.map(sub);
    const items = kids.map(k => ({ ...k, lines: [...k.lines] }));
    const caps = [{ top, address: top, depth: 0, at: -1, program }, ...items.flatMap((k, at) =>
      this.byCaptain.has(k.terminal.address) ? [{ top, address: k.terminal.address, depth: k.lines.length, at, program: k.terminal.program }] : [])];
    for (const cap of caps) {
      const live = new Set(items.filter(k => k.terminal.parent === cap.address).map(k => k.terminal.address));
      cap.tail = this.rowsOf(cap.address).filter(r => r.status === "closed" || !live.has(r.address));
      if (!cap.tail.length) continue;
      // The tree line goes on past the last live crewmate to the tail.
      for (let j = cap.at + 1; j < items.length && items[j].lines.length > cap.depth; j++) {
        const lines = items[j].lines;
        lines[cap.depth] = lines[cap.depth] === "└" ? "├" : lines[cap.depth] === "" ? "│" : lines[cap.depth];
      }
    }
    for (const cap of caps) {
      const own = cap.at < 0 ? [] : items[cap.at].lines;
      cap.lead = own.map((l, j) => (j < own.length - 1 ? l : l === "└" ? "" : "│"));
    }
    const out = [];
    const open = [];
    const close = depth => {
      while (open.length && open.at(-1).depth >= depth) {
        const cap = open.pop();
        cap.tail.forEach((r, i) => out.push(this.closedRow(t, cap, r, i)));
      }
    };
    const byAt = new Map(caps.map(cap => [cap.at, cap]));
    if (caps[0].tail.length) open.push(caps[0]);
    items.forEach((k, at) => {
      close(k.lines.length);
      out.push(sub(k));
      if (byAt.get(at)?.tail.length) open.push(byAt.get(at));
    });
    close(0);
    return out;
  }

  // One muted tail row: name, model and thinking, the context at end, a done mark. The ids name
  // the agent row too: a pinned captain with a pane is drawn as an agent row and nested.
  closedRow(t, cap, r, i) {
    const { ctxOf, short, appIcon } = this.deps;
    const lines = [...cap.lead, i === cap.tail.length - 1 ? "└" : "├"];
    const c = ctxOf({ labels: { "usage.ctx": r.ctx ?? "" } });
    const pic = appIcon(cap.program, 14, t);
    const colour = TINT[r.status];
    return h_flex().id(`ledger-${cap.top}-${cap.address}-${i}`).h(26).pl(28).pr(8).rounded(7).flex_none().items_center()
      .opacity(0.65).hover(s => s.bg(t.hover)).tooltip(tipOf(r))
      .when(Boolean(colour && t[colour]), el => el.bg(t[colour] + ALPHA))
      .children(lines.map(line => div().self_start().mt(-4).w(9).h(17).mr(4).flex_none()
        .when(Boolean(line), el => el.border_l(1.5).border_color(t.input))
        .when(line === "└" || line === "├", el => el.border_b(1.5).rounded_bl(6))))
      .when(Boolean(pic), el => el.child(div().mr(8).child(pic)))
      .child(h_flex().flex_1().min_w(0).gap(6).pr(6).items_center()
        .child(div().min_w(0).truncate().text_color(t.dim).child(r.name || r.address))
        .child(div().flex_none().max_w(110).truncate().text_size(11).text_color(t.dim).child(modelText(r))))
      .when(Boolean(c), el => el.child(div().id(`ledger-ctx-${cap.top}-${cap.address}-${i}`).mr(6).flex_none().text_size(10.5)
        .text_color(t.dim).tooltip(`Context at end ${short(c.used)} / ${short(c.size)} (${Math.round(c.pct * 100)}%)`)
        .child(short(c.used))))
      .child(h_flex().w(14).flex_none().items_center().justify_center()
        .child(svg("mods/workspace-chrome/check.svg").size(11).text_color(t.dim)));
  }
}
