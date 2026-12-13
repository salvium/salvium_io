  (function () {
    const search = document.getElementById('blog-search');
    const reset = document.getElementById('blog-reset');
    const empty = document.getElementById('blog-empty');
    const count = document.getElementById('blog-result-count');
    const grid = document.getElementById('blog-grid');
    const buttons = Array.from(document.querySelectorAll('.category-btn'));
    if (!search || !grid) return;

    const ACTIVE = 'border-[color:var(--color-teal)]/40 bg-[color:var(--color-teal)]/10 text-white';
    const INACTIVE = 'border-white/10 bg-white/[0.02] text-white/70 hover:border-white/20 hover:text-white';

    let activeCategory = 'All';

    function setActiveCategory(cat) {
      activeCategory = cat;
      buttons.forEach((b) => {
        const isActive = b.dataset.category === cat;
        b.setAttribute('aria-pressed', isActive ? 'true' : 'false');
        // Toggle the colour classes by swapping every space-separated
        // class atomically — keeps the markup simple at the cost of a
        // little duplication.
        ACTIVE.split(' ').forEach((c) => b.classList.toggle(c, isActive));
        INACTIVE.split(' ').forEach((c) => b.classList.toggle(c, !isActive));
        const counter = b.querySelector('.count');
        if (counter) {
          counter.classList.toggle('text-[color:var(--color-teal)]', isActive);
          counter.classList.toggle('text-white/40', !isActive);
        }
      });
      apply();
    }

    function apply() {
      const q = search.value.trim().toLowerCase();
      const cards = Array.from(grid.querySelectorAll('.post-card'));
      let shown = 0;
      cards.forEach((card) => {
        const cat = card.dataset.category;
        const haystack = card.dataset.search || '';
        const catOk = activeCategory === 'All' || cat === activeCategory;
        const qOk = !q || haystack.includes(q);
        const visible = catOk && qOk;
        card.style.display = visible ? '' : 'none';
        if (visible) shown++;
      });
      if (count) {
        const filterTag = activeCategory !== 'All' ? ' · ' + activeCategory : '';
        const queryTag = q ? ' · "' + q + '"' : '';
        count.textContent = shown + (shown === 1 ? ' post' : ' posts') + filterTag + queryTag;
      }
      if (empty) empty.classList.toggle('hidden', shown !== 0);
      if (grid) grid.classList.toggle('hidden', shown === 0);
    }

    buttons.forEach((b) => b.addEventListener('click', () => setActiveCategory(b.dataset.category)));
    search.addEventListener('input', apply);
    if (reset) reset.addEventListener('click', () => { search.value = ''; setActiveCategory('All'); });
  })();
