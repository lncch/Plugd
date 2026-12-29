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
  var tabs = all('.tabs [role=tab]'), story = $('.story'), large = matchMedia('(min-width: 1001px) and (min-height: 660px)'), busy = 0;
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
    all('.home section:not(.story) :is(h2, .lead, .codes div, .side .shot, #live li, .how ol > li, .feats > li, details, .cta, .dial, #hold), .home section:not(.story) .wrap > .req').forEach(function (x) {
      if (x.getBoundingClientRect().top < innerHeight) return;
      x.classList.add('rise', 'wait'); rising.observe(x);
    });
  }

  // The four pieces of the app play when they are reached, and again under the mouse. Without this they show how they end.
  if (window.IntersectionObserver && !still.matches) {
    var reached = new IntersectionObserver(function (list) {
      list.forEach(function (e) { if (e.isIntersecting) { e.target.parentNode.classList.remove('hold'); reached.unobserve(e.target); } });
    }, { threshold: .8 });
    all('.feats > li').forEach(function (li) {
      var began = 0;
      li.classList.add('play', 'hold'); reached.observe($('.bit', li));
      li.addEventListener('pointerenter', function (e) {
        if (e.pointerType !== 'mouse' || li.classList.contains('hold') || Date.now() - began < 3000) return;
        began = Date.now(); li.classList.remove('play'); void li.offsetWidth; li.classList.add('play');
      });
    });
  }

  // A small engine: gears, load, coolant. It drives by itself; holding the button is the pedal.
  // The app's window at the top and the readings further down both show it.
  var engine = $('#live');
  if (engine) {
    var RATE = 10, KEEP = 600, GEARS = [128, 76, 51, 38, 30, 25], PULL = [24, 17, 12, 8, 6, 4];
    var RANGE = { rpm: [400, 6400], speed: [0, 150], coolant: [60, 110], load: [0, 100], throttle: [0, 100], air: [10, 50], pressure: [0, 105], battery: [12.8, 15], fuel: [0, 100], oil: [60, 130], run: [0, 60], rate: [0, 40], trim: [-12, 12], long: [-12, 12], flow: [0, 160], outside: [0, 45] };
    var CLOSE = { rpm: [900, 3900], speed: [15, 105], coolant: [70, 105], load: [0, 85], throttle: [0, 75], air: [20, 40], pressure: [15, 85], battery: [13.4, 14.8], fuel: [40, 85], oil: [80, 105], run: [0, 60], rate: [0, 22], trim: [-8, 8], long: [-8, 8], flow: [0, 90], outside: [10, 35] };   // the calmer drive at the top
    var past = {}, car = { rpm: 1800, speed: 58, coolant: 88, load: 30, throttle: 20, air: 30, pressure: 40, battery: 14.2, fuel: 64, oil: 93, run: 24, rate: 4, trim: 1, long: 2, flow: 20, outside: 23 }, gear = 3, foot = 0, held = false, time = 0, shifted = 0, stored = 0;
    Object.keys(RANGE).forEach(function (k) { past[k] = []; });
    var drive = function (dt) {
      time += dt;
      var want = 60 + 27 * Math.sin(time / 6.5) + 9 * Math.sin(time / 2.7);
      var press = held ? 1 : Math.max(0, Math.min(.65, .26 + (want - car.speed) * .05));
      if (!held && car.speed > want + 14) press = 0;
      foot += (press - foot) * Math.min(1, dt * 7);
      if (time - shifted > .55) {
        if (car.speed * GEARS[gear] > 2100 + foot * 4000 && gear < 5) { gear++; shifted = time; }
        else if (car.speed * GEARS[gear] < 1150 + foot * 1500 && gear) { gear--; shifted = time; }
      }
      var changing = time - shifted < .16;
      car.speed = Math.max(0, Math.min(145, car.speed + dt * (changing ? 0 : foot * PULL[gear] - (1 - foot) * (1.5 + car.speed * .05))));
      var turn = Math.max(820, car.speed * GEARS[gear]) + 26 * Math.sin(time * 9) + foot * 60 * Math.sin(time * 23);
      car.rpm += (turn - car.rpm) * Math.min(1, dt * 9);
      var slow = function (k, to, by) { car[k] += (to - car[k]) * Math.min(1, dt * by); };
      slow('load', changing ? 12 : 16 + foot * 76 + 2 * Math.sin(time * 3), 8);
      slow('throttle', 13 + foot * 78, 10);
      slow('pressure', changing ? 34 : 30 + foot * 70, 7);
      slow('coolant', 88 + foot * 9, .12); slow('air', 31 - car.speed * .05 + foot * 3, .3);
      car.flow = car.rpm * car.pressure / 3600; car.rate = car.flow * .3; car.trim = 3 * Math.sin(time * 1.3) + 1.5 * Math.sin(time * 3.1);
      car.oil = 93 + (car.coolant - 88) * .7; car.run = 24 + time / 60; car.fuel = 64.4 - time / 900;
      slow('battery', 14.2 - foot * .25 + .05 * Math.sin(time * 2), 2);
      while (stored < time * RATE) { stored++; for (var k in past) { past[k].push(car[k]); if (past[k].length > KEEP + 20) past[k].shift(); } }
    };
    while (time < 64) drive(.05);
    // the line of one reading over the last `count` samples, every `step`th, moving evenly to the left
    var trace = function (k, count, step, high, range) {
      var list = past[k], lo = range[k][0], hi = range[k][1], first = stored - list.length, d = '';
      var y = function (v) { return (high - 2 - (high - 4) * Math.max(0, Math.min(1, (v - lo) / (hi - lo)))).toFixed(1); };
      for (var n = Math.ceil((stored - count) / step) * step; n <= stored; n += step) {
        var x = 600 - (time * RATE + 1 - n) / count * 600;
        if (list[n - 1 - first] !== undefined) d += (d ? 'L' : 'M') + x.toFixed(1) + ' ' + y(list[n - 1 - first]);
      }
      return d + 'L600 ' + y(car[k]);
    };
    var digits = function (k) { return k === 'battery' || k === 'rate' ? 1 : 0; };
    var rows = all('li', engine).map(function (li, i) { return { k: ['speed', 'coolant', 'load', 'battery'][i], value: $('i', li), line: $('path', li) }; });
    var app = $('.win'), livePage = $('#v-live'), stopped = false, lines = all('[data-row]', app).map(function (li) { return { k: li.dataset.row, li: li, value: $('i', li), range: $('em', li), line: $('.line', li) }; });
    var ticks = all('.dial path'), rpm = $('#rpm'), lit = -1, spoke = 0, seen = { app: true, engine: false };
    var show = function (now) {
      var speak = now - spoke > 120;   // numbers change eight times a second, so they can be read
      if (speak) spoke = now;
      if (seen.engine) {
        rows.forEach(function (r) { r.line.setAttribute('d', trace(r.k, 150, 1, 48, RANGE)); if (speak) r.value.textContent = car[r.k].toFixed(digits(r.k)); });
        var to = Math.round(car.rpm / 100);
        if (to !== lit) { ticks.forEach(function (x, i) { x.classList.toggle('on', i <= to); }); lit = to; }
        if (speak) rpm.textContent = Math.round(car.rpm / 10) * 10;
      }
      if (seen.app && !stopped && !livePage.hidden) lines.forEach(function (r) {
        if (r.li.hidden) return;
        r.line.setAttribute('d', trace(r.k, 600, 5, 50, CLOSE));
        if (speak) { r.value.textContent = car[r.k].toFixed(digits(r.k)); r.range.textContent = Math.min.apply(0, past[r.k]).toFixed(digits(r.k)) + ' – ' + Math.max.apply(0, past[r.k]).toFixed(digits(r.k)); }
      });
    };
    // The window works like the app: its menu, its links between pages, and its buttons.
    var menu = all('[data-page]', app), visit = function (id, focus) {
      shut();
      menu.forEach(function (x) {
        var on = x.dataset.page === id;
        x.setAttribute('aria-selected', on); x.tabIndex = on ? 0 : -1; $('#v-' + x.dataset.page).hidden = !on;
        if (!on) return;
        if (focus) x.focus({ preventScroll: true });
        var list = x.parentNode;   // on a phone the menu scrolls sideways
        if (list.scrollWidth > list.clientWidth) list.scrollBy({ left: x.getBoundingClientRect().left - list.getBoundingClientRect().left - (list.clientWidth - x.offsetWidth) / 2, behavior: still.matches ? 'auto' : 'smooth' });
      });
    };
    var row = menu[0].parentNode, now = $('[aria-selected=true]', row);   // the open page starts in the middle of the phone's menu
    if (row.scrollWidth > row.clientWidth) row.scrollLeft += now.getBoundingClientRect().left - row.getBoundingClientRect().left - (row.clientWidth - now.offsetWidth) / 2;
    menu.forEach(function (x, i) {
      x.addEventListener('keydown', function (e) {
        var rtl = document.dir === 'rtl' ? -1 : 1, by = { ArrowDown: 1, ArrowUp: -1, ArrowRight: rtl, ArrowLeft: -rtl }[e.key];
        if (!by) return;
        e.preventDefault(); visit(menu[(i + by + menu.length) % menu.length].dataset.page, true);
      });
    });
    // Live readings: drag one from the list onto the page, back again, or to another place. A click in the list does the same.
    var board = $('.traces', app), picker = $('.picker', app), inner = $('.w', app), byKey = function (k) { return $('[data-row=' + k + ']', board); };
    var onPage = function () { return all('[data-row]', board).filter(function (x) { return !x.hidden; }); }, spots = [], lifted;
    var measure = function () { spots = onPage().map(function (x) { return { x: x, r: x.getBoundingClientRect() }; }); };
    var change = function (what) {   // the rows slide to their new places
      measure(); var old = spots; what();
      var n = onPage().length, say = $('.count', app), i = 0;
      board.style.setProperty('--n', Math.ceil(n / 2));
      say.textContent = say.dataset.say.replace(/%lld/g, function () { return i++ ? board.children.length : n; });
      all('[data-pick]', picker).forEach(function (b) { var on = !byKey(b.dataset.pick).hidden; b.setAttribute('aria-pressed', on); b.disabled = on && n === 1; });
      measure();
      if (!still.matches) spots.forEach(function (s) {
        var o = old.filter(function (y) { return y.x === s.x; })[0];
        if (!o) s.x.animate([{ opacity: 0 }, { opacity: 1 }], 200);
        else if (o.r.left !== s.r.left || o.r.top !== s.r.top) s.x.animate([{ transform: 'translate(' + (o.r.left - s.r.left) + 'px,' + (o.r.top - s.r.top) + 'px)' }, { transform: 'none' }], { duration: 300, easing: 'cubic-bezier(.22, 1, .36, 1)' });
      });
      spoke = 0;
    };
    var put = function (x, on, before) {   // before: a row, or nothing for the end
      if (!on && onPage().length === 1) return;
      change(function () { x.hidden = !on; if (on) board.insertBefore(x, before || null); });
    };
    var within = function (r, e) { return e.clientX >= r.left && e.clientX <= r.right && e.clientY >= r.top && e.clientY <= r.bottom; };
    var dropped;
    app.addEventListener('pointerdown', function (e) {
      dropped = false;
      var from = e.target.closest('.traces [data-row], .picker [data-pick]');
      if (!from || e.button || e.pointerType === 'touch' || recording && from.dataset.pick) return;   // a finger scrolls and taps
      var x = byKey(from.dataset.row || from.dataset.pick), was = !x.hidden, listed = !!from.dataset.pick, start = from.getBoundingClientRect(), copy;
      var move = function (m) {
        var dx = m.clientX - e.clientX, dy = m.clientY - e.clientY;
        if (!copy) {
          if (Math.hypot(dx, dy) < 5) return;
          copy = lifted = from.cloneNode(true); copy.classList.add('lifted'); copy.removeAttribute('data-row'); copy.setAttribute('aria-hidden', true);
          var w = inner.getBoundingClientRect();
          copy.style.cssText = 'left:' + (start.left - w.left) + 'px;top:' + (start.top - w.top) + 'px;width:' + start.width + 'px;height:' + start.height + 'px';
          inner.appendChild(copy); app.classList.add('dragging'); x.classList.add('gap'); measure();
        }
        copy.style.transform = 'translate(' + dx + 'px,' + dy + 'px)';
        var on = !x.hidden, list = within(picker.getBoundingClientRect(), m);
        if (list || !within($('.board', app).getBoundingClientRect(), m)) { var stays = list ? listed && was : was; if (on !== stays) put(x, stays); return; }
        var over = spots.filter(function (s) { return within(s.r, m); })[0];
        if (over && over.x !== x) { var rows = onPage(), after = on && rows.indexOf(over.x) > rows.indexOf(x); put(x, true, after ? over.x.nextSibling : over.x); }
        else if (!over && !on) put(x, true);
      };
      var up = function () {
        document.removeEventListener('pointermove', move); document.removeEventListener('pointerup', up); document.removeEventListener('pointercancel', up);
        if (!copy) return;
        dropped = true; app.classList.remove('dragging');
        var to = (x.hidden ? $('[data-pick=' + x.dataset.row + ']', picker) : x), end = spots.filter(function (s) { return s.x === x; })[0], r = end && !x.hidden ? end.r : to.getBoundingClientRect();
        copy.style.transition = still.matches ? 'none' : 'transform .22s cubic-bezier(.22, 1, .36, 1)';
        copy.style.transform = 'translate(' + (r.left - start.left) + 'px,' + (r.top - start.top) + 'px)';
        setTimeout(function () { copy.remove(); x.classList.remove('gap'); }, still.matches ? 0 : 220);
      };
      document.addEventListener('pointermove', move); document.addEventListener('pointerup', up); document.addEventListener('pointercancel', up);
    });
    var choose = function (on) { app.classList.toggle('choosing', on); label($('[data-do=choose]', app), on); };
    // A list or a small panel beside the button that opened it: under it, or above where there is more room.
    var float, opener, choices = function () { return all('[role=option]', float); };
    var shut = function (back) {
      if (!float) return;
      var b = opener; float.hidden = true; b.setAttribute('aria-expanded', false); float = opener = null;
      if (!side.matches(':hover')) app.classList.remove('over');
      if (back) b.focus({ preventScroll: true });
    };
    var unfold = function (b) {
      shut(); opener = b; float = document.getElementById(b.dataset.open); b.setAttribute('aria-expanded', true);
      float.style.cssText = ''; float.hidden = false;
      var w = inner.getBoundingClientRect(), r = b.getBoundingClientRect(), below = w.bottom - r.bottom - 16, above = r.top - w.top - 16;
      if (float.getAttribute('role') === 'listbox') float.style.minWidth = r.width + 'px';
      var high = float.offsetHeight, up = high > below && above > below, right = (float.getAttribute('role') === 'listbox') !== (document.dir === 'rtl');
      var x = right ? r.right - w.left - float.offsetWidth : r.left - w.left;
      float.style.left = Math.max(10, Math.min(x, w.width - float.offsetWidth - 10)) + 'px';
      float.style[up ? 'bottom' : 'top'] = (up ? w.bottom - r.top : r.bottom - w.top) + 6 + 'px';
      float.style.maxHeight = (up ? above : below) + 'px'; float.style.transformOrigin = (right ? 'right ' : 'left ') + (up ? 'bottom' : 'top');
      ($('input', float) || float).focus({ preventScroll: true });
    };
    document.addEventListener('pointerdown', function (e) { if (float && !float.contains(e.target) && !opener.contains(e.target)) shut(); });
    addEventListener('resize', function () { shut(); });
    app.addEventListener('scroll', function (e) { if (float && e.target !== float) shut(); }, true);
    app.addEventListener('pointermove', function (e) {   // one line is marked at a time, by the pointer or the arrow keys
      var x = float && e.pointerType === 'mouse' && e.target.closest('[role=option]');
      if (x && x !== document.activeElement) x.focus({ preventScroll: true });
    });
    app.addEventListener('keydown', function (e) {
      if (!ask.hidden) { if (e.key === 'Escape') { e.preventDefault(); warn(false); } return; }
      if (!float) return;
      if (e.key === 'Escape' || e.key === 'Enter' && e.target.type === 'text') { e.preventDefault(); shut(true); return; }
      if (e.key === 'Tab') { shut(true); return; }
      var x = choices(); if (!x.length) return;
      var i = x.indexOf(document.activeElement), at = i < 0 ? x.findIndex(function (y) { return y.getAttribute('aria-selected') === 'true'; }) : i;
      var to = { ArrowDown: Math.min(at + 1, x.length - 1), ArrowUp: at < 0 ? x.length - 1 : Math.max(at - 1, 0), Home: 0, End: x.length - 1 }[e.key];
      if (to === undefined && e.key.length === 1 && e.key !== ' ' && !e.metaKey && !e.ctrlKey) {   // a letter goes to the next name that starts with it
        for (var n = 1; n <= x.length && to === undefined; n++) { var j = (Math.max(i, -1) + n) % x.length; if (x[j].textContent.trim().toLowerCase().indexOf(e.key.toLowerCase()) === 0) to = j; }
      }
      if (to === undefined) return;
      e.preventDefault(); x[to].focus();
    });
    var unnamed = $('.car', app).textContent, ask = $('.ask', app), warn = function (on) {
      ask.hidden = !on; all('.sidebar, .page', app).forEach(function (x) { x.inert = on; });
      (on ? $('[data-do=keep]', ask) : $('[data-do=clear]', app)).focus({ preventScroll: true });
    };
    // The names of the cars, and which one is shown. The demo's readings and codes stay the same.
    var names = [''], shownCar = 0, garage = $('.garage', app), nameBox = $('.name input', app), park = function () {
      garage.hidden = names.length < 2; garage.textContent = '';
      names.forEach(function (n, i) {
        var b = document.createElement('button'); b.type = 'button'; b.dataset.car = i; b.setAttribute('aria-pressed', i === shownCar); b.textContent = n || unnamed; garage.appendChild(b);
      });
    }, switchTo = function (i) { shownCar = i; nameBox.value = names[i]; nameBox.dispatchEvent(new Event('input')); park(); };
    nameBox.addEventListener('input', function () {
      var n = this.value.trim() || unnamed;
      names[shownCar] = this.value.trim(); if (names.length > 1) $('[data-car="' + shownCar + '"]', garage).textContent = n;
      $('.car span', app).textContent = $('.p-history h3', app).textContent = $('.p-changes h3', app).textContent = n; $('.car', app).dataset.first = Array.from(n)[0];
    });
    var title = $('.p-codes h3', app), checking, recording, rec = $('.rec', app), label = function (b, on) { b.textContent = b.dataset[on ? 'on' : 'off']; };
    var found = function (state) { app.classList.toggle('busy', state === 'wait'); app.classList.toggle('cleared', state === 'none'); title.textContent = title.dataset[state]; };
    var record = function (on) {
      clearInterval(recording); recording = 0; rec.hidden = !on; label($('[data-do=record]', app), on); $('[data-do=choose]', app).disabled = on; if (on) choose(false);   // the file has fixed columns
      if (!on) return;
      var from = Date.now(), tick = function () { var n = Math.floor((Date.now() - from) / 1000); rec.textContent = Math.floor(n / 60) + ':' + ('0' + n % 60).slice(-2); };
      tick(); recording = setInterval(tick, 500);
    };
    // The sidebar shrinks to a strip of icons. The strip opens over the page under a mouse, as in the app.
    var side = $('.sidebar', app), folded, away = true;
    side.addEventListener('pointerover', function (e) {
      if (folded && away && e.pointerType === 'mouse' && !e.target.closest('.fold, .dots') && e.target !== side) app.classList.add('over');
    });
    side.addEventListener('pointerleave', function () { away = true; if (!float || !side.contains(opener)) app.classList.remove('over'); });
    var act = {
      fold: function (b) {
        folded = !folded; away = !folded || !side.matches(':hover');   // after a click on Hide the pointer must leave first
        app.classList.remove('over'); app.classList.toggle('slim', folded); b.setAttribute('aria-label', b.dataset[folded ? 'on' : 'off']);
      },
      check: function () { clearTimeout(checking); found('wait'); checking = setTimeout(function () { found('found'); }, 1300); },
      clear: function () { warn(true); },
      keep: function () { warn(false); },
      erase: function () { warn(false); found('none'); $('[data-do=check]', app).focus({ preventScroll: true }); },
      add: function () { names.push(''); shownCar = names.length - 1; park(); switchTo(shownCar); nameBox.focus({ preventScroll: true }); },
      choose: function () { choose(!app.classList.contains('choosing')); },
      record: function () { record(!recording); },
      stop: function (b) { stopped = !stopped; app.classList.toggle('stopped', stopped); label(b, stopped); $('[data-do=record]', app).hidden = stopped; if (stopped) record(false); }
    };
    app.addEventListener('click', function (e) {
      var b = e.target.closest('button, .float a');
      if (!b) return;
      if (b.dataset.open) { if (opener === b) shut(); else unfold(b); }
      else if (b.getAttribute('role') === 'option') {
        if (b.tagName === 'A') { if (b.getAttribute('aria-selected') === 'true') e.preventDefault(); shut(true); return; }   // a language opens its page
        choices().forEach(function (x) { x.setAttribute('aria-selected', x === b); });
        $('bdi', opener).textContent = b.textContent; shut(true);
      }
      else if (b.tagName === 'A') shut();
      else if (b.dataset.page) visit(b.dataset.page);
      else if (b.dataset.go) visit(b.dataset.go, true);
      else if (b.dataset.car) switchTo(+b.dataset.car);
      else if (b.dataset.do) act[b.dataset.do](b);
      else if (b.dataset.pick) put(byKey(b.dataset.pick), byKey(b.dataset.pick).hidden);
      else if (b.hasAttribute('aria-expanded')) all('.topic', b.closest('.topic').parentNode).forEach(function (x) {   // one open at a time in its own list
        var on = x.contains(b) && (!x.classList.contains('open') || !!x.closest('.picks'));   // How to use always shows one
        x.classList.toggle('open', on); $('button', x).setAttribute('aria-expanded', on);
        if (on && x.closest('.picks')) x.parentNode.scrollTop = 0;   // on a phone the steps are above the pictures
      });
    });
    // A click outside the list closes it. The end of a drag is not a click.
    app.addEventListener('click', function (e) { if (!dropped && !picker.contains(e.target) && !e.target.closest('[data-do=choose]')) choose(false); });
    choose(innerWidth > 700);
    if (location.hash === '#demo') visit('settings');   // came here from the window's own language list
    var last = 0, frame = function (now) {
      var dt = Math.min(.05, (now - last) / 1000); last = now;
      if ((seen.app || seen.engine) && (!still.matches || held)) { drive(dt); show(now); }
      requestAnimationFrame(frame);
    };
    seen.engine = true; show(1e9); spoke = 0; seen.engine = false;
    requestAnimationFrame(frame);
    if (window.IntersectionObserver) {
      new IntersectionObserver(function (e) { seen.app = e[0].isIntersecting; }).observe(app);
      new IntersectionObserver(function (e) { seen.engine = e[0].isIntersecting; }).observe($('.drive'));
    } else seen.engine = true;
    var hold = $('#hold'), pedal = function (on) { held = on; hold.classList.toggle('down', on); };
    hold.addEventListener('pointerdown', function (e) { if (e.button) return; hold.setPointerCapture(e.pointerId); pedal(true); });
    ['pointerup', 'pointercancel', 'lostpointercapture', 'blur'].forEach(function (n) { hold.addEventListener(n, function () { pedal(false); }); });
    hold.addEventListener('contextmenu', function (e) { e.preventDefault(); });
    hold.addEventListener('keydown', function (e) { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); pedal(true); } });
    hold.addEventListener('keyup', function () { pedal(false); });
  }

  // The last port: its pins light up near the cursor, and once in a row when it comes into view.
  var far = $('.far');
  if (far) {
    var pins = all('rect', far), end = $('.end');
    end.addEventListener('pointermove', function (e) {
      if (e.pointerType !== 'mouse') return;
      pins.forEach(function (p) { var r = p.getBoundingClientRect(); p.classList.toggle('near', Math.hypot(r.left + r.width / 2 - e.clientX, r.top + r.height / 2 - e.clientY) < 150); });
    });
    end.addEventListener('pointerleave', function () { pins.forEach(function (p) { p.classList.remove('near'); }); });
    if (window.IntersectionObserver && !still.matches) new IntersectionObserver(function (e, o) {
      if (!e[0].isIntersecting) return;
      o.disconnect();
      pins.forEach(function (p, i) { setTimeout(function () { p.classList.add('near'); setTimeout(function () { p.classList.remove('near'); }, 260); }, 250 + (i % 8) * 80 + (i > 7 ? 120 : 0)); });
    }, { threshold: .5 }).observe(end);
  }

  // The top starts unplugged and plugs itself in. After that the port is a switch, and its pins say what they do.
  var plug = $('#plug'), top = $('.top');
  if (plug) {
    var note = $('.wire p'), say = note.dataset.say.split('|');
    var set = function (on) {
      top.classList.toggle('off', !on); plug.setAttribute('aria-pressed', on);
      note.textContent = say[on ? 0 : 1]; plug.setAttribute('aria-label', note.textContent);
    };
    var first;
    if (!still.matches) { set(false); first = setTimeout(function () { set(true); }, 1150); }
    plug.addEventListener('click', function () { clearTimeout(first); set(top.classList.contains('off')); });
    note.addEventListener('click', function () { plug.click(); });
    $('.app').addEventListener('click', function () { if (top.classList.contains('off')) plug.click(); });
    all('[data-pin]', plug).forEach(function (g) { g.addEventListener('pointerenter', function (e) { if (e.pointerType === 'mouse') note.textContent = say[2 + +g.dataset.pin]; }); });
    plug.addEventListener('pointerover', function (e) { if (!e.target.closest('[data-pin]')) note.textContent = say[top.classList.contains('off') ? 1 : 0]; });
    plug.addEventListener('pointerleave', function () { note.textContent = say[top.classList.contains('off') ? 1 : 0]; });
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
