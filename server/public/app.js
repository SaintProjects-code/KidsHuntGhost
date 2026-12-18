// Kids Hunt Ghost phone controller. Joins a room on the server, then shows
// whatever the game sends: buttons to press on your turn, a gamepad during
// minigames, or a waiting screen. All game logic runs in the game itself.
(() => {
  const $ = (id) => document.getElementById(id);
  const saved = JSON.parse(localStorage.getItem("khg") || "{}");
  // the game's QR code opens this page with the room code after the # (which
  // never leaves the phone); without it the code is typed in
  const scanned = (location.hash.match(/^#([A-Za-z]{4})$/) || [])[1]?.toUpperCase() || "";
  $("name").value = saved.name || "";
  $("code").value = scanned;

  let ws = null, me = { id: saved.id || null, code: saved.code || null, name: saved.name || "" };
  let rev = 0, retry = 0, joined = false, wantJoin = false, autoJoin = false;

  function save() {
    try { localStorage.setItem("khg", JSON.stringify(me)); } catch (e) { /* private mode */ }
  }
  function status(text) { $("status").textContent = text; }
  function sendMsg(data) {
    if (ws && ws.readyState === 1) ws.send(JSON.stringify({ t: "msg", data }));
  }

  function connect() {
    // the game's built-in server says where its websocket is (config.js);
    // the online server uses the same host at /ws
    const proto = location.protocol === "https:" ? "wss" : "ws";
    ws = new WebSocket(window.KHG_WS || `${proto}://${location.host}/ws`);
    ws.onopen = () => {
      retry = 0;
      if (wantJoin) ws.send(JSON.stringify({ t: "join", code: me.code, name: me.name, id: me.id }));
    };
    ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      if (m.t === "joined") {
        joined = true;
        me.id = m.id;
        me.code = m.code;
        save();
        $("join").classList.add("hidden");
        $("play").classList.remove("hidden");
        status(`Room ${m.code}`);
      } else if (m.t === "error") {
        wantJoin = false;
        // a silent rejoin of an old room just falls back to the join form
        $("joinErr").textContent = autoJoin ? "" : m.text;
        autoJoin = false;
        ws.close();
      } else if (m.t === "host_gone") {
        render({ screen: "wait", text: "The game disconnected — waiting for it to come back…" });
      } else if (m.t === "msg" && m.data && m.data.view) {
        render(m.data.view);
      }
    };
    ws.onclose = () => {
      if (!wantJoin) return;
      status("Reconnecting…");
      setTimeout(connect, Math.min(5000, 500 * 2 ** retry++));
    };
  }

  $("joinBtn").onclick = () => {
    const code = $("code").value.trim().toUpperCase();
    const name = $("name").value.trim();
    if (code.length !== 4) { $("joinErr").textContent = "The room code has 4 letters."; return; }
    if (!name) { $("joinErr").textContent = "Type your name."; return; }
    if (code !== me.code) me.id = null;   // a new room = a new seat
    me.code = code;
    me.name = name;
    save();
    $("joinErr").textContent = "";
    wantJoin = true;
    autoJoin = false;
    // reuse an open connection; otherwise (never opened / closed after a wrong code) open one
    if (ws && ws.readyState === 1) ws.send(JSON.stringify({ t: "join", code: me.code, name: me.name, id: me.id }));
    else if (ws && ws.readyState === 0) { /* still opening: onopen sends the join */ }
    else connect();
  };
  // came back to the page mid-game: rejoin the same seat straight away
  // (unless a different room was just scanned)
  if (me.code && me.id && me.name && (!scanned || scanned === me.code)) {
    wantJoin = true;
    autoJoin = true;
    connect();
  }

  // ─── views ────────────────────────────────────────────────────────────────
  function el(tag, cls, text) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }

  function renderMe(m) {
    if (!m) return;
    $("meName").textContent = m.name;
    $("me").style.borderLeftColor = m.color || "";
    $("meStats").textContent = [m.pts !== undefined ? `⭐ ${m.pts} pts` : "", m.gold !== undefined ? `🪙 ${m.gold}` : ""]
      .filter(Boolean).join("   ");
  }

  // a card picked once shows its text; picking it again uses it
  let picked = null;

  function holdButton(label, cls, send) {
    const b = el("button", cls, label);
    const down = (e) => { e.preventDefault(); b.classList.add("down"); send(true); };
    const up = (e) => { e.preventDefault(); if (b.classList.contains("down")) { b.classList.remove("down"); send(false); } };
    b.addEventListener("touchstart", down, { passive: false });
    b.addEventListener("touchend", up, { passive: false });
    b.addEventListener("touchcancel", up, { passive: false });
    b.addEventListener("mousedown", down);
    b.addEventListener("mouseup", up);
    b.addEventListener("mouseleave", up);
    return b;
  }

  // label + optional sprite + description under it, inside one button
  function fillButton(btn, b, extra) {
    if (b.img) { const im = el("img", "thumb"); im.src = b.img; im.alt = ""; btn.append(im); }
    const txt = el("span", "txt");
    txt.append(el("span", "lbl", b.label));
    if (b.desc && (!b.card || extra)) txt.append(el("span", "desc", b.desc));
    if (extra) txt.append(el("span", "hint", extra));
    btn.append(txt);
  }

  function render(v) {
    if (v.rev !== rev) picked = null;   // a new screen forgets the picked card
    rev = v.rev || 0;
    renderMe(v.me);
    const box = $("view");
    box.replaceChildren();
    if (v.title) box.append(el("div", "title", v.title));
    const lines = (v.lines || []).slice();
    if (v.img) {
      // the picture sits beside the spirit's first info block (its stats)
      const row = el("div", "profile");
      const im = el("img", "hero"); im.src = v.img; im.alt = ""; row.append(im);
      if (lines.length && typeof lines[0] === "object") {
        const first = lines.shift();
        const item = el("div", "item");
        item.append(el("div", "head", first.t || ""));
        if (first.d) item.append(el("div", "desc", first.d));
        row.append(item);
      }
      box.append(row);
    }
    for (const line of lines) {
      if (line && typeof line === "object") {
        const item = el("div", "item");
        item.append(el("div", "head", line.t || ""));
        if (line.d) item.append(el("div", "desc", line.d));
        box.append(item);
      } else box.append(el("div", "line", line));
    }
    const press = (i, grid) => {
      sendMsg({ press: i, rev });
      grid.querySelectorAll("button").forEach((x) => (x.disabled = true));   // wait for the next view
      if (navigator.vibrate) navigator.vibrate(15);
    };
    if (v.screen === "buttons" || v.screen === "dpad") {
      if (v.screen === "dpad") {
        const pad = el("div", "dpad");
        for (const h of v.holds || []) {
          const b = holdButton(h.label, "h-" + h.k, (down) => sendMsg({ hold: h.k, down }));
          pad.append(b);
        }
        box.append(pad);
      }
      const list = el("div", "btns");
      (v.buttons || []).forEach((b, i) => {
        const cls = [b.gold ? "gold" : "", b.card ? "card" : "", b.off ? "off" : "", b.img ? "withimg" : ""].join(" ");
        const btn = el("button", cls);
        const isPicked = b.card && picked === b.label + "#" + i;
        if (b.card) {
          fillButton(btn, b, isPicked ? (b.off ? "🚫 " + b.off : "👆 Tap again to use it") : "");
          if (isPicked) btn.classList.add("picked");
          btn.onclick = () => {
            if (isPicked && !b.off) { press(i, list); return; }
            picked = isPicked ? null : b.label + "#" + i;   // first tap (or tap off) = read it
            render(v);
          };
        } else {
          fillButton(btn, b, "");
          btn.onclick = () => press(i, list);
        }
        list.append(btn);
      });
      box.append(list);
    } else if (v.screen === "pad") {
      // only the buttons this minigame uses, named as on the TV
      const keys = v.keys || [["action", v.action || "ACTION"], ["left", "◀"], ["middle", "●"], ["right", "▶"]];
      const pad = el("div", "pad n" + keys.length + (keys.some((k) => k[1] === "▲") ? " dpad" : ""));
      for (const [k, label] of keys) {
        pad.append(holdButton(label, k === "action" ? "action" : k === "attack" ? "attack" : "", (down) => sendMsg({ pad: k, down })));
      }
      box.append(pad);
    } else {
      const w = el("div", "wait");
      w.append(el("span", "ghost", "👻"), document.createTextNode(v.text || "Waiting…"));
      box.append(w);
    }
  }
})();
