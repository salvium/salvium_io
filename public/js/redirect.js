(function () {
  const root = document.documentElement;
  let target = root.dataset.redirectTarget || '';
  if (!target) return;
  if (target.charAt(0) === '/') {
    target += window.location.search || '';
    target += window.location.hash || '';
  }
  window.location.replace(target);
}());
