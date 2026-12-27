(function () {
  var $ = function (s, el) { return (el || document).querySelector(s); }, all = function (s, el) { return [].slice.call((el || document).querySelectorAll(s)); };
  var bar = $('.bar'), menu = $('.menu'), get = $('#get') || $('main .btn.primary');

  // The small Download button shows up once the page's own one has scrolled away.
  if (get && 'IntersectionObserver' in window) {
    new IntersectionObserver(function (e) { bar.classList.toggle('hold', e[0].isIntersecting); }, { rootMargin: '-64px 0px 0px' }).observe(get);
  }
  // The header takes the color of the part of the page under it.
  var darks = all('main .dark, footer.dark'), waiting = false;
  function look() {
    waiting = false;
    bar.classList.toggle('moved', scrollY > 8);
    bar.classList.toggle('dark', darks.some(function (d) { var r = d.getBoundingClientRect(); return r.top <= 32 && r.bottom > 32; }));
  }
  addEventListener('scroll', function () { if (!waiting) { waiting = true; requestAnimationFrame(look); } }, { passive: true });
  addEventListener('resize', look); look();

  menu.addEventListener('click', function (e) { if (e.target.closest('a')) menu.open = false; });
  menu.addEventListener('keydown', function (e) { if (e.key === 'Escape') { menu.open = false; $('summary', menu).focus(); } });
  document.addEventListener('click', function (e) { if (!menu.contains(e.target)) menu.open = false; });

  // A link like #adapters opens the question it points at.
  function open() { var q = location.hash.length > 1 && document.getElementById(location.hash.slice(1)); if (q && q.tagName === 'DETAILS') { q.open = true; q.scrollIntoView(); } }
  addEventListener('hashchange', open); open();

  if (navigator.clipboard) all('.copy').forEach(function (b) {
    var name = b.textContent;
    b.hidden = false;
    b.addEventListener('click', function () {
      navigator.clipboard.writeText(b.dataset.copy).then(function () {
        b.textContent = b.dataset.done;
        setTimeout(function () { b.textContent = name; }, 2000);
      });
    });
  });
})();
