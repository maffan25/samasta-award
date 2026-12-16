/* Dipakai bersama oleh index.html, admin.html, dan usul.html */
(function () {
  const cfg = window.SAMASTA_CONFIG || {};
  const DEMO = !(cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY);

  /* ---------- server asli ---------- */
  async function remote(fn, args) {
    const key = cfg.SUPABASE_ANON_KEY;
    const headers = { apikey: key, 'Content-Type': 'application/json' };
    if (key.startsWith('eyJ')) headers.Authorization = 'Bearer ' + key;
    const r = await fetch(cfg.SUPABASE_URL.replace(/\/$/, '') + '/rest/v1/rpc/' + fn,
      { method: 'POST', headers, body: JSON.stringify(args || {}) });
    const j = await r.json().catch(() => null);
    if (!r.ok) throw new Error((j && j.message) || 'Gagal terhubung ke server');
    return j;
  }

  /* ---------- mode demo (localStorage) ---------- */
  const KEY = 'samasta_demo_v1';
  const uid = () => Math.random().toString(36).slice(2, 10);
  let memory = null;
  function seed() {
    const units = ['Kementerian Contoh A', 'Kementerian Contoh B', 'Biro Contoh C', 'Biro Contoh D', 'Kementerian Contoh E']
      .map(name => ({ id: uid(), name }));
    return {
      settings: { title: 'Top of Member', deadline: new Date(Date.now() + 7 * 864e5).toISOString(), voting_open: true, show_results: true, nom_token: 'demo' },
      units,
      candidates: ['Kandidat Satu', 'Kandidat Dua', 'Kandidat Tiga', 'Kandidat Empat']
        .map((name, i) => ({ id: uid(), name, unit_id: units[i].id, photo: '' })),
      voters: [{ id: uid(), name: 'Pemilih Demo 1', code: 'DEMO01' }, { id: uid(), name: 'Pemilih Demo 2', code: 'DEMO02' }, { id: uid(), name: 'Pemilih Demo 3', code: 'DEMO03' }],
      votes: {}
    };
  }
  function load() {
    try { const s = localStorage.getItem(KEY); if (s) return JSON.parse(s); } catch (e) {}
    return memory || (memory = seed());
  }
  function save(d) {
    memory = d;
    try { localStorage.setItem(KEY, JSON.stringify(d)); }
    catch (e) { throw new Error('Penyimpanan demo penuh. Pakai foto lebih sedikit atau sambungkan Supabase.'); }
  }
  const fail = m => { throw new Error(m); };
  const count = (d, id) => Object.values(d.votes).filter(v => v === id).length;
  const unitName = (d, id) => (d.units.find(u => u.id === id) || {}).name || '';
  const voterBy = (d, c) => d.voters.find(v => v.code === String(c).trim().toUpperCase()) || fail('Kode tidak dikenal');
  const token = (d, t) => d.settings.nom_token === t || fail('Tautan QR tidak berlaku');
  const free = d => d.units.filter(u => !d.candidates.some(c => c.unit_id === u.id));

  const demo = {
    sa_get_public: d => ({
      settings: { ...d.settings, nom_token: undefined, server_now: new Date().toISOString() },
      candidates: d.candidates.map(c => ({ id: c.id, name: c.name, unit: unitName(d, c.unit_id), photo: c.photo }))
    }),
    sa_get_results: d => d.settings.show_results
      ? { hidden: false, rows: d.candidates.map(c => ({ id: c.id, votes: count(d, c.id) })) }
      : { hidden: true, rows: [] },
    sa_check_code: (d, a) => { const v = voterBy(d, a.p_code); return { name: v.name, voted: !!d.votes[v.id] }; },
    sa_cast_vote: (d, a) => {
      if (!d.settings.voting_open || Date.now() >= Date.parse(d.settings.deadline)) fail('Voting sudah ditutup');
      const v = voterBy(d, a.p_code);
      if (d.votes[v.id]) fail('Kode ini sudah dipakai untuk memilih');
      d.candidates.some(c => c.id === a.p_candidate) || fail('Kandidat tidak ditemukan');
      d.votes[v.id] = a.p_candidate; save(d); return { ok: true, name: v.name };
    },
    sa_nom_info: (d, a) => { token(d, a.p_token); return { units: free(d).map(u => u.name) }; },
    sa_nominate: (d, a) => {
      token(d, a.p_token);
      const u = d.units.find(x => x.name === a.p_unit) || fail('Kementerian/Biro tidak ditemukan');
      free(d).includes(u) || fail('Kementerian/Biro ini sudah mengirim kandidat');
      d.candidates.push({ id: uid(), name: a.p_name.trim(), unit_id: u.id, photo: a.p_photo }); save(d); return { ok: true };
    },
    sa_admin: (d, a) => {
      if (a.p_pass !== (d.password || 'admin')) fail('Password admin salah');
      const x = a.p_data || {};
      const names = () => x.names.map(n => n.trim()).filter(Boolean);
      const dropVotes = id => Object.keys(d.votes).forEach(k => d.votes[k] === id && delete d.votes[k]);
      const dropCand = id => { d.candidates = d.candidates.filter(c => c.id !== id); dropVotes(id); };
      switch (a.p_action) {
        case 'settings': Object.assign(d.settings, x); break;
        case 'add_units': names().forEach(n => d.units.some(u => u.name === n) || d.units.push({ id: uid(), name: n })); break;
        case 'del_unit': d.candidates.filter(c => c.unit_id === x.id).forEach(c => dropCand(c.id)); d.units = d.units.filter(u => u.id !== x.id); break;
        case 'save_candidate':
          if (x.id) { const c = d.candidates.find(c => c.id === x.id); Object.assign(c, { name: x.name, unit_id: x.unit_id }); if (x.photo != null) c.photo = x.photo; }
          else d.candidates.push({ id: uid(), name: x.name, unit_id: x.unit_id, photo: x.photo || '' });
          break;
        case 'del_candidate': dropCand(x.id); break;
        case 'add_voters': names().forEach(name => {
          const code = Array.from({ length: 6 }, () => 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'[Math.random() * 31 | 0]).join('');
          d.voters.push({ id: uid(), name, code });
        }); break;
        case 'del_voter': d.voters = d.voters.filter(v => v.id !== x.id); delete d.votes[x.id]; break;
        case 'reset_votes': d.votes = {}; break;
        case 'new_token': d.settings.nom_token = uid() + uid(); break;
        case 'password': x.password.length >= 8 || fail('Password minimal 8 karakter'); d.password = x.password; break;
      }
      if (a.p_action !== 'get') save(d);
      return {
        settings: d.settings,
        units: [...d.units].sort((p, q) => p.name.localeCompare(q.name)),
        candidates: d.candidates.map(c => ({ ...c, votes: count(d, c.id) })),
        voters: d.voters.map(v => ({ ...v, voted: !!d.votes[v.id] }))
      };
    }
  };

  window.api = DEMO
    ? async (fn, args) => JSON.parse(JSON.stringify(demo[fn](load(), args || {})))
    : remote;

  /* ---------- utilitas ---------- */
  window.DEMO = DEMO;
  window.$ = (s, el) => (el || document).querySelector(s);
  window.esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  window.toast = msg => {
    let t = document.getElementById('toast');
    if (!t) { t = document.createElement('div'); t.id = 'toast'; t.setAttribute('role', 'status'); document.body.appendChild(t); }
    t.textContent = msg; t.className = 'show';
    clearTimeout(t._h); t._h = setTimeout(() => (t.className = ''), 3200);
  };
  // Foto kandidat, atau inisial bila belum ada foto
  window.photoOf = c => {
    if (c.photo && /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(c.photo)) return c.photo;
    const i = esc(String(c.name).split(/\s+/).map(w => w[0]).slice(0, 2).join('').toUpperCase());
    return 'data:image/svg+xml,' + encodeURIComponent(
      `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 360"><g fill="#0f4a43"><circle cx="150" cy="150" r="78"/><path d="M20 360c6-90 60-126 130-126s124 36 130 126z"/></g><text x="150" y="173" font-family="Georgia,serif" font-size="64" fill="#ffd84a" text-anchor="middle">${i}</text></svg>`);
  };
  // Perkecil foto sebelum diunggah; transparansi PNG tetap terjaga
  window.shrink = file => new Promise((ok, no) => {
    const img = new Image(), url = URL.createObjectURL(file);
    img.onload = () => {
      let max = 720, q = .85, out;
      do {
        const k = Math.min(1, max / Math.max(img.width, img.height));
        const c = document.createElement('canvas');
        c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
        const g = c.getContext('2d'); g.drawImage(img, 0, 0, c.width, c.height);
        out = c.toDataURL('image/webp', q);
        if (!out.startsWith('data:image/webp')) { // Safari lama: pakai JPEG
          g.globalCompositeOperation = 'destination-over'; g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height);
          out = c.toDataURL('image/jpeg', q);
        }
        max *= .85; q -= .05;
      } while (out.length > (DEMO ? 120000 : 400000) && max > 200);
      URL.revokeObjectURL(url); ok(out);
    };
    img.onerror = () => no(new Error('File ini bukan foto yang bisa dibaca (gunakan JPG/PNG)'));
    img.src = url;
  });
})();
