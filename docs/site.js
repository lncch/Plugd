(function () {
  var $ = function (s, el) { return (el || document).querySelector(s); }, all = function (s, el) { return [].slice.call((el || document).querySelectorAll(s)); };
  var bar = $('.bar');

  // The header takes the color of the part of the page under it.
  var darks = all('main .dark, footer.dark'), waiting = false;
  function look() {
    waiting = false;
    bar.classList.toggle('moved', scrollY > 8);
    bar.classList.toggle('dark', darks.some(function (d) { var r = d.getBoundingClientRect(); return r.top <= 32 && r.bottom > 32; }));
  }
  addEventListener('scroll', function () { if (!waiting) { waiting = true; requestAnimationFrame(look); } }, { passive: true });
  addEventListener('resize', look); look();

  all('.drop').forEach(function (menu) {
    menu.addEventListener('click', function (e) { if (e.target.closest('a')) menu.open = false; });
    menu.addEventListener('keydown', function (e) { if (e.key === 'Escape') { menu.open = false; $('summary', menu).focus(); } });
    document.addEventListener('click', function (e) { if (!menu.contains(e.target)) menu.open = false; });
  });

  // A link like #adapters opens the question it points at.
  function open() { var q = location.hash.length > 1 && document.getElementById(location.hash.slice(1)); if (q && q.tagName === 'DETAILS') { q.open = true; q.scrollIntoView(); } }
  addEventListener('hashchange', open); open();

  // Three problems: click, or the arrow keys.
  var tabs = all('[role=tab]');
  function pick(tab) {
    tabs.forEach(function (x) {
      var on = x === tab;
      x.setAttribute('aria-selected', on); x.tabIndex = on ? 0 : -1;
      document.getElementById(x.getAttribute('aria-controls')).hidden = !on;
    });
  }
  tabs.forEach(function (x, i) {
    x.addEventListener('click', function () { pick(x); });
    x.addEventListener('keydown', function (e) {
      var next = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
      if (!next) return;
      if (document.dir === 'rtl') next = -next;
      var to = tabs[(i + next + tabs.length) % tabs.length];
      pick(to); to.focus();
    });
  });

  // Live readings: a new value every second, and the line moves along. Still while out of sight or with less motion.
  var still = matchMedia('(prefers-reduced-motion: reduce)'), live = $('#live');
  if (live) {
    var clock = 60, seen = false;
    var car = [
      function (t) { return 1840 + 420 * Math.sin(t / 5) + 160 * Math.sin(t / 1.7); },
      function (t) { return 62 + 9 * Math.sin(t / 9); },
      function (t) { return 90 + 1.4 * Math.sin(t / 14); },
      function (t) { return 34 + 13 * Math.sin(t / 5 + .6) + 5 * Math.sin(t / 1.9); },
      function (t) { return 14.2 + .12 * Math.sin(t / 3); }
    ], span = [[1100, 2500], [45, 79], [80, 100], [8, 60], [13.6, 14.8]];
    var rows = all('li', live).map(function (li, i) { return { value: $('i', li), line: $('path', li), at: car[i], lo: span[i][0], hi: span[i][1], digits: i === 4 ? 1 : 0 }; });
    var draw = function () {
      rows.forEach(function (r) {
        var d = '';
        for (var k = 0; k <= 61; k++) d += (k ? 'L' : 'M') + k * 10 + ' ' + (44 - 40 * (r.at(clock - 60 + k) - r.lo) / (r.hi - r.lo)).toFixed(1);
        r.line.setAttribute('d', d);
        r.value.textContent = r.at(clock).toFixed(r.digits);
        if (seen && !still.matches && r.line.animate) r.line.animate([{ transform: 'none' }, { transform: 'translateX(-10px)' }], { duration: 1000, fill: 'forwards' });
      });
    };
    draw();
    setInterval(function () { if (seen && !still.matches && !document.hidden) { clock++; draw(); } }, 1000);
    if (window.IntersectionObserver) new IntersectionObserver(function (e) { seen = e[0].isIntersecting; }).observe(live);
  }

  // The port at the end gets power when it comes into view.
  var port = $('.port');
  if (port && window.IntersectionObserver) {
    port.classList.add('wait');
    new IntersectionObserver(function (e, o) { if (e[0].isIntersecting) { port.classList.remove('wait'); o.disconnect(); } }, { threshold: .6 }).observe(port);
  }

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
