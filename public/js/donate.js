  document.querySelectorAll('button[data-copy-address]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const addr = btn.getAttribute('data-copy-address');
      const label = btn.querySelector('.copy-label');
      try {
        await navigator.clipboard.writeText(addr);
        if (label) {
          const original = label.textContent;
          label.textContent = 'Copied';
          setTimeout(() => { label.textContent = original; }, 2000);
        }
      } catch (err) {
        console.error('[donate] clipboard write failed:', err);
      }
    });
  });
