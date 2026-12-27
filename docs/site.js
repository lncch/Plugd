(function () {
  var $ = function (s, el) { return (el || document).querySelector(s); }, all = function (s, el) { return [].slice.call((el || document).querySelectorAll(s)); };

  // The small Download button shows up once the page's own one has scrolled away.
  var bar = $('.bar'), get = $('#get') || $('main .btn.primary');
  if (get && 'IntersectionObserver' in window) {
    new IntersectionObserver(function (e) { bar.classList.toggle('hold', e[0].isIntersecting); }, { rootMargin: '-70px 0px 0px' }).observe(get);
  }
  var menu = $('.menu');
  menu.addEventListener('click', function (e) { if (e.target.closest('a')) menu.open = false; });
  menu.addEventListener('keydown', function (e) { if (e.key === 'Escape') { menu.open = false; $('summary', menu).focus(); } });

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

  // The parked cars turn their lights on for a tap too.
  all('.lineup svg').forEach(function (c) { c.addEventListener('click', function () { c.classList.toggle('lit'); }); });

  var demo = $('.demo');
  if (!demo) return;
  var beam = {"sedan": 94.5, "hatchback": 97.0, "suv": 81.5, "pickup": 73.5, "coupe": 95.5, "mpv": 96.0, "van": 85.0}, body = $('.body', demo);
  function pick(input) {
    clearTimeout(join);
    delete demo.dataset.covered;
    var v = input.value;
    if (input.name === 'state') demo.dataset.state = v;
    if (input.name === 'paint') document.documentElement.style.setProperty('--paint', '#' + v);
    if (input.name === 'shape') {
      all('.mine').forEach(function (u) { u.setAttribute('href', '#car-' + v); });
      demo.style.setProperty('--beam', beam[v] + 'px');
      body.classList.remove('arrive'); body.getBoundingClientRect(); body.classList.add('arrive');
    }
  }
  all('input', demo).forEach(function (i) { i.addEventListener('change', function () { pick(i); }); });
  // Once: the cover comes off, then the cable joins up.
  var join = setTimeout(function () {
    delete demo.dataset.covered;
    join = setTimeout(function () { $('[name=state][value=on]', demo).checked = true; demo.dataset.state = 'on'; }, 900);
  }, 800);
})();
