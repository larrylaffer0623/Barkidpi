(() => {
'use strict';
const kok = document.documentElement, $ = id => document.getElementById(id);
if (!document.createElement('canvas').getContext('2d')) return;   // çizilemiyorsa sayfa JS'siz hâliyle kalır
kok.classList.add('js');

/* ---------- fermuar ---------- */
const kapak = $('kapak');
if (kapak) {
  const azHareket = matchMedia('(prefers-reduced-motion: reduce)');
  const on = $('on'), cek = $('cek'), son = $('kur'), on2 = $('on2'), cek2 = $('cek2');
  const c1 = $('fermuar'), c2 = $('fermuar2');
  const sinir = (x, a, b) => Math.min(b, Math.max(a, x));

  // ys: sürgünün yeri, A: açıklığın yarı genişliği, ek: iki yakanın bütünüyle ayrılması
  function ciz(tuval, yazi, surgu, w, h, ekran, ys, A, ek) {
    const r = Math.min(2, devicePixelRatio || 1), x = tuval.getContext('2d');
    const W = Math.round(w * r), H = Math.round(h * r);
    if (tuval.width !== W || tuval.height !== H) { tuval.width = W; tuval.height = H; }
    x.setTransform(r, 0, 0, r, 0, 0); x.clearRect(0, 0, w, h);
    const tel = w <= 700, cx = w * (tel ? .83 : .7);
    const yar = y => (y < ys ? A * Math.pow((ys - y) / (ekran * .95), 1.45) : 0) + ek;
    const L = y => cx - yar(y) * (tel ? 1.25 : 1), R = y => cx + yar(y) * (tel ? .8 : 1);
    const acikSon = ek > 0 ? h : Math.min(h, ys), N = 40, l = [], q = [];
    for (let i = 0; i <= N; i++) { const y = -20 + (acikSon + 20) * i / N; l.push([L(y), y]); q.push([R(y), y]); }
    l.push([L(h + 20), h + 20]); q.push([R(h + 20), h + 20]);
    const yol = (a, d) => { x.beginPath(); a.forEach(([u, v], i) => i ? x.lineTo(u + d, v) : x.moveTo(u + d, v)); };
    const cizgi = (a, d, en, renk, tire) => { yol(a, d); x.lineWidth = en; x.strokeStyle = renk; x.setLineDash(tire || []); x.stroke(); };
    // Kumaşın astara düşen gölgesi: shadowBlur telefonda pahalı, birkaç saydam çizgi yeter.
    for (let en = 72; en > 6; en -= 6) { cizgi(l, 0, en, 'rgba(8,24,8,.03)'); cizgi(q, 0, en, 'rgba(8,24,8,.03)'); }
    x.fillStyle = '#101110';
    yol(l, 0); x.lineTo(-60, h + 20); x.lineTo(-60, -20); x.fill();
    yol(q, 0); x.lineTo(w + 60, h + 20); x.lineTo(w + 60, -20); x.fill();
    const bant = tel ? 16 : 22;
    cizgi(l, -bant / 2, bant, '#20221e'); cizgi(q, bant / 2, bant, '#20221e');
    cizgi(l, -bant - 8, 1.6, '#565a50', [9, 6]); cizgi(q, bant + 8, 1.6, '#565a50', [9, 6]);
    x.setLineDash([]); x.fillStyle = '#d9d7ce';
    const adim = tel ? 12 : 15, dw = tel ? 13 : 17, dh = tel ? 5.6 : 7;
    const dis = (f, solda, kay) => {
      for (let y = -14 + kay; y < h + 14;) {
        const eg = Math.atan2(f(y + .5) - f(y - .5), 1), X = f(y);
        if (X > -20 && X < w + 20) {
          const k = Math.cos(eg), s = Math.sin(eg);
          x.setTransform(r * k, -r * s, r * s, r * k, r * X, r * y);
          x.beginPath();
          x.roundRect ? x.roundRect(solda ? -4 : -dw + 4, -dh / 2, dw, dh, 2) : x.rect(solda ? -4 : -dw + 4, -dh / 2, dw, dh);
          x.fill();
        }
        y += adim * Math.max(.2, Math.cos(eg));
      }
    };
    dis(L, true, 0); dis(R, false, adim / 2);
    const o = tel ? .867 : 1.133;   // 52px / 68px genişlikteki sürgünün 60 birimlik çizime oranı
    surgu.style.transform = `translate(${cx}px,${ys - 32 * o}px)`;
    const p = ([u, v], d) => `${(u + d).toFixed(1)}px ${v.toFixed(1)}px`, b = bant + 12;
    yazi.style.clipPath = `polygon(evenodd,0 0,${w}px 0,${w}px ${h}px,0 ${h}px,0 0,${l.map(n => p(n, -b)).join()},${q.reverse().map(n => p(n, b)).join()},${p(l[0], -b)},0 0)`;
  }

  // Ekrana sığmayan kapak sabitlenirse düğmeleri görünmez kalır: kısa ekranda fermuar durur, sayfa normal akar.
  // Yalnızca genişlik değişince bakılır; telefonda adres çubuğu gizlenince sayfa zıplamasın.
  let canli, bakilan;
  const canliMi = () => {
    if (bakilan !== kok.clientWidth) { bakilan = kok.clientWidth; const d = on.querySelector('.dug'); canli = d.getBoundingClientRect().bottom - kapak.getBoundingClientRect().top <= innerHeight; }
    return canli && !azHareket.matches;
  };
  let w, h, yolu, p = -1, k = -1, son1 = 0, bekliyor = false;
  const hedefP = () => !kok.classList.contains('canli') ? 0 : sinir(scrollY / yolu, 0, 1);
  const hedefK = () => azHareket.matches ? 1 : sinir((innerHeight - son.getBoundingClientRect().top) / innerHeight, 0, 1);

  function cizP() {
    const tel = w <= 700, y0 = h * (tel ? .235 : .44), bitti = p >= .999;
    kapak.style.visibility = bitti ? 'hidden' : '';
    on.inert = p > .45;   // açıklığın kestiği düğmeye klavyeyle girilmesin
    if (bitti) return;
    const ek = p > .72 ? Math.pow((p - .72) / .28, 1.6) * w * 1.1 : 0;
    ciz(c1, on, cek, w, h, h, y0 + (h + 160 - y0) * Math.min(1, p / .8), (tel ? .62 : .3) * w + (tel ? .9 : .62) * w * p, ek);
    cek.style.visibility = ek > w * .05 ? 'hidden' : '';
  }
  function cizK() {
    const e = 1 - Math.pow(1 - k, 2);
    ciz(c2, on2, cek2, w, son.clientHeight, h, h * .8 + (56 - h * .8) * e, w * (w <= 700 ? .62 : .5), 0);
  }
  // Hedefe yumuşak yaklaşır (fare tekerleği basamak basamak kaydırır); varınca durur.
  function kare(t) {
    const g = 1 - Math.exp(-Math.min(64, t - son1 || 16) / 55); son1 = t;
    const hp = hedefP(), hk = hedefK();
    const yp = Math.abs(hp - p) < .0008 ? hp : p + (hp - p) * g, yk = Math.abs(hk - k) < .0008 ? hk : k + (hk - k) * g;
    if (yp !== p) { p = yp; cizP(); }
    if (yk !== k) { k = yk; cizK(); }
    if (p !== hp || k !== hk) requestAnimationFrame(kare); else { bekliyor = false; }
  }
  const iste = () => { if (!bekliyor) { bekliyor = true; son1 = performance.now(); requestAnimationFrame(kare); } };
  function kur() {
    kok.classList.toggle('canli', canliMi());
    w = kok.clientWidth; h = kapak.clientHeight; yolu = Math.max(1, kapak.parentElement.clientHeight - h);
    p = hedefP(); k = hedefK(); cizP(); cizK();
  }
  kur();
  addEventListener('scroll', iste, { passive: true });
  addEventListener('resize', kur);
  azHareket.addEventListener?.('change', kur);
  // Yazı tipi gelince ya da bir soru açılınca bölümün boyu değişir.
  if (window.ResizeObserver) new ResizeObserver(() => { cizK(); }).observe(son);
  addEventListener('load', kur);

  /* Sürgü: dokun ya da tıkla, fermuar açılır; tutup çekersen elinle açarsın. */
  const git = () => { const b = $('ici'); b.scrollIntoView({ behavior: azHareket.matches ? 'auto' : 'smooth' }); b.focus({ preventScroll: true }); };
  document.querySelectorAll('a[href="#ici"]').forEach(a => a.addEventListener('click', e => { e.preventDefault(); if (a !== cek || !cekildi) git(); cekildi = false; }));
  let tut = null, cekildi = false;
  cek.addEventListener('pointerdown', e => { if (!kok.classList.contains('canli') || e.button) return; cekildi = false; tut = { y: e.clientY, s: scrollY }; cek.setPointerCapture(e.pointerId); });
  cek.addEventListener('pointermove', e => {
    if (!tut) return;
    const d = e.clientY - tut.y; if (Math.abs(d) > 6) cekildi = true;
    if (cekildi) scrollTo(0, Math.max(0, tut.s + d * .8 * yolu / (h + 160 - h * (w <= 700 ? .235 : .44))));
  });
  const birak = () => { if (tut && cekildi && scrollY / yolu > .12) git(); tut = null; };
  cek.addEventListener('pointerup', birak); cek.addEventListener('pointercancel', () => { tut = null; cekildi = false; });

  /* ---------- sorular ---------- */
  const sorular = $('sorular'), genis = matchMedia('(min-width:900px)'), hepsi = [...sorular.querySelectorAll('details')];
  const boy = () => { const a = sorular.querySelector('details[open] .cevap'); sorular.style.minHeight = genis.matches && a ? a.offsetHeight + 'px' : ''; };
  hepsi.forEach(d => {
    d.addEventListener('toggle', () => { if (d.open) hepsi.forEach(o => { if (o !== d) o.open = false; }); boy(); });
    d.firstElementChild.addEventListener('click', e => { if (genis.matches && d.open) e.preventDefault(); });
  });
  addEventListener('resize', boy); boy(); document.fonts?.ready.then(boy);

  /* ---------- program penceresi (metinler Barkidpi.ps1'den) ---------- */
  const pen = $('pen'), ana = $('pAna'), ikincil = $('pIkincil'), secim = $('secim');
  const DURUM = {
    engel: ['ENGEL VAR', "İnternet sağlayıcının DNS'i kırmızı sitelere sahte adres veriyor. Tek tıkla temiz DNS'e geç.", 'DNS engeli', '192.168.1.1'],
    acik: ['AÇIK', 'Engel kalktı. Discord ya da tarayıcı açıksa tamamen kapatıp yeniden aç.', 'açılıyor', 'Google + Quad9'],
    kopruEngel: ['ENGEL VAR', 'Sağlayıcın bağlantıyı kesiyor, DNS yetmez. Barkidpi yalnızca kırmızı siteler için küçük bir köprü açar.', 'bağlantı engeli, köprü açar', '192.168.1.1'],
    kopruAcik: ['AÇIK', 'Engel kalktı. Discord ya da tarayıcı açıksa tamamen kapatıp yeniden aç.', 'açılıyor', '192.168.1.1'],
  };
  let saat = [], kopru = false;
  const yaz = (durum, baslik, aciklama, satir, dns) => {
    pen.dataset.durum = durum; $('pBaslik').textContent = baslik; $('pAciklama').textContent = aciklama;
    $('pSiteler').querySelectorAll('span').forEach(s => s.textContent = satir);
    if (dns) $('pDns').textContent = 'DNS  ' + dns;
  };
  const goster = d => {
    saat.forEach(clearTimeout); saat = []; yaz(d, ...DURUM[kopru ? (d === 'acik' ? 'kopruAcik' : 'kopruEngel') : d]);
    ana.disabled = false; ana.hidden = d !== 'engel'; ikincil.hidden = d !== 'acik'; $('pKutu').hidden = d !== 'acik'; $('pKutu').firstChild.checked = kopru;
    ikincil.textContent = kopru ? 'Köprüyü kaldır, eski ayara dön' : 'Eski DNS ayarına dön';
  };
  const calistir = (metin, sonuc) => {
    const odakta = pen.contains(document.activeElement); ana.disabled = true; ikincil.hidden = true; $('pKutu').hidden = true;
    yaz('bekle', 'AYARLANIYOR', metin, $('pSiteler').querySelector('span').textContent);
    saat = [setTimeout(() => yaz('bekle', 'KONTROL EDİLİYOR', 'Siteler deneniyor…', 'deneniyor…'), 1300),
      setTimeout(() => { goster(sonuc); if (odakta && document.activeElement === document.body) (sonuc === 'acik' ? ikincil : ana).focus({ preventScroll: true }); }, 2400)];
  };
  ana.disabled = false; secim.hidden = false;
  ana.addEventListener('click', () => calistir(kopru ? 'Köprü kuruluyor…' : 'Temiz DNS ayarlanıyor…', 'acik'));
  ikincil.addEventListener('click', () => calistir('Eski ayar geri yükleniyor…', 'engel'));
  secim.addEventListener('click', e => {
    const b = e.target.closest('button'); if (!b) return;
    secim.querySelectorAll('button').forEach(o => o.setAttribute('aria-pressed', o === b));
    kopru = b.dataset.tur === 'kopru'; goster('engel');
  });

  /* ---------- indirme: telefonda link gönderilir (program Windows'ta çalışır) ---------- */
  const ADRES = document.querySelector('link[rel=canonical]').href, KISA = ADRES.replace(/^https:\/\/|\/$/g, '');
  const telefon = /Android|iPhone|iPad|iPod/i.test(navigator.userAgent) || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1);
  const not = (a, metin, adres) => {
    const n = a.closest('.dug').nextElementSibling; n.textContent = metin;
    if (adres) { const s = document.createElement('span'); s.className = 'adres'; s.append(KISA.split('/')[0] + '/', document.createElement('wbr'), KISA.split('/')[1]); n.append(' ', s); }
  };
  document.querySelectorAll('[data-ana]').forEach(a => {
    if (telefon) {
      a.textContent = 'Linki bilgisayarına gönder'; a.href = ADRES; a.setAttribute('role', 'button');
      not(a, 'Program Windows için, ücretsiz. Bilgisayarda aç:', true);
      a.addEventListener('keydown', e => { if (e.key === ' ') { e.preventDefault(); a.click(); } });
      let paylasOlmadi = false;
      a.addEventListener('click', async e => {
        e.preventDefault();
        if (navigator.share && !paylasOlmadi) {
          try { await navigator.share({ title: 'Barkidpi', url: ADRES }); return; }
          catch (h) {
            if (h.name === 'AbortError') return;
            // Safari aynı dokunuşta ikinci izni vermez: kopyalama sonraki dokunuşa kalır.
            paylasOlmadi = true; a.textContent = 'Linki kopyala'; not(a, 'Paylaşım açılmadı, kopyalayabilirsin:', true); return;
          }
        }
        not(a, await kopyala(ADRES) ? 'Link kopyalandı. Kendine mesaj at, bilgisayarda aç:' : 'Kopyalanamadı. Bilgisayarda şu adresi yaz:', true);
      });
    } else a.addEventListener('click', () => {
      if (a.closest('.son')) not(a, 'İniyor. Bitince aşağıdaki adımları yap.');
      else { not(a, 'İniyor. '); const l = document.createElement('a'); l.href = '#kur'; l.textContent = 'Sonraki adımlar burada'; a.closest('.dug').nextElementSibling.append(l); }
    });
  });
}

/* ---------- kopyalama ---------- */
async function kopyala(metin) {
  try { await navigator.clipboard.writeText(metin); return true; } catch { /* eski yol */ }
  const t = document.createElement('textarea'); t.value = metin; t.readOnly = true; t.style.cssText = 'position:fixed;opacity:0';
  document.body.append(t); t.select(); t.setSelectionRange(0, metin.length);
  let oldu = false; try { oldu = document.execCommand('copy'); } catch { /* izin yok */ }
  t.remove(); return oldu;
}
const kop = $('kopyala');
if (kop) {
  kop.hidden = false;
  kop.addEventListener('click', async () => {
    const satirlar = [...document.querySelectorAll('#ps1 .s')].map(s => s.textContent);
    $('kopyaSonuc').textContent = await kopyala(satirlar.join('\n') + '\n') ? `Kopyalandı: Barkidpi.ps1, ${satirlar.length} satır.` : 'Kopyalanamadı. GitHub sayfasından kopyalayabilirsin.';
  });
}
})();
