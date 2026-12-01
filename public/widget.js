/*! Sonar "Will this graduate?" widget. Usage:
 *   <div data-sonar-graduation="<DBC pool address>"></div>
 *   <script async src="https://sonar-markets.vercel.app/widget.js"></script>
 * Optional: data-sonar-market="<binding>" to pin one market, data-width="320". */
(function () {
  var s = document.currentScript, site = 'https://sonar-markets.vercel.app';
  try { if (s && s.src) site = new URL(s.src).origin; } catch (e) {}
  var ok = function (v) { return /^[1-9A-HJ-NP-Za-km-z]{32,44}$/.test(v || ''); };
  function mount() {
    var els = document.querySelectorAll('[data-sonar-graduation],[data-sonar-market]');
    for (var i = 0; i < els.length; i++) {
      var el = els[i];
      if (el.getAttribute('data-sonar-mounted')) continue;
      var pool = el.getAttribute('data-sonar-graduation'), market = el.getAttribute('data-sonar-market');
      var q = ok(market) ? 'market=' + market : ok(pool) ? 'pool=' + pool : '';
      var f = document.createElement('iframe');
      f.src = site + '/embed/graduation' + (q ? '?' + q : '');
      f.title = 'Will this launch graduate? (Sonar prediction market)';
      f.loading = 'lazy';
      f.style.cssText = 'border:0;width:' + (parseInt(el.getAttribute('data-width'), 10) || 388) + 'px;max-width:100%;height:246px;background:transparent;color-scheme:dark';
      el.setAttribute('data-sonar-mounted', '1');
      el.appendChild(f);
    }
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', mount); else mount();
})();
