  (function () {
    const els = document.querySelectorAll('.countup');
    if (!els.length) return;
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;

    function parse(raw) {
      // Accept "123", "184.4M", "21,600", "83.8265". Returns { num, format }
      // where format() reproduces the original suffix/separator/decimals.
      const cleaned = String(raw).replace(/,/g, '');
      const m = /^(\d+(?:\.\d+)?)(.*)$/.exec(cleaned);
      if (!m) return null;
      const n = parseFloat(m[1]);
      if (!Number.isFinite(n)) return null;
      const suffix = m[2];
      const decimals = (m[1].split('.')[1] || '').length;
      const hasComma = String(raw).includes(',');
      return {
        target: n,
        format: (v) => {
          let s = decimals ? v.toFixed(decimals) : Math.round(v).toString();
          if (hasComma) s = s.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
          return s + suffix;
        },
      };
    }

    function animate(el, parsed, duration) {
      const start = performance.now();
      const ease = (t) => 1 - Math.pow(1 - t, 3);
      const step = (now) => {
        const t = Math.min(1, (now - start) / duration);
        el.textContent = parsed.format(parsed.target * ease(t));
        if (t < 1) requestAnimationFrame(step);
      };
      requestAnimationFrame(step);
    }

    const io = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (!e.isIntersecting) continue;
        const el = e.target;
        const parsed = parse(el.dataset.countup);
        if (parsed) animate(el, parsed, 1400);
        io.unobserve(el);
      }
    }, { threshold: 0.4 });
    els.forEach((el) => io.observe(el));
  })();
