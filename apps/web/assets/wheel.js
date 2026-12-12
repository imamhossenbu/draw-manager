// Try-it wheel: the same look and spin as the app's draw wheel (5.2 s, long slow stop,
// winner raised with a gold glow). Demo names only; in the app the server picks the winner.
(function () {
  var canvas = document.getElementById('wheel');
  var button = document.getElementById('spin');
  var result = document.getElementById('spin-result');
  var pointer = document.getElementById('wheel-pointer');
  if (!canvas || !canvas.getContext) return;

  var names = ['রহিম', 'করিম', 'সালমা', 'জামাল', 'নাসরিন', 'হাসান', 'ফাতেমা', 'রাকিব', 'মিনা', 'সুমন'];
  // fill, ink: the app's festive colours, each pair at least 4.5:1.
  var colours = [
    ['#0B7A71', '#FFFFFF'], ['#F2A541', '#2B1A00'], ['#3D5A98', '#FFFFFF'], ['#E86A5C', '#2A0B07'],
    ['#8E5CC2', '#FFFFFF'], ['#F6C453', '#2B1A00'], ['#C2185B', '#FFFFFF'], ['#7FD1C7', '#0A2422']
  ];
  function colourOf(i, n) {
    var len = colours.length;
    return colours[(n > 1 && i === n - 1 && i % len === 0) ? 1 : i % len];
  }

  var TAU = Math.PI * 2;
  var n = names.length;
  var sweep = TAU / n;
  var SPIN_MS = 5200;
  var reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  var rotation = 0;
  var winner = -1;
  var emphasis = 0;
  var spinning = false;
  var size = 0;
  var ctx = canvas.getContext('2d');

  // cubic-bezier(0.12, 0.8, 0.2, 1), the app's spin curve.
  function bezier(t) {
    var x1 = 0.12, y1 = 0.8, x2 = 0.2, y2 = 1;
    function cx(u) { return 3 * x1 * u * (1 - u) * (1 - u) + 3 * x2 * u * u * (1 - u) + u * u * u; }
    function cy(u) { return 3 * y1 * u * (1 - u) * (1 - u) + 3 * y2 * u * u * (1 - u) + u * u * u; }
    var lo = 0, hi = 1, u = t;
    for (var k = 0; k < 30; k++) { u = (lo + hi) / 2; if (cx(u) < t) lo = u; else hi = u; }
    return cy(u);
  }

  function resize() {
    var css = canvas.clientWidth || 320;
    var dpr = window.devicePixelRatio || 1;
    canvas.width = Math.round(css * dpr);
    canvas.height = Math.round(css * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    size = css;
    draw();
  }

  function draw() {
    var c = size / 2;
    var rim = size * 0.035;
    var outer = c - 12 - rim;
    var inner = outer * 0.42;
    ctx.clearRect(0, 0, size, size);

    // Rim with lights that turn with the wheel.
    ctx.fillStyle = '#0A2422';
    ctx.beginPath(); ctx.arc(c, c, outer + rim, 0, TAU); ctx.fill();
    for (var k = 0; k < 24; k++) {
      var a = rotation + k * TAU / 24 - Math.PI / 2;
      ctx.fillStyle = k % 2 ? '#FFFFFF' : '#FFE8A3';
      ctx.beginPath(); ctx.arc(c + Math.cos(a) * (outer + rim / 2), c + Math.sin(a) * (outer + rim / 2), Math.max(1.6, rim * 0.22), 0, TAU); ctx.fill();
    }

    for (var i = 0; i < n; i++) if (i !== winner) slice(i, 0, c, outer, inner);
    if (winner >= 0) slice(winner, emphasis, c, outer, inner);

    // Hub: white with a gold ring.
    ctx.fillStyle = '#FFFFFF';
    ctx.beginPath(); ctx.arc(c, c, inner, 0, TAU); ctx.fill();
    ctx.strokeStyle = '#F6C453'; ctx.lineWidth = 3;
    ctx.beginPath(); ctx.arc(c, c, inner, 0, TAU); ctx.stroke();
  }

  function slice(i, e, c, outer, inner) {
    var start = rotation + i * sweep - Math.PI / 2;
    var mid = start + sweep / 2;
    var ox = c + Math.cos(mid) * 8 * e, oy = c + Math.sin(mid) * 8 * e;
    var r = outer + 4 * e;
    var col = colourOf(i, n);

    ctx.beginPath();
    ctx.arc(ox, oy, r, start, start + sweep);
    ctx.arc(ox, oy, inner, start + sweep, start, true);
    ctx.closePath();
    if (e > 0) {
      ctx.save();
      ctx.shadowColor = 'rgba(246,196,83,' + (0.85 * Math.min(e, 1)) + ')';
      ctx.shadowBlur = 22 * Math.min(e, 1);
      ctx.fillStyle = col[0]; ctx.fill();
      ctx.restore();
    } else {
      ctx.fillStyle = col[0]; ctx.fill();
    }
    ctx.strokeStyle = '#FFFFFF'; ctx.lineWidth = 2.5; ctx.lineJoin = 'round'; ctx.stroke();

    // Label across the ring, reading outward; flipped on the left half so it is never upside down.
    var ring = r - inner;
    var at = inner + ring / 2;
    ctx.save();
    ctx.translate(ox + Math.cos(mid) * at, oy + Math.sin(mid) * at);
    var ang = mid;
    if (Math.cos(ang) < 0) ang += Math.PI;
    ctx.rotate(ang);
    ctx.fillStyle = col[1];
    ctx.font = '700 ' + Math.round(size * 0.045) + "px 'Anek Bangla', system-ui, sans-serif";
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(names[i], 0, 1, ring * 0.82);
    ctx.restore();
  }

  function kick() {
    if (!pointer || reduced) return;
    pointer.classList.remove('kick'); void pointer.offsetWidth; pointer.classList.add('kick');
  }

  function raise() {
    var t0 = performance.now();
    function step(now) {
      var t = Math.min(1, (now - t0) / 600);
      emphasis = 1 - Math.pow(1 - t, 3) * Math.cos(t * 4); // small overshoot, like the app's emphasis curve
      draw();
      if (t < 1) requestAnimationFrame(step); else { emphasis = 1; draw(); }
    }
    if (reduced) { emphasis = 1; draw(); } else requestAnimationFrame(step);
  }

  function finish(i) {
    spinning = false;
    winner = i;
    raise();
    result.innerHTML = 'বিজয়ী: <strong>' + names[i] + '</strong> 🎉';
    result.classList.add('show');
    button.disabled = false;
    button.querySelector('span').textContent = 'আবার ঘোরান';
  }

  function spin() {
    if (spinning) return;
    spinning = true;
    button.disabled = true;
    result.classList.remove('show');
    result.textContent = 'ঘুরছে…';
    winner = -1; emphasis = 0;

    var pick = Math.floor(Math.random() * n);
    var jitter = (Math.random() - 0.5) * 0.6 * sweep;
    var from = rotation % TAU;
    // Same pose as the app's target: winner's middle under the top pointer, six turns ahead.
    var to = TAU * 6 - (pick + 0.5) * sweep + jitter;
    if (reduced) { rotation = to; draw(); finish(pick); return; }

    var t0 = performance.now();
    var lastEdge = Math.floor(from / sweep);
    function frame(now) {
      var t = Math.min(1, (now - t0) / SPIN_MS);
      rotation = from + (to - from) * bezier(t);
      var edge = Math.floor(rotation / sweep);
      if (edge !== lastEdge) { lastEdge = edge; kick(); }
      draw();
      if (t < 1) requestAnimationFrame(frame); else { rotation = to; finish(pick); }
    }
    rotation = from;
    requestAnimationFrame(frame);
  }

  button.addEventListener('click', spin);
  window.addEventListener('resize', resize);
  resize();
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(draw);
})();
