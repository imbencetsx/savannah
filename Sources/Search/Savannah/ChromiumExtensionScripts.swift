// [savannah] The scripts ChromiumExtensions writes into Chromium's copies
// of your extensions, and its own small helper extension.
//
// Savannah's Chromium tabs are pages in savannah's window, not tabs of a
// window of Chromium's own: extensions reach them (content scripts, network
// rules, chrome.tabs.get, sendMessage and scripting by tab id all work), but
// Chromium can't say which of them is "the active tab", which popups and
// workers ask chrome.tabs.query for. The helper ("Savannah tabs") follows
// which tab is in front from a content script in each page, and each copy's
// shim answers "the active tab", "the current window" and "every tab" with
// savannah's tabs. It also carries a click on a button with no popup to the
// extension's own onClicked listeners, and a side panel the extension opens
// to savannah, which shows it over the tab.
enum ChromiumExtensionScripts {
    /// The helper's id: from its key, fixed so the copies can name it.
    static let bridgeID = "hcplampdkkpfdclbohiakjogjmpiifed"
    /// Its public key (the private one was never kept: an unpacked
    /// extension needs only this to have its id).
    static let bridgeKey = "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA1oWgHOPCoI742DVlWmIARuorzeH1btFOt3dRn1Zigr4hc62iQ6PjcTpYHEWolKkqnUpKVeET1J0oDpEj/bz+B9fyGxrnkwF0RAgZD+3IsE8Q8JGnJ3wLxfwxbBWaR7j52rFZ7IScwmYeb3Wtl8RTXmdnsGGc1sWV7JmUXBF1Uiet/aQd2el37itEHoYpda5jekqxXwTfwxVQjm0cQNi2ul9cRyXzxkzCVPXE5CYlu/MnGIbLsAkXSAAEpuW8Yu+CfVXFxr46QXvyObwxe6LD5WLt+yOIOF9zZL+I+W8ZlxlEQ16WcX66OaqBpwz94Aqk6VMgjkjpzbRddbu8jvIeVQIDAQAB"
    /// Changes when the scripts do, so copies made with older ones are
    /// made again.
    static let version = "1"

    static let bridgeManifest = """
    {"manifest_version": 3, "name": "Savannah tabs", "version": "1.0", "key": "\(bridgeKey)",
     "description": "Tells your extensions which of Savannah's tabs is in front.",
     "permissions": ["tabs", "storage"], "host_permissions": ["<all_urls>"],
     "background": {"service_worker": "bg.js"},
     "content_scripts": [{"matches": ["<all_urls>"], "js": ["cs.js"], "run_at": "document_start"}]}
    """

    static let bridgeContent = """
    (() => {
      const ping = (why) => { try { chrome.runtime.sendMessage({ savannah: 'ping', why,
        visible: document.visibilityState === 'visible', focused: document.hasFocus() }).catch(() => {}); } catch (e) {} };
      ping('load');
      document.addEventListener('visibilitychange', () => ping('visibility'));
      addEventListener('focus', () => ping('focus'), true);
      addEventListener('pageshow', () => ping('show'));
    })();
    """

    static let bridgeWorker = """
    const state = { seen: {}, active: null };
    const ready = chrome.storage.session.get('state').then(r => { if (r && r.state) Object.assign(state, r.state); }, () => {});
    const save = () => chrome.storage.session.set({ state }).catch(() => {});
    const newest = (visibleOnly) => {
      let best = null;
      for (const [id, e] of Object.entries(state.seen)) if ((!visibleOnly || e.visible) && (!best || e.at > best.at)) best = { id: Number(id), at: e.at };
      return best ? best.id : null;
    };
    const alive = async (id) => { try { await chrome.tabs.get(id); return true; } catch (e) { delete state.seen[id]; return false; } };
    const active = async () => {
      await ready;
      if (state.active != null && await alive(state.active)) return state.active;
      state.active = newest(true); save();
      return state.active;
    };
    chrome.runtime.onMessage.addListener((m, sender, reply) => {
      if (!m || typeof m.savannah !== 'string') return;
      if (m.savannah === 'ping' && sender.tab && sender.frameId === 0) {
        ready.then(() => {
          const id = sender.tab.id;
          state.seen[id] = { url: sender.tab.url || sender.url || '', visible: m.visible, at: Date.now() };
          if (m.visible && (m.focused || m.why !== 'load' || state.active == null)) state.active = id;
          if (!m.visible && state.active === id) state.active = newest(true);
          save();
        });
        return;
      }
      if (!sender.url || !sender.url.startsWith(chrome.runtime.getURL('host.html'))) return;
      if (m.savannah === 'focus') {
        ready.then(async () => {
          const found = Object.entries(state.seen).filter(([, e]) => e.url === m.url).sort((a, b) => (b[1].visible - a[1].visible) || (b[1].at - a[1].at));
          for (const [id] of found) if (await alive(Number(id))) { state.active = Number(id); save(); break; }
          reply(state.active);
        });
        return true;
      }
      if (m.savannah === 'click') {
        active().then(id => chrome.runtime.sendMessage(m.target, { savannah: 'click', tabId: id }))
          .then(r => reply(r || null), e => reply({ error: String(e && e.message || e) }));
        return true;
      }
    });
    chrome.runtime.onMessageExternal.addListener((m, sender, reply) => {
      if (!m || typeof m.savannah !== 'string') return;
      if (m.savannah === 'active') { active().then(reply); return true; }
      if (m.savannah === 'tabs') {
        ready.then(async () => { const ids = []; for (const id of Object.keys(state.seen)) if (await alive(Number(id))) ids.push(Number(id)); save(); reply(ids); });
        return true;
      }
      if (m.savannah === 'panel') {
        chrome.runtime.sendMessage({ savannah: 'toHost', kind: 'panel', id: sender.id, path: m.path || '' }).catch(() => {});
        reply(true);
      }
    });
    """

    /// Savannah's own page of the helper's, hidden, that hands what the
    /// helper says to savannah through the page's bridge.
    static let bridgeHost = """
    <!doctype html><meta charset="utf-8"><title>Savannah tabs</title><script src="host.js"></script>
    """
    static let bridgeHostScript = """
    chrome.runtime.onMessage.addListener((m) => {
      if (m && m.savannah === 'toHost' && window.savannahHost) window.savannahHost.post({ kind: m.kind, id: m.id, path: m.path }).catch(() => {});
    });
    window.savannahTabs = {
      focus: (url) => chrome.runtime.sendMessage({ savannah: 'focus', url }),
      click: (target) => chrome.runtime.sendMessage({ savannah: 'click', target }),
    };
    """

    /// The shim in each copy, run first in its worker and its pages.
    static let shim = #"""
    (() => {
      if (globalThis.__savannahTabs || !globalThis.chrome || !chrome.tabs || !chrome.runtime) return;
      globalThis.__savannahTabs = true;
      const BRIDGE = '\#(bridgeID)';
      const NONE = -1;
      const originalQuery = chrome.tabs.query.bind(chrome.tabs);
      const ask = (m) => new Promise(res => {
        try { chrome.runtime.sendMessage(BRIDGE, m, r => { void chrome.runtime.lastError; res(r); }); } catch (e) { res(undefined); }
      });
      const service = t => t && typeof t.url === 'string' && t.url.indexOf('#cefswift-service') !== -1;
      const get = async (id) => { try { return await chrome.tabs.get(id); } catch (e) { return null; } };
      const esc = s => s.replace(/[.+?^${}()|[\]\\\/]/g, '\\$&');
      const glob = s => new RegExp('^' + s.split('*').map(esc).join('.*') + '$');
      const pattern = p => {
        if (p === '<all_urls>') return /^(https?|wss?|ftp|file):/;
        const m = /^(\*|https?|wss?|ftp|file):\/\/([^/]*)(\/.*)$/.exec(p);
        if (!m) return null;
        const scheme = m[1] === '*' ? 'https?' : esc(m[1]);
        const host = m[2] === '*' ? '[^/]*' : m[2].startsWith('*.') ? '(?:[^/]*\\.)?' + esc(m[2].slice(2)) : esc(m[2]);
        return new RegExp('^' + scheme + ':\\/\\/' + host + m[3].split('*').map(esc).join('.*') + '$');
      };
      const fits = (q, t) => {
        if (q.url) { const list = Array.isArray(q.url) ? q.url : [q.url]; if (!list.some(p => { const r = pattern(p); return r && r.test(t.url || ''); })) return false; }
        if (q.status && t.status !== q.status) return false;
        if (q.title && !glob(q.title).test(t.title || '')) return false;
        for (const k of ['audible', 'pinned', 'muted', 'discarded']) if (typeof q[k] === 'boolean' && !!t[k] !== q[k]) return false;
        return true;
      };
      const front = t => Object.assign({}, t, { active: true, highlighted: true, selected: true });
      const ours = (q) => q.active === true || q.highlighted === true || q.currentWindow === true || q.lastFocusedWindow === true
        || q.windowId === NONE || (chrome.windows && q.windowId === chrome.windows.WINDOW_ID_CURRENT);
      const query = async (q) => {
        q = q || {};
        let own = [];
        try { own = (await originalQuery(q)).filter(t => !service(t)); } catch (e) {}
        if (ours(q)) {
          const id = await ask({ savannah: 'active' });
          const t = typeof id === 'number' ? await get(id) : null;
          if (q.active === false) {
            const ids = (await ask({ savannah: 'tabs' })) || [];
            const rest = [];
            for (const other of ids) if (other !== id) { const o = await get(other); if (o && fits(q, o)) rest.push(o); }
            return rest;
          }
          return t && fits(q, t) ? [front(t)] : own;
        }
        const ids = (await ask({ savannah: 'tabs' })) || [];
        const active = await ask({ savannah: 'active' });
        const extra = [];
        for (const id of ids) {
          if (own.some(o => o.id === id)) continue;
          const t = await get(id);
          if (t && fits(q, t)) extra.push(id === active ? front(t) : t);
        }
        return own.concat(extra);
      };
      chrome.tabs.query = function (q, cb) {
        const p = query(q);
        if (typeof cb === 'function') { p.then(r => cb(r), () => cb([])); return; }
        return p;
      };
      if (chrome.windows) {
        const here = { id: NONE, focused: true, top: 0, left: 0, width: 1200, height: 800, incognito: false, type: 'normal', state: 'normal', alwaysOnTop: false };
        for (const name of ['getCurrent', 'getLastFocused']) {
          const original = chrome.windows[name] && chrome.windows[name].bind(chrome.windows);
          if (!original) continue;
          chrome.windows[name] = function (info, cb) {
            if (typeof info === 'function') { cb = info; info = {}; }
            const p = (async () => {
              const id = await ask({ savannah: 'active' });
              if (typeof id !== 'number') return original(info || {});
              const w = Object.assign({}, here);
              if (info && info.populate) { const t = await get(id); w.tabs = t ? [front(t)] : []; }
              return w;
            })();
            if (typeof cb === 'function') { p.then(r => cb(r), () => cb(undefined)); return; }
            return p;
          };
        }
      }
      // A side panel the extension opens or sets to open on its button.
      const panel = { path: null, onClick: false };
      if (chrome.sidePanel) {
        const setOptions = chrome.sidePanel.setOptions && chrome.sidePanel.setOptions.bind(chrome.sidePanel);
        if (setOptions) chrome.sidePanel.setOptions = function (o, cb) { if (o && o.path && o.enabled !== false) panel.path = o.path; return setOptions(o, cb); };
        const setBehavior = chrome.sidePanel.setPanelBehavior && chrome.sidePanel.setPanelBehavior.bind(chrome.sidePanel);
        if (setBehavior) chrome.sidePanel.setPanelBehavior = function (b, cb) { if (b) panel.onClick = !!b.openPanelOnActionClick; return setBehavior(b, cb); };
        const open = (o) => { ask({ savannah: 'panel', path: panel.path || '' }); return Promise.resolve(); };
        chrome.sidePanel.open = function (o, cb) { const p = open(o); if (typeof cb === 'function') { p.then(() => cb()); return; } return p; };
      }
      // A click on a button with no popup, carried by the helper.
      if (typeof ServiceWorkerGlobalScope !== 'undefined' && globalThis instanceof ServiceWorkerGlobalScope) {
        const listeners = [];
        if (chrome.action && chrome.action.onClicked) {
          const add = chrome.action.onClicked.addListener.bind(chrome.action.onClicked);
          chrome.action.onClicked.addListener = function (fn) { listeners.push(fn); return add(fn); };
        }
        chrome.runtime.onMessageExternal.addListener((m, sender, reply) => {
          if (!m || m.savannah !== 'click' || sender.id !== BRIDGE) return;
          (async () => {
            const t = typeof m.tabId === 'number' ? await get(m.tabId) : null;
            for (const fn of listeners) { try { fn(t ? front(t) : undefined); } catch (e) {} }
            reply({ listeners: listeners.length, panel: panel.path, panelOnClick: panel.onClick });
          })();
          return true;
        });
      }
    })();
    """#
}
