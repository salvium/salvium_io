  (function () {
    // ── Header scroll state ────────────────────────────────────────────
    // Sets data-scrolled="true" once the page has scrolled past 12px so
    // CSS can swap from transparent → glass-blur. rAF-throttled because
    // scroll fires constantly.
    const header = document.getElementById('site-header');
    if (header) {
      let ticking = false;
      function updateScrollState() {
        header.dataset.scrolled = window.scrollY > 12 ? 'true' : 'false';
        ticking = false;
      }
      updateScrollState();
      window.addEventListener('scroll', () => {
        if (!ticking) {
          requestAnimationFrame(updateScrollState);
          ticking = true;
        }
      }, { passive: true });
    }

    // ── Desktop dropdowns: keyboard + tap ──────────────────────────────
    document.querySelectorAll('.nav-group').forEach((group) => {
      const btn = group.querySelector('button');
      if (!btn) return;
      btn.addEventListener('click', (e) => {
        e.preventDefault();
        const isOpen = group.getAttribute('data-open') === 'true';
        // Close any other open group first so only one is open at a time
        document.querySelectorAll('.nav-group[data-open="true"]').forEach((g) => g.removeAttribute('data-open'));
        if (!isOpen) {
          group.setAttribute('data-open', 'true');
          btn.setAttribute('aria-expanded', 'true');
        } else {
          btn.setAttribute('aria-expanded', 'false');
        }
      });
    });
    // Close dropdowns when clicking outside
    document.addEventListener('click', (e) => {
      if (!e.target.closest('.nav-group')) {
        document.querySelectorAll('.nav-group[data-open="true"]').forEach((g) => {
          g.removeAttribute('data-open');
          g.querySelector('button')?.setAttribute('aria-expanded', 'false');
        });
      }
    });

    // ── Mobile drawer ──────────────────────────────────────────────────
    const toggle = document.getElementById('mobile-menu-toggle');
    const drawer = document.getElementById('mobile-drawer');
    const iconOpen = document.getElementById('menu-icon-open');
    const iconClose = document.getElementById('menu-icon-close');
    if (!toggle || !drawer) return;

    function setOpen(open) {
      toggle.setAttribute('aria-expanded', String(open));
      toggle.setAttribute('aria-label', open ? 'Close menu' : 'Open menu');
      drawer.dataset.open = open ? 'true' : 'false';
      iconOpen?.classList.toggle('hidden', open);
      iconClose?.classList.toggle('hidden', !open);
      document.body.style.overflow = open ? 'hidden' : '';
      // Mark the drawer inert when closed so its links/buttons aren't
      // tab-reachable from the page underneath. inert is supported in
      // every modern browser; older agents fall back to ignoring it
      // (visibility:hidden in our CSS already removes them from the AT
      // tree, so the only behaviour gained here is keyboard tab-out).
      if (open) {
        drawer.removeAttribute('inert');
      } else {
        drawer.setAttribute('inert', '');
      }
    }
    // Initial state: drawer is closed, so make it inert from page load.
    drawer.setAttribute('inert', '');
    toggle.addEventListener('click', () => {
      setOpen(toggle.getAttribute('aria-expanded') !== 'true');
    });
    drawer.querySelectorAll('a').forEach((a) => a.addEventListener('click', () => setOpen(false)));
    // Explicit close button inside the drawer (in addition to closing
    // when the user taps any link or the header hamburger).
    document.getElementById('mobile-drawer-close')?.addEventListener('click', () => setOpen(false));
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        setOpen(false);
        document.querySelectorAll('.nav-group[data-open="true"]').forEach((g) => g.removeAttribute('data-open'));
      }
    });
    window.matchMedia('(min-width: 1024px)').addEventListener('change', (e) => { if (e.matches) setOpen(false); });

    // Mobile drawer accordion groups
    drawer.querySelectorAll('.drawer-group-toggle').forEach((btn) => {
      btn.addEventListener('click', () => {
        const li = btn.closest('.drawer-group');
        if (!li) return;
        const open = li.getAttribute('data-open') === 'true';
        li.setAttribute('data-open', open ? 'false' : 'true');
        btn.setAttribute('aria-expanded', open ? 'false' : 'true');
      });
    });
  })();
