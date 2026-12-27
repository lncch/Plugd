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

  var still = matchMedia('(prefers-reduced-motion: reduce)');

  // Three problems: click, the arrow keys, or on a large screen just scroll.
  var tabs = all('[role=tab]'), story = $('.story'), large = matchMedia('(min-width: 1001px) and (min-height: 660px)'), busy = 0;
  function pick(tab) {
    tabs.forEach(function (x) {
      var on = x === tab;
      x.setAttribute('aria-selected', on); x.tabIndex = on ? 0 : -1;
      document.getElementById(x.getAttribute('aria-controls')).hidden = !on;
    });
  }
  function go(i) {
    pick(tabs[i]);
    if (!story.classList.contains('pinned')) return;
    busy = Date.now() + 900;
    scrollTo({ top: story.offsetTop + (story.offsetHeight - innerHeight) * (i + .5) / tabs.length, behavior: 'smooth' });
  }
  function tell() {
    var at = -story.getBoundingClientRect().top / (story.offsetHeight - innerHeight) * tabs.length;
    tabs.forEach(function (x, i) { x.style.setProperty('--p', Math.max(0, Math.min(1, at - i)).toFixed(3)); });
    var now = tabs[Math.max(0, Math.min(tabs.length - 1, Math.floor(at)))];
    if (Date.now() > busy && now.tabIndex) pick(now);
  }
  if (story) {
    var fit = function () { story.classList.toggle('pinned', large.matches && !still.matches); if (story.classList.contains('pinned')) tell(); };
    addEventListener('scroll', function () { if (story.classList.contains('pinned')) requestAnimationFrame(tell); }, { passive: true });
    large.addEventListener('change', fit); still.addEventListener('change', fit); fit();
  }
  tabs.forEach(function (x, i) {
    x.addEventListener('click', function () { go(i); });
    x.addEventListener('keydown', function (e) {
      var next = { ArrowRight: 1, ArrowLeft: -1, ArrowDown: 1, ArrowUp: -1 }[e.key];
      if (!next) return;
      e.preventDefault();
      if (document.dir === 'rtl' && /t$/.test(e.key)) next = -next;
      var to = (i + next + tabs.length) % tabs.length;
      go(to); tabs[to].focus({ preventScroll: true });
    });
  });

  // What is below the screen comes up softly when it is reached, one after another.
  if (window.IntersectionObserver && !still.matches) {
    var rising = new IntersectionObserver(function (list) {
      var n = 0;
      list.forEach(function (e) {
        if (!e.isIntersecting && e.boundingClientRect.top > 0) return;
        if (e.isIntersecting) e.target.style.transitionDelay = n++ * 70 + 'ms';
        e.target.classList.remove('wait'); rising.unobserve(e.target);
        setTimeout(function () { e.target.style.transitionDelay = ''; }, 1500);
      });
    }, { rootMargin: '0px 0px -8% 0px' });
    all('.home section:not(.story) :is(h2, .lead, .codes div, .side .shot, #live li, .how li, .more, .feats div, details, .cta), .home section:not(.story) .wrap > .req').forEach(function (x) {
      if (x.getBoundingClientRect().top < innerHeight) return;
      x.classList.add('rise', 'wait'); rising.observe(x);
    });
  }

  // Live readings: a new value every second, and the line moves along. Still while out of sight or with less motion.
  var live = $('#live');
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
        if (seen && !still.matches && r.line.animate) r.line.animate([{ transform: 'none' }, { transform: 'translateX(-10px)' }], { duration: 1000, fill: 'forwards' });
      });
    };
    var count = function (from) {   // the numbers glide to the new value
      var start = performance.now(), step = function (now) {
        var k = Math.min(1, (now - start) / 700), e = 1 - Math.pow(1 - k, 3);
        rows.forEach(function (r) { r.value.textContent = (r.at(from) + (r.at(clock) - r.at(from)) * e).toFixed(r.digits); });
        if (k < 1) requestAnimationFrame(step);
      };
      requestAnimationFrame(step);
    };
    draw(); count(clock);
    setInterval(function () { if (seen && !still.matches && !document.hidden) { clock++; draw(); count(clock - 1); } }, 1000);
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
