import Foundation

enum Watchers {
    static let chat = """
    (() => {
      if (location.host !== 'chat.google.com' || window.top !== window) return;
      window.__gdeskWatcher = true;
      const post = (m) => { try { window.webkit.messageHandlers.gdeskWatch.postMessage(m); } catch (e) {} };
      let lastCount = -1;
      let lastStatus = null;
      let lastList = '';
      const presence = /^(away|idle|active|do not disturb|offline|pinned conversation|meeting conversation|open in a pop-up|options|unread)$/i;
      const nameOf = (row) => {
        const el = row.querySelector('[jsname="VYJYmb"]');
        if (el) return (el.innerText || el.textContent).split('\\n')[0].trim();
        return row.innerText.split('\\n').map((s) => s.trim()).find((s) => s && !presence.test(s) && !isMeta(s)) || '';
      };
      const isMeta = (s) => /^press tab|^summarize$|^close$|^(now|most|yesterday|tegnap)$|^\\d+\\s*(min|mins|perc|h|hr|ó|óra)$|^\\d{1,2}:\\d{2}/i.test(s);
      const isMeeting = (row) => /meeting conversation/i.test([row.innerText,
        ...[...row.querySelectorAll('[aria-label],[data-tooltip],[title]')].map((e) =>
          e.getAttribute('aria-label') || e.getAttribute('data-tooltip') || e.title)].join(' '));
      const scan = () => {
        let visibleUnread = 0;
        const unreadRows = new Map();
        document.querySelectorAll('[role="listitem"][data-group-id][data-is-unread="true"]').forEach((row) => {
          if (row.offsetParent === null) return;
          visibleUnread++;
          const id = row.getAttribute('data-group-id');
          if (!unreadRows.has(id)) unreadRows.set(id, [nameOf(row), isMeeting(row) ? '1' : '']);
        });
        const icon = document.querySelector('link[rel~="icon"]');
        const href = icon ? icon.href : '';
        let unread = visibleUnread;
        if (href.includes('favicon')) unread = href.includes('no_dot') ? 0 : Math.max(1, visibleUnread);
        for (const el of document.querySelectorAll('[aria-label*="unread" i], [aria-label*="olvasatlan" i]')) {
          const label = el.getAttribute('aria-label');
          const m = /home|kezdőlap/i.test(label) && label.match(/(\\d+)\\s*(unread|olvasatlan)/i);
          if (m) { unread = href.includes('no_dot') ? 0 : Number(m[1]); break; }
        }
        if (unread !== lastCount) { lastCount = unread; post({ type: 'unread', count: unread }); }
        const items = [...unreadRows].slice(0, 10).map(([id, [name, meeting]]) => [id, name, meeting]);
        const list = JSON.stringify(items);
        if (list !== lastList) { lastList = list; post({ type: 'unreadList', items }); }
        const statusButton = document.querySelector('[role="button"][aria-label^="Status:"], [role="button"][aria-label^="Állapot:"]');
        const status = statusButton ? statusButton.getAttribute('aria-label') : '';
        if (status !== lastStatus) { lastStatus = status; post({ type: 'status', value: status }); }
      };
      let timer = null;
      new MutationObserver(() => { clearTimeout(timer); timer = setTimeout(scan, 300); })
        .observe(document.documentElement, { subtree: true, childList: true,
          attributes: true, attributeFilter: ['data-is-unread', 'href'] });
      setInterval(scan, 30000);
    })();
    """

    static let chatStyle = """
    (() => {
      if (location.host !== 'chat.google.com' || window.top !== window) return;
      const row = 'span[role="listitem"][data-group-id]';
      const style = document.createElement('style');
      style.textContent = `
        [data-section-type="1"] ${row}[data-group-id^="space/"]:not([data-is-unread="true"]) > * { opacity: 0.5; transition: opacity 0.15s; }
        [data-section-type="1"] ${row}[data-group-id^="space/"]:hover > * { opacity: 1; }
        img[data-gdesk-avatar] { transform-origin: center; }
      `;
      (document.head || document.documentElement).appendChild(style);
      let size = 24;
      const enlarge = () => {
        const sample = [...document.querySelectorAll(row)].find((r) => r.getBoundingClientRect().height > 0);
        if (sample) size = Math.max(20, Math.min(30, Math.round(sample.getBoundingClientRect().height) - 2));
        document.querySelectorAll(`${row} img`).forEach((img) => {
          let base = Number(img.getAttribute('data-gdesk-avatar'));
          if (!base) {
            const box = img.getBoundingClientRect();
            if (!box.width || box.width > 22 || img.parentElement.querySelectorAll('img').length > 1) return;
            base = box.width;
            img.setAttribute('data-gdesk-avatar', String(base));
          }
          const transform = `scale(${(size / base).toFixed(3)})`;
          if (img.style.transform !== transform) img.style.transform = transform;
        });
      };
      let timer = null;
      new MutationObserver(() => { clearTimeout(timer); timer = setTimeout(enlarge, 200); })
        .observe(document.documentElement, { subtree: true, childList: true });
      enlarge();
      let repaints = [];
      const repaint = () => document.querySelectorAll('[data-section-type]').forEach((s) => {
        const display = s.style.display;
        s.style.display = 'none';
        void s.offsetHeight;
        s.style.display = display;
      });
      const kick = (e) => {
        if (!e.target.closest || !e.target.closest('[data-section-type], [role="navigation"]')) return;
        repaints.forEach(clearTimeout);
        repaints = [80, 350, 800, 1500].map((t) => setTimeout(repaint, t));
      };
      for (const type of ['click', 'transitionend', 'animationend']) document.addEventListener(type, kick, true);
    })();
    """

    static let stickToBottom = """
    (() => {
      if (location.host !== 'chat.google.com' || window.__gdeskStick) return;
      window.__gdeskStick = true;
      const pinned = new Map();
      const gap = (el) => el.scrollHeight - el.scrollTop - el.clientHeight;
      const sidebar = (el) => !!(el.closest('[role="navigation"], [data-section-type]')
        || el.querySelector('[data-section-type], span[role="listitem"][data-group-id]'));
      let userAt = 0;
      const user = () => { userAt = Date.now(); };
      for (const t of ['wheel', 'mousedown', 'touchstart']) document.addEventListener(t, user, { capture: true, passive: true });
      document.addEventListener('keydown', (e) => {
        if (['PageUp', 'PageDown', 'ArrowUp', 'ArrowDown', 'Home', 'End', ' '].includes(e.key)) user();
      }, true);
      const settle = () => pinned.forEach((stick, el) => {
        if (!el.isConnected) { pinned.delete(el); return; }
        if (stick && gap(el) > 1) el.scrollTop = el.scrollHeight;
      });
      let frame = 0;
      const schedule = () => { cancelAnimationFrame(frame); frame = requestAnimationFrame(settle); };
      document.addEventListener('scroll', (e) => {
        const el = e.target;
        if (el.nodeType !== 1 || sidebar(el)) return;
        if (Date.now() - userAt < 1000 || !pinned.has(el)) pinned.set(el, gap(el) < 80);
        else if (pinned.get(el)) schedule();
      }, true);
      document.addEventListener('load', schedule, true);
      new MutationObserver(schedule).observe(document.documentElement, { subtree: true, childList: true });
      document.addEventListener('keydown', (e) => {
        if (e.key !== 'Enter' || e.shiftKey) return;
        for (const t of [50, 300, 800]) setTimeout(() => pinned.forEach((_, el) => {
          if (el.isConnected && gap(el) < 400) { pinned.set(el, true); el.scrollTop = el.scrollHeight; }
        }), t);
      }, true);
    })();
    """


    static let callHook = """
    (() => {
      if (window.__gdeskCallHook) return;
      window.__gdeskCallHook = true;
      const post = (msg) => { try { window.webkit.messageHandlers.gdeskWatch.postMessage(msg); } catch (e) {} };
      const re = /move to a tab|new window|pop.?out|új lapra|új ablak|külön ablak/i;
      const hang = /leave|end call|hang up|elhagy|befejez|bontás/i;
      const label = (e) => [e.getAttribute('aria-label'), e.getAttribute('data-tooltip'), e.title].filter(Boolean).join(' ');
      const buttons = (root) => [...root.querySelectorAll('button,[role=button]')];
      const popOut = () => {
        const all = buttons(document);
        if (location.host === 'meet.google.com') {
          const direct = all.find((e) => re.test(label(e)));
          if (direct) { direct.click(); return post({ type: 'popout', result: 'clicked ' + label(direct) }); }
        }
        const end = all.find((e) => hang.test(label(e)));
        if (end) {
          let box = end.parentElement;
          for (let i = 0; box && i < 10; i++, box = box.parentElement) {
            const target = buttons(box).find((e) => re.test(label(e)));
            if (target) { target.click(); return post({ type: 'popout', result: 'clicked ' + label(target) }); }
          }
        }
      };
      const answerRe = /^(answer|accept|(hívás\\s?)?fogad|felvesz)/i;
      const declineRe = /^(decline|elutasít)/i;
      const press = (re) => { const b = buttons(document).find((e) => re.test(label(e))); if (b) b.click(); };
      let ringing = false;
      const watchRing = () => {
        const all = buttons(document);
        const now = all.some((e) => answerRe.test(label(e)));
        if (now === ringing) return;
        ringing = now;
        const labels = new Set(all.map((e) => (e.innerText || '').trim()));
        const allLines = (document.body?.innerText || '').split('\\n').map((l) => l.trim()).filter(Boolean);
        const from = allLines.map((l) => l.match(/^(?:call from|incoming call from|hívás tőle:?|bejövő hívás:?)\\s*(.+)$/i)).find(Boolean);
        const lines = allLines.filter((l) => !labels.has(l) && !/incoming|bejövő|calling|hív/i.test(l));
        const caller = from ? from[1] : (lines[0] || '');
        const img = [...document.images].find((i) => /^https:/.test(i.src) && i.width >= 24);
        post({ type: 'ring', active: now, caller, icon: img?.src || '', text: lines.slice(0, 6).join(' | ') });
        if (typeof report === 'function') report();
      };
      if (location.host === 'meet.google.com') setInterval(watchRing, 2000);
      window.addEventListener('message', (event) => {
        const actions = { 'gdesk-popout': popOut, 'gdesk-answer': () => press(answerRe), 'gdesk-decline': () => press(declineRe) };
        const action = actions[event.data];
        if (!action) return;
        action();
        for (const f of document.querySelectorAll('iframe')) { try { f.contentWindow.postMessage(event.data, '*'); } catch (e) {} }
      });
      if (!window.RTCPeerConnection) return;
      const Orig = window.RTCPeerConnection;
      const pcs = new Set();
      const frame = Math.random().toString(36).slice(2);
      let last = false;
      var report = () => {
        for (const pc of pcs) if (pc.connectionState === 'closed') pcs.delete(pc);
        const active = !ringing && [...pcs].some((pc) => pc.connectionState === 'connected');
        if (active === last) return;
        last = active;
        post({ type: 'call', active, frame });
      };
      const Wrapped = function (...args) {
        const pc = new Orig(...args);
        pcs.add(pc);
        pc.addEventListener('connectionstatechange', report);
        return pc;
      };
      Wrapped.prototype = Orig.prototype;
      Object.setPrototypeOf(Wrapped, Orig);
      window.RTCPeerConnection = Wrapped;
      setInterval(() => { if (pcs.size) report(); }, 3000);
      window.addEventListener('pagehide', () => { pcs.clear(); report(); });
    })();
    """

    static let fileViewer = """
    (() => {
      const framed = window !== window.top && /fileview|viewerng/.test(location.href);
      const label = () => {
        const n = document.evaluate("//*[starts-with(normalize-space(text()), 'apps-fileview.')]", document.body || document,
          null, XPathResult.FIRST_ORDERED_NODE_TYPE, null).singleNodeValue;
        return !!n && n.getClientRects().length > 0;
      };
      let open = false, timer = 0;
      const post = (v) => {
        if (v === open) return;
        open = v;
        try { window.webkit.messageHandlers.gdeskWatch.postMessage({ type: 'fileviewer', open: v }); } catch (e) {}
      };
      const check = () => { timer = 0; post(framed || label()); };
      window.addEventListener('pagehide', () => post(false));
      check();
      if (framed || !document.body) return;
      new MutationObserver(() => { if (!timer) timer = setTimeout(check, 400); })
        .observe(document.body, { childList: true, subtree: true });
    })();
    """

    static let frameHello = """
    (() => {
      if (window === window.top) return;
      try { window.webkit.messageHandlers.gdeskWatch.postMessage({ type: 'frame' }); } catch (e) {}
    })();
    """

    static let prejoin = """
    (() => {
      if (location.host !== 'meet.google.com' || window.top !== window) return;
      const find = (re) => [...document.querySelectorAll('[data-is-muted]')]
        .find((e) => re.test(e.getAttribute('aria-label') || ''));
      const mic = /microphone|mikrofon/i, cam = /camera|kamera/i;
      let room = '', until = 0, want = { mic: false, cam: false };
      const stop = (e) => { if (e.isTrusted) until = 0; };
      document.addEventListener('pointerdown', stop, true);
      document.addEventListener('keydown', stop, true);
      window.__gdeskPrejoin = (m, c) => { want = { mic: m, cam: c }; until = Date.now() + 5000; };
      setInterval(() => {
        const path = location.pathname;
        if (path !== room && /^\\/[a-z]+-[a-z]+-[a-z]+$/.test(path) && find(mic)
            && !document.querySelector('[jsname="CQylAd"]')) {
          room = path;
          try { window.webkit.messageHandlers.gdeskWatch.postMessage({ type: 'prejoin' }); } catch (e) {}
        }
        if (Date.now() > until || document.querySelector('[jsname="CQylAd"]')) return;
        for (const [key, re] of [['mic', mic], ['cam', cam]]) {
          const b = want[key] && find(re);
          if (b && b.getAttribute('data-is-muted') === 'false') b.click();
        }
      }, 300);
    })();
    """

    static let participantHover = """
    (() => {
      if (location.host !== 'meet.google.com' || window.top !== window || window.__gdeskHover) return;
      window.__gdeskHover = true;
      const post = (m) => { try { window.webkit.messageHandlers.gdeskWatch.postMessage(m); } catch (e) {} };
      const sel = '[data-participant-id], [data-requested-participant-id]';
      const idOf = (t) => t.getAttribute('data-participant-id') || t.getAttribute('data-requested-participant-id') || '';
      const label = /^(\\(?(you|te|ön)\\)?|presenting|is presenting|bemutat.*|pin|unpin|more options|további lehetőségek|reframe|\\d+)$/i;
      const selfLabel = /^\\(?(you|te|ön)\\)?$/i;
      const iconWord = /^[a-z0-9]+(_[a-z0-9]+)+$/;
      const lines = (el) => (el.innerText || '').split('\\n').map((s) => s.trim()).filter((s) => s && !iconWord.test(s));
      const isIcon = (e) => !!e.closest('i, button, [role="button"], [aria-hidden="true"], [class*="material"], [class*="symbols"]');
      let selfName = '';
      const tileOf = (el) => {
        let t = el && el.closest ? el.closest(sel) : null;
        let p;
        while (t && (p = t.parentElement && t.parentElement.closest(sel)) && idOf(p) === idOf(t)) t = p;
        return t;
      };
      const isSelf = (t) => {
        const own = t.querySelector('[data-self-name]');
        if (own && (own.textContent || '').trim() === own.getAttribute('data-self-name')) return true;
        if ([...t.querySelectorAll('i, [class*="material"], [class*="symbols"]')].some((e) => (e.textContent || '').trim() === 'frame_person')
          || [...t.querySelectorAll('video')].some((v) => /matrix\\(-1|scaleX\\(-1/.test(getComputedStyle(v).transform + v.style.transform))
          || lines(t).some((s) => selfLabel.test(s))) {
          const n = nameOf(t);
          if (n) selfName = n;
          return true;
        }
        return !!selfName && nameOf(t) === selfName;
      };
      const nameOf = (t) => {
        const n = [...t.querySelectorAll('.notranslate')].filter((e) => !isIcon(e))
          .map((e) => (e.innerText || e.textContent || '').split('\\n')[0].trim())
          .find((s) => s && !label.test(s) && !iconWord.test(s));
        return n || lines(t).find((s) => !label.test(s)) || '';
      };
      const avatarOf = (t) => {
        const img = t.querySelector('img[src^="https://lh3"]') || [...t.querySelectorAll('img')].find((i) => /^https:/.test(i.src));
        return img ? img.src : '';
      };
      let tile = null, shown = null, timer = null;
      const leave = () => {
        clearTimeout(timer);
        timer = null;
        tile = null;
        if (shown) { shown = null; post({ type: 'participant', id: null }); }
      };
      const fire = () => {
        timer = null;
        const t = tile;
        if (!t || !t.isConnected || isSelf(t)) return;
        const name = nameOf(t);
        if (!name) return;
        const r = t.getBoundingClientRect();
        if (r.width < 1 || r.height < 1) return;
        shown = idOf(t);
        post({ type: 'participant', id: shown, name, avatar: avatarOf(t),
          rect: { x: r.left, y: r.top, w: r.width, h: r.height } });
      };
      document.addEventListener('mouseover', (e) => {
        const t = tileOf(e.target);
        if (t === tile) return;
        leave();
        if (!t) return;
        tile = t;
        timer = setTimeout(fire, 400);
      }, true);
      document.addEventListener('mouseout', (e) => {
        if (!tile) return;
        const to = e.relatedTarget;
        if (to && tile.contains(to)) return;
        if (to && tileOf(to) === tile) return;
        leave();
      }, true);
      window.addEventListener('blur', leave);
    })();
    """

    static let rtcHook = """
    (() => {
      if (location.host !== 'meet.google.com' || window.top !== window || !window.RTCPeerConnection) return;
      const Orig = window.RTCPeerConnection;
      window.__gdeskPCs = [];
      const Wrapped = function (...args) {
        const pc = new Orig(...args);
        window.__gdeskPCs.push(pc);
        pc.addEventListener('connectionstatechange', () => {
          if (pc.connectionState === 'closed') window.__gdeskPCs = window.__gdeskPCs.filter((p) => p !== pc);
        });
        return pc;
      };
      Wrapped.prototype = Orig.prototype;
      Object.setPrototypeOf(Wrapped, Orig);
      window.RTCPeerConnection = Wrapped;

      const md = navigator.mediaDevices;
      if (!md || !md.getDisplayMedia) return;
      const scale = window.devicePixelRatio || 1;
      const nativeW = Math.round(screen.width * scale), nativeH = Math.round(screen.height * scale);
      const floor = (c) => {
        const v = (c && typeof c === 'object') ? { ...c } : {};
        v.width = { ideal: nativeW, max: nativeW };
        v.height = { ideal: nativeH, max: nativeH };
        v.frameRate = { ideal: 30, max: 30 };
        return v;
      };
      const voice = { echoCancellation: true, noiseSuppression: true, autoGainControl: true,
        sampleRate: 48000, channelCount: 1 };
      const origGUM = md.getUserMedia.bind(md);
      md.getUserMedia = (constraints = {}) => {
        if (constraints.audio) {
          const a = typeof constraints.audio === 'object' ? constraints.audio : {};
          const merged = { ...a };
          for (const [k, v] of Object.entries(voice)) if (merged[k] === undefined) merged[k] = v;
          constraints = { ...constraints, audio: merged };
        }
        return origGUM(constraints);
      };
      const origGDM = md.getDisplayMedia.bind(md);
      md.getDisplayMedia = async (constraints = {}) => {
        const c = { ...constraints, video: floor(constraints.video) };
        const stream = await origGDM(c);
        stream.getVideoTracks().forEach((track) => {
          try { track.contentHint = 'detail'; } catch (e) {}
          const origApply = track.applyConstraints.bind(track);
          track.applyConstraints = (next) => origApply(floor(next));
          origApply(floor(constraints.video)).catch(() => {});
        });
        return stream;
      };
    })();
    """
}
