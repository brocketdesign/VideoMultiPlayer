import Foundation

/// The single-page web player served by `LocalVideoServer`.
///
/// Self-contained (no external assets) so it works without internet access:
/// responsive dark UI, 1–4 simultaneous videos in a grid (multi-select in the
/// library launches several at once), a player overlay shown on tap
/// (tap = play/pause, double-tap = full screen, slide = scrub), a shuffle/sequential
/// order toggle, a full-screen snap-scrolling feed that wraps around the
/// library endlessly when exactly one video is shown, a library drawer with
/// search and per-slot video picking, a loop / auto-advance toggle, and
/// controls that fade out during playback behind a floating show-controls
/// button.
public enum WebPage {
    public static let html = ##"""
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">
<meta name="theme-color" content="#0e1014">
<title>Video Multi-Player</title>
<style>
:root{--bg:#0e1014;--panel:#161a22;--panel2:#1d2330;--accent:#4da3ff;--text:#e9ecf2;--muted:#8b93a3;--border:#262d3b;--header-h:63px;--footer-h:0px}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{margin:0;padding:0;height:100%}
body{background:var(--bg);color:var(--text);font:14px/1.4 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;height:100vh;height:100dvh;display:flex;flex-direction:column;overflow:hidden;padding-top:calc(var(--header-h) + env(safe-area-inset-top));padding-bottom:calc(var(--footer-h) + env(safe-area-inset-bottom));transition:padding-top .35s ease,padding-bottom .35s ease}
button{font:inherit;color:inherit;background:none;border:none;cursor:pointer;touch-action:manipulation}

/* Header / footer float above the player so they can fade away entirely. */
header{position:fixed;top:0;left:0;right:0;z-index:10;display:flex;align-items:center;gap:4px;padding:6px 8px;padding-top:calc(6px + env(safe-area-inset-top));background:var(--panel);border-bottom:1px solid var(--border);transition:transform .35s ease,opacity .3s ease}
footer{display:none!important;position:fixed;bottom:0;left:0;right:0;z-index:10;display:flex;align-items:center;justify-content:center;gap:14px;padding:8px 12px;padding-bottom:calc(8px + env(safe-area-inset-bottom));background:var(--panel);border-top:1px solid var(--border);transition:transform .35s ease,opacity .3s ease}
.icon-btn{width:46px;height:46px;border-radius:10px;display:flex;align-items:center;justify-content:center;font-size:22px;flex:none}
.icon-btn svg{width:24px;height:24px;stroke:currentColor;fill:none;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.icon-btn:active{background:var(--panel2)}
.icon-btn.on{color:var(--accent)}
#title{flex:1;min-width:0;font-weight:600;font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
header .icon-btn{width:56px;height:56px;background:var(--panel2);border-radius:12px}
header .icon-btn svg{width:32px;height:32px;stroke-width:2.2}
header .icon-btn.on{background:var(--accent);color:#fff}
#menuBtn{font-size:26px}
#modeBtn svg{display:none}
#modeBtn.loop .m-loop,#modeBtn.order .m-order,#modeBtn.shuffle .m-shuffle{display:block}
#gridBtn{width:auto;min-width:70px;padding:0 10px;gap:6px;font-weight:700;font-size:18px}
#gridBtn:disabled{opacity:.35}

main{flex:1;min-height:0;display:grid;gap:6px;padding:6px}
.cell{position:relative;background:#000;border-radius:10px;overflow:hidden;min-height:0;min-width:0;display:flex;flex-direction:column}
.cell video,.feed-item video{flex:1;min-height:0;width:100%;object-fit:contain;display:block;background:#000}
/* Player overlay: drawn on the video, shown only after a tap. */
.cell,.feed-item{touch-action:pan-y;user-select:none;-webkit-user-select:none}
.ov{position:absolute;inset:0;pointer-events:none}
.ov .ctl{opacity:0;transition:opacity .25s ease}
.ov.show .ctl{opacity:1;pointer-events:auto}
.ov button{position:absolute;width:56px;height:56px;display:flex;align-items:center;justify-content:center;color:#fff;filter:drop-shadow(0 1px 3px rgba(0,0,0,.8))}
.ov svg{width:34px;height:34px;stroke:currentColor;fill:none;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.ov .prev{top:6px;left:6px}
.ov .next{top:6px;right:6px}
.ov .lock{top:6px;left:50%;margin-left:-28px}
.ov .lock svg{width:28px;height:28px}
.ov .lock .ic-closed{display:none}
.ov .lock.on{color:var(--accent)}
.ov .lock.on .ic-closed{display:block}
.ov .lock.on .ic-open{display:none}
.ov .pp{top:50%;left:50%;margin:-36px 0 0 -36px;width:72px;height:72px}
.ov .pp svg{width:56px;height:56px;fill:currentColor;stroke:none}
.ov .pp .ic-play{display:none}
.ov .pp.paused .ic-play{display:block}
.ov .pp.paused .ic-pause{display:none}
.ov .t{position:absolute;left:10px;bottom:16px;font-size:13px;font-weight:600;color:#fff;text-shadow:0 1px 3px #000;font-variant-numeric:tabular-nums}
/* Progress line: always there, thin; tap or drag it to seek. */
.ov .line{position:absolute;left:0;right:0;bottom:0;height:26px;pointer-events:auto;touch-action:none}
.ov .line i{position:absolute;left:0;right:0;bottom:0;height:3px;background:rgba(255,255,255,.28);transition:height .15s}
.ov .line b{position:absolute;left:0;bottom:0;height:3px;width:0;background:#fff;transition:height .15s}
.ov.show .line i,.ov.show .line b{height:5px}
.c4 .ov button,.c3l .ov button{width:46px;height:46px}
.c4 .ov svg,.c3l .ov svg{width:28px;height:28px}
.c4 .ov .lock{margin-left:-23px}
.c4 .ov .pp,.c3l .ov .pp{margin:-28px 0 0 -28px;width:56px;height:56px}
.c4 .ov .pp svg,.c3l .ov .pp svg{width:44px;height:44px}
.empty{display:flex;align-items:center;justify-content:center;color:var(--muted);font-size:12px;border:1.5px dashed var(--border);border-radius:10px}
.allEmpty{grid-column:1/-1;display:flex;align-items:center;justify-content:center;text-align:center;color:var(--muted);font-size:13px;border:1.5px dashed var(--border);border-radius:10px;padding:20px}
.c1{grid-template:1fr/1fr}
.c2p{grid-template:1fr 1fr/1fr}
.c2l{grid-template:1fr/repeat(2,1fr)}
.c3p{grid-template:repeat(3,1fr)/1fr}
.c3l{grid-template:repeat(2,1fr)/repeat(2,1fr)}
.c4{grid-template:repeat(2,1fr)/repeat(2,1fr)}

.nav-btn{min-width:96px;height:48px;font-size:16px;border-radius:9px;background:var(--panel2);font-weight:600;display:flex;align-items:center;justify-content:center}
.nav-btn:disabled{opacity:.35}
#pageInfo{text-align:center;font-size:11px;color:var(--muted);min-width:110px}
#pageInfo b{color:var(--text);font-size:14px;display:block}

/* Single-video mode: full-bleed vertical feed, paging footer retired. */
body.single{padding-top:0;padding-bottom:0}
body.single header{background:linear-gradient(rgba(14,16,20,.92),rgba(14,16,20,.55));backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px);border-bottom-color:transparent}
body.single footer{display:none}
body.single main{display:block;padding:0;gap:0}
#feed{height:100%;overflow-y:auto;scroll-snap-type:y mandatory;-webkit-overflow-scrolling:touch;scrollbar-width:none}
#feed::-webkit-scrollbar{display:none}
.feed-item{position:relative;height:100%;scroll-snap-align:start;scroll-snap-stop:always;background:#000;display:flex;flex-direction:column}
.feed-item .ov .line{bottom:env(safe-area-inset-bottom)}
.feed-item .ov .t{bottom:calc(16px + env(safe-area-inset-bottom))}
.feed-item .ov .ctl:not(.pp){top:calc(env(safe-area-inset-top) + var(--header-h) + 6px)}
body.zen .feed-item .ov .ctl:not(.pp){top:calc(env(safe-area-inset-top) + 6px)}
.feed-item .ov .t{top:auto!important}

/* Immersive playback: chrome fades once a video starts. */
body.zen{padding-top:0;padding-bottom:0}
body.zen header{transform:translateY(-105%);opacity:0;pointer-events:none}
body.zen footer{transform:translateY(105%);opacity:0;pointer-events:none}
#revealBtn{position:fixed;z-index:15;right:10px;top:calc(env(safe-area-inset-top) + var(--header-h) + 10px);width:46px;height:46px;border-radius:50%;background:rgba(10,12,16,.55);border:1px solid rgba(255,255,255,.22);backdrop-filter:blur(8px);-webkit-backdrop-filter:blur(8px);display:flex;align-items:center;justify-content:center;transition:top .35s ease}
#revealBtn:active{transform:scale(.93)}
#revealBtn svg{width:20px;height:20px;stroke:var(--text);fill:none;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;opacity:.92}
#revealBtn .ic-menu{display:none}
body.zen #revealBtn{top:calc(env(safe-area-inset-top) + 10px)}
body.zen #revealBtn .ic-max{display:none}
body.zen #revealBtn .ic-menu{display:block}

#toast{position:fixed;left:50%;transform:translate(-50%,8px);bottom:calc(env(safe-area-inset-bottom) + var(--footer-h) + 12px);background:rgba(10,12,16,.85);border:1px solid var(--border);color:var(--text);padding:8px 14px;border-radius:10px;font-size:12px;z-index:40;opacity:0;transition:opacity .3s ease,transform .3s ease;pointer-events:none}
#toast.show{opacity:1;transform:translate(-50%,0)}
body.single #toast,body.zen #toast{bottom:calc(env(safe-area-inset-bottom) + 24px)}

#backdrop{position:fixed;inset:0;background:rgba(0,0,0,.55);z-index:19;opacity:0;pointer-events:none;transition:opacity .25s}
#backdrop.show{opacity:1;pointer-events:auto}
#drawer{position:fixed;top:0;bottom:0;left:0;width:min(84vw,340px);background:var(--panel);border-right:1px solid var(--border);z-index:20;display:flex;flex-direction:column;transform:translateX(-105%);transition:transform .25s;padding-top:env(safe-area-inset-top)}
#drawer.open{transform:none}
.drawer-head{display:flex;align-items:center;gap:4px;padding:8px 10px;border-bottom:1px solid var(--border)}
.drawer-head h1{font-size:15px;margin:0;flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-weight:600}
#search{margin:10px 12px;padding:9px 12px;border-radius:9px;border:1px solid var(--border);background:var(--panel2);color:var(--text);outline:none;font:inherit;-webkit-appearance:none;appearance:none}
#list{flex:1;overflow-y:auto;-webkit-overflow-scrolling:touch}
.item{display:flex;align-items:center;gap:10px;padding:11px 14px;border-bottom:1px solid rgba(255,255,255,.04);cursor:pointer}
.item:active{background:var(--panel2)}
.item .idx{flex:none;width:26px;height:26px;border-radius:6px;background:var(--panel2);color:var(--muted);font-size:11px;font-weight:600;display:flex;align-items:center;justify-content:center}
.item .nm{flex:1;min-width:0;font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.item .nm small{display:block;color:var(--muted);font-size:10px;text-transform:uppercase;margin-top:1px}
.item.dim .nm{opacity:.45}
#selectBtn{width:auto;padding:0 10px;font-size:13px;font-weight:600}
#selectBtn.on{color:var(--accent)}
.item.sel .idx{background:var(--accent);color:#fff}
#multiBar{display:none;padding:10px 12px;padding-bottom:calc(10px + env(safe-area-inset-bottom));border-top:1px solid var(--border)}
#multiBar.show{display:block}
#multiPlay{width:100%;height:46px;border-radius:10px;background:var(--accent);color:#fff;font-weight:700;font-size:15px}
#playAllBtn{width:48px;height:48px;border-radius:50%;background:var(--accent);color:#fff;display:flex;align-items:center;justify-content:center}
#playAllBtn svg{width:20px;height:20px;fill:currentColor}
#drawerMsg{padding:18px 14px;color:var(--muted);font-size:13px;text-align:center}
</style>
</head>
<body>
<header>
  <button class="icon-btn" id="menuBtn" aria-label="Library">&#9776;</button>
  <div id="title">Video Multi-Player</div>
  <button class="icon-btn" id="modeBtn" aria-label="Play mode">
    <svg class="m-loop" viewBox="0 0 24 24"><path d="m17 2 4 4-4 4"/><path d="M3 11v-1a4 4 0 0 1 4-4h14"/><path d="m7 22-4-4 4-4"/><path d="M21 13v1a4 4 0 0 1-4 4H3"/></svg>
    <svg class="m-order" viewBox="0 0 24 24"><path d="M5 12h14"/><path d="m13 6 6 6-6 6"/></svg>
    <svg class="m-shuffle" viewBox="0 0 24 24"><path d="M2 18h1.4c1.3 0 2.5-.6 3.3-1.7l6.1-8.6c.8-1.1 2-1.7 3.3-1.7H22"/><path d="m18 2 4 4-4 4"/><path d="M2 6h1.9c1.5 0 2.9.9 3.6 2.2"/><path d="M22 18h-5.9c-1.3 0-2.6-.7-3.3-1.8l-.5-.8"/><path d="m18 14 4 4-4 4"/></svg>
  </button>
  <button class="icon-btn" id="gridBtn" aria-label="Videos on screen">
    <svg viewBox="0 0 24 24"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/></svg>
    <span id="gridCount">2</span>
  </button>
</header>
<main id="grid"></main>
<footer>
  <button class="nav-btn" id="prevBtn">&lsaquo; Prev</button>
  <div id="pageInfo"><b id="pageNo">&mdash;</b><span id="countInfo"></span></div>
  <button id="playAllBtn" aria-label="Play or pause all"><svg viewBox="0 0 24 24"><path d="M7 4v16l13-8z"/></svg></button>
  <button class="nav-btn" id="nextBtn">Next &rsaquo;</button>
</footer>
<button id="revealBtn" aria-label="Show controls">
  <svg class="ic-menu" viewBox="0 0 24 24"><path d="M4 6h16M4 12h16M4 18h16"/></svg>
  <svg class="ic-max" viewBox="0 0 24 24"><path d="M8 3H5a2 2 0 0 0-2 2v3"/><path d="M21 8V5a2 2 0 0 0-2-2h-3"/><path d="M3 16v3a2 2 0 0 0 2 2h3"/><path d="M16 21h3a2 2 0 0 0 2-2v-3"/></svg>
</button>
<div id="backdrop"></div>
<div id="drawer">
  <div class="drawer-head">
    <h1 id="drawerTitle">Library</h1>
    <button class="icon-btn" id="selectBtn" aria-label="Select several videos">Select</button>
    <button class="icon-btn" id="refreshBtn" aria-label="Refresh">&#8635;</button>
    <button class="icon-btn" id="closeBtn" aria-label="Close">&#10005;</button>
  </div>
  <input id="search" type="search" placeholder="Search videos&hellip;" autocomplete="off">
  <div id="list"></div>
  <div id="multiBar"><button id="multiPlay">Play together</button></div>
</div>
<script>
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var grid = $('grid');
  // Formats most mobile browsers cannot play natively; shown dimmed.
  var WEAK = { avi: 1, mkv: 1, wmv: 1, flv: 1, asf: 1, rm: 1, rmvb: 1, vob: 1, ts: 1, mts: 1, mpg: 1, mpeg: 1 };

  var lib = { folder: '', videos: [] };
  var originalVideos = [];            // order exactly as the Mac serves it
  var randomMode = localStorage.getItem('vmpRandom') === '1';
  var count = parseInt(localStorage.getItem('vmpCount') || '2', 10);
  if (!(count >= 1 && count <= 4)) count = 2;
  var loopMode = localStorage.getItem('vmpLoop') === '1';   // off unless chosen
  var page = 0;                       // grid: page number; single mode: current video index
  var laneIndex = [];
  // Per-card locks: a locked card keeps its video when paging (and when it
  // ends); unlocked cards move on with Prev / Next.
  var locked = [false, false, false, false];
  // Single mode has no lock buttons; remember whether the video shown there
  // was locked, so it is locked again when going back to a grid.
  var feedKeepsLock = false;

  // Feed (single-video mode) state.
  var FEED_WINDOW = 5;                // rendered items; modulo wrap makes it infinite
  var feedWindow = 0;
  var feedIO = null;
  var feedState = null;               // {start: absolute index of first item, active: absolute index}
  // Autoplay of a fresh element is often only allowed muted; if the user
  // unmutes any player we try sound first for the ones that follow.
  var soundWanted = true;

  function totalPages() { return Math.max(1, Math.ceil(lib.videos.length / count)); }
  function isPortrait() { return window.innerHeight >= window.innerWidth; }
  function layoutClass() {
    if (count === 1) return 'c1';
    if (count === 4) return 'c4';
    if (count === 2) return isPortrait() ? 'c2p' : 'c2l';
    return isPortrait() ? 'c3p' : 'c3l';
  }
  function streamSrc(item) { return '/stream/' + encodeURIComponent(item.id); }

  function shuffled(arr) {
    for (var i = arr.length - 1; i > 0; i--) {
      var j = Math.floor(Math.random() * (i + 1));
      var t = arr[i]; arr[i] = arr[j]; arr[j] = t;
    }
    return arr;
  }
  function applyOrder() {
    lib.videos = randomMode ? shuffled(originalVideos.slice()) : originalVideos.slice();
  }

  function hideChrome() { document.body.classList.add('zen'); }

  function toast(msg) {
    var old = document.getElementById('toast');
    if (old) old.remove();
    var t = document.createElement('div');
    t.id = 'toast';
    t.textContent = msg;
    document.body.appendChild(t);
    requestAnimationFrame(function () { t.classList.add('show'); });
    setTimeout(function () {
      t.classList.remove('show');
      setTimeout(function () { t.remove(); }, 350);
    }, 1400);
  }

  // MARK: - Custom player (no native controls, overlay shown on tap)

  var IC_PLAY = '<svg class="ic-play" viewBox="0 0 24 24"><path d="M7 4v16l13-8z"/></svg>';
  var IC_PAUSE = '<svg class="ic-pause" viewBox="0 0 24 24"><path d="M6 4h4v16H6zM14 4h4v16h-4z"/></svg>';
  var IC_PREV = '<svg viewBox="0 0 24 24"><path d="M19 20 9 12l10-8z"/><path d="M5 19V5"/></svg>';
  var IC_NEXT = '<svg viewBox="0 0 24 24"><path d="m5 4 10 8-10 8z"/><path d="M19 5v14"/></svg>';
  var LOCK_ICON_CLOSED = '<svg class="ic-closed" viewBox="0 0 24 24"><rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>';
  var LOCK_ICON_OPEN = '<svg class="ic-open" viewBox="0 0 24 24"><rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 9.9-1"/></svg>';

  function fmt(t) {
    if (!(t >= 0) || !isFinite(t)) return '0:00';
    t = Math.floor(t);
    var h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), sec = t % 60;
    var ss = (sec < 10 ? '0' : '') + sec;
    return h ? h + ':' + (m < 10 ? '0' : '') + m + ':' + ss : m + ':' + ss;
  }

  function btn(cls, html, label) {
    var b = document.createElement('button');
    b.className = cls;
    b.innerHTML = html;
    b.setAttribute('aria-label', label);
    b.title = label;
    return b;
  }

  // iOS may refuse to start video on its own (Low Power Mode, data saver...).
  // A refused video is remembered and started on the next touch anywhere,
  // because play() only counts as user-started inside the touch itself.
  function startPlay(v) {
    v._want = true;
    if (!soundWanted) v.muted = true;
    var p = v.play();
    if (p && p.catch) p.catch(function () {
      v.muted = true;
      var p2 = v.play();
      if (p2 && p2.catch) p2.catch(function () {
        v._blocked = true;
        v.dispatchEvent(new Event('vmpblocked'));
      });
    });
  }
  function resumeBlocked() {
    var vids = document.querySelectorAll('video');
    for (var i = 0; i < vids.length; i++) {
      var v = vids[i];
      if (v._blocked && v._want && v.paused) { v._blocked = false; v.muted = true; v.play().catch(function () {}); }
    }
  }
  document.addEventListener('pointerup', resumeBlocked, true);
  document.addEventListener('touchend', resumeBlocked, true);

  function makeVideo(item, onEnded) {
    var v = document.createElement('video');
    v.setAttribute('playsinline', '');
    v.setAttribute('preload', 'metadata');
    v.loop = loopMode;
    v.src = streamSrc(item);
    v.title = item.name;
    v.addEventListener('ended', onEnded);
    v.addEventListener('play', hideChrome);
    v.addEventListener('volumechange', function () { soundWanted = !v.muted; });
    return v;
  }

  function toggleFullscreen(box, v) {
    var d = document;
    if (d.fullscreenElement || d.webkitFullscreenElement) {
      (d.exitFullscreen || d.webkitExitFullscreen).call(d);
    } else if (box.requestFullscreen) {
      box.requestFullscreen().catch(function () { if (v.webkitEnterFullscreen) v.webkitEnterFullscreen(); });
    } else if (box.webkitRequestFullscreen) {
      box.webkitRequestFullscreen();
    } else if (v.webkitEnterFullscreen) {
      v.webkitEnterFullscreen();     // iPhone: only the video element can go full screen
    }
  }

  // Overlay on the video, hidden until touched:
  //  tap = play/pause (and show controls), double-tap = full screen,
  //  slide left/right = scrub through the video, bottom line = seek.
  // Prev / next sit in the top corners.
  function attachOverlay(box, v, onPrev, onNext, lockBtn) {
    var ov = document.createElement('div');
    ov.className = 'ov';
    var prev = btn('ctl prev', IC_PREV, 'Previous video');
    var next = btn('ctl next', IC_NEXT, 'Next video');
    var pp = btn('ctl pp', IC_PLAY + IC_PAUSE, 'Play / pause');
    var time = document.createElement('div');
    time.className = 'ctl t';
    var line = document.createElement('div');
    line.className = 'line';
    line.innerHTML = '<i></i><b></b>';
    var fill = line.querySelector('b');
    ov.appendChild(prev); ov.appendChild(next); ov.appendChild(pp); ov.appendChild(time);
    if (lockBtn) { lockBtn.className += ' ctl'; ov.appendChild(lockBtn); }
    ov.appendChild(line);
    box.appendChild(ov);

    var hideTimer = null;
    function show() {
      ov.classList.add('show');
      clearTimeout(hideTimer);
      hideTimer = setTimeout(function () { if (!v.paused) ov.classList.remove('show'); }, 2500);
    }
    function sync() {
      pp.classList.toggle('paused', v.paused);
      time.textContent = fmt(v.currentTime) + ' / ' + fmt(v.duration);
      fill.style.width = v.duration > 0 ? (v.currentTime / v.duration * 100) + '%' : '0';
    }
    ['play', 'pause', 'timeupdate', 'loadedmetadata', 'durationchange', 'seeked'].forEach(function (e) { v.addEventListener(e, sync); });
    v.addEventListener('pause', function () { ov.classList.add('show'); clearTimeout(hideTimer); });
    v.addEventListener('play', function () { if (ov.classList.contains('show')) show(); });
    function togglePlay() { if (v.paused) startPlay(v); else { v._want = false; v.pause(); } show(); }
    v.addEventListener('vmpblocked', function () { ov.classList.add('show'); clearTimeout(hideTimer); sync(); });

    var stop = function (ev) { ev.stopPropagation(); };
    [prev, next, pp].forEach(function (b) { b.addEventListener('pointerdown', stop); });
    if (lockBtn) lockBtn.addEventListener('pointerdown', stop);
    prev.addEventListener('click', function (e) { e.stopPropagation(); onPrev(); });
    next.addEventListener('click', function (e) { e.stopPropagation(); onNext(); });
    pp.addEventListener('click', function (e) { e.stopPropagation(); togglePlay(); });

    // Bottom line: tap or drag to seek.
    function seekLine(ev) {
      var r = line.getBoundingClientRect();
      var f = Math.min(1, Math.max(0, (ev.clientX - r.left) / r.width));
      if (v.duration > 0) { v.currentTime = f * v.duration; sync(); }
      show();
    }
    line.addEventListener('pointerdown', function (ev) {
      ev.stopPropagation();
      line.setPointerCapture(ev.pointerId);
      seekLine(ev);
      var move = function (e) { seekLine(e); };
      var up = function () { line.removeEventListener('pointermove', move); line.removeEventListener('pointerup', up); line.removeEventListener('pointercancel', up); };
      line.addEventListener('pointermove', move);
      line.addEventListener('pointerup', up);
      line.addEventListener('pointercancel', up);
    });

    // Video surface: tap / double-tap / horizontal scrub.
    var down = null, lastTap = 0, tapTimer = null;
    box.addEventListener('pointerdown', function (ev) {
      down = { x: ev.clientX, y: ev.clientY, t0: v.currentTime, scrub: false, id: ev.pointerId, wasPaused: v.paused };
    });
    box.addEventListener('pointermove', function (ev) {
      if (!down || ev.pointerId !== down.id) return;
      var dx = ev.clientX - down.x, dy = ev.clientY - down.y;
      if (!down.scrub && Math.abs(dx) > 12 && Math.abs(dx) > Math.abs(dy)) {
        down.scrub = true;
        try { box.setPointerCapture(ev.pointerId); } catch (e) {}
      }
      if (down.scrub && v.duration > 0) {
        // Full width of the video = 90 s (or the whole video if shorter).
        var span = Math.min(v.duration, 90);
        v.currentTime = Math.min(v.duration, Math.max(0, down.t0 + dx / box.clientWidth * span));
        sync();
        ov.classList.add('show');
        clearTimeout(hideTimer);
      }
    });
    box.addEventListener('pointercancel', function () { down = null; });
    box.addEventListener('pointerup', function (ev) {
      if (!down) return;
      var wasScrub = down.scrub, wasPaused = down.wasPaused;
      down = null;
      if (wasScrub) { show(); return; }
      var now = Date.now();
      if (now - lastTap < 300) {          // double-tap: full screen
        clearTimeout(tapTimer);
        lastTap = 0;
        toggleFullscreen(box, v);
        return;
      }
      lastTap = now;
      if (wasPaused) {
        // Start right now, inside the touch, or iOS refuses it.
        if (v.paused) startPlay(v);
        show();
      } else {
        // Pausing can wait, so a double-tap doesn't also pause.
        tapTimer = setTimeout(function () { v._want = false; v.pause(); show(); }, 280);
      }
    });
    sync();
  }

  // MARK: - Grid mode (2-4 videos, paged)

  function stepLane(lane, d) {
    var n = lib.videos.length;
    if (!n || laneIndex[lane] == null) return;
    replaceLane(lane, ((laneIndex[lane] + d) % n + n) % n);
  }

  function makeCell(lane, item) {
    var cell = document.createElement('div');
    if (!item) { cell.className = 'empty'; cell.textContent = 'Empty slot'; return cell; }
    cell.className = 'cell';
    var v = makeVideo(item, function () { if (!loopMode && !locked[lane]) advance(lane); });
    cell.appendChild(v);
    var lock = btn('lock', LOCK_ICON_CLOSED + LOCK_ICON_OPEN, 'Lock');
    var syncLock = function () {
      var isLocked = locked[lane];
      lock.className = 'ctl lock' + (isLocked ? ' on' : '');
      lock.title = isLocked ? 'Locked — keeps this video when you page'
                            : 'Unlocked — moves on with Prev / Next';
      lock.setAttribute('aria-label', lock.title);
    };
    syncLock();
    lock.addEventListener('click', function (ev) {
      ev.stopPropagation();
      locked[lane] = !locked[lane];
      syncLock();
      toast(locked[lane] ? 'Slot ' + (lane + 1) + ' locked — keeps this video'
                         : 'Slot ' + (lane + 1) + ' unlocked');
    });
    attachOverlay(cell, v, function () { stepLane(lane, -1); }, function () { stepLane(lane, 1); }, lock);
    return cell;
  }

  function renderGrid(explicit) {
    document.body.classList.remove('single');
    if (feedIO) { feedIO.disconnect(); feedIO = null; }
    feedState = null;
    grid.className = layoutClass();
    grid.innerHTML = '';
    laneIndex = [];
    if (!lib.videos.length) {
      var msg = document.createElement('div');
      msg.className = 'allEmpty';
      msg.innerHTML = 'No videos in the library.<br>Open a folder in the Mac app first.';
      grid.appendChild(msg);
    } else {
      for (var lane = 0; lane < count; lane++) {
        var idx = explicit ? explicit[lane] : page * count + lane;
        laneIndex.push(idx);
        grid.appendChild(makeCell(lane, idx < lib.videos.length ? lib.videos[idx] : null));
      }
      playAll();
    }
  }

  function replaceLane(lane, index) {
    laneIndex[lane] = index;
    var item = index == null ? null : lib.videos[index];
    var cell = grid.children[lane];
    if (!cell) return;
    var fresh = makeCell(lane, item);
    cell.replaceWith(fresh);
    var v = fresh.querySelector('video');
    if (v) startPlay(v);
  }

  // When a video ends with looping off, that lane moves to its next video in
  // the queue; other lanes keep playing. Mirrors the Mac app's behavior.
  function advance(lane) {
    if (laneIndex[lane] == null) return;
    var next = laneIndex[lane] + count;
    if (next >= lib.videos.length) next = page * count + lane;
    if (next < lib.videos.length && next !== laneIndex[lane]) replaceLane(lane, next);
  }

  // MARK: - Feed mode (single video, full screen, infinite)

  function feedLen() { return lib.videos.length; }
  function feedIdx(abs) { var n = feedLen(); return ((abs % n) + n) % n; }

  function makeFeedItem(abs) {
    var entry = lib.videos[feedIdx(abs)];
    var item = document.createElement('div');
    item.className = 'feed-item';
    item.setAttribute('data-abs', String(abs));
    var v = makeVideo(entry, function () { if (!loopMode) feedAdvance(); });
    item.appendChild(v);
    attachOverlay(item, v, function () { feedStep(-1); }, function () { feedStep(1); });
    return item;
  }

  function renderFeed() {
    document.body.classList.add('single');
    if (feedIO) feedIO.disconnect();
    grid.className = '';
    grid.innerHTML = '';
    var feed = document.createElement('div');
    feed.id = 'feed';
    grid.appendChild(feed);
    var len = feedLen();
    feedWindow = Math.min(FEED_WINDOW, len);
    var start = page - 2;             // keep the current video off the edges
    feedState = { start: start, active: null };
    for (var j = 0; j < feedWindow; j++) feed.appendChild(makeFeedItem(start + j));
    feed.addEventListener('scroll', onFeedScroll);
    feedIO = new IntersectionObserver(onFeedObserve, { root: feed, threshold: [0.6] });
    var els = feed.children;
    for (var i = 0; i < els.length; i++) feedIO.observe(els[i]);
    settleFeedScroll(feed);
  }

  // Places the current video on screen. Applied twice: right away, and after
  // a frame, in case the container's height was still settling at render time
  // (dynamic viewport units, pane resizing).
  function settleFeedScroll(feed) {
    var place = function () {
      var H = feed.clientHeight;
      if (H > 0) feed.scrollTop = Math.min(2, feedWindow - 1) * H;
    };
    place();
    requestAnimationFrame(place);
  }

  function onFeedObserve(entries) {
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].intersectionRatio >= 0.6) activateFeedItem(entries[i].target);
    }
  }

  function activateFeedItem(el) {
    if (!feedState || !el.parentNode) return;
    var abs = parseInt(el.getAttribute('data-abs'), 10);
    var v = el.querySelector('video');
    if (feedState.active === abs && v && !v.paused) return;
    feedState.active = abs;
    page = feedIdx(abs);
    var vids = document.querySelectorAll('#feed video');
    for (var i = 0; i < vids.length; i++) {
      if (vids[i].parentNode !== el && !vids[i].paused) vids[i].pause();
    }
    if (!v) return;
    if (!soundWanted) v.muted = true;
    v.play().catch(function () {
      v.muted = true;
      v.play().catch(function () {});
    });
  }

  // Window shifting: recycle items at the edges and keep the visible page
  // in place, so the feed wraps around the library in both directions.
  // Browsers with scroll anchoring (or snap re-anchoring) already adjust
  // scrollTop when content above the viewport changes, so compensate only
  // when the offset did not move as expected — never blindly.
  function shiftFeed(k) {
    var feed = $('feed');
    if (!feed || !feedState || k === 0) return;
    var H = feed.clientHeight;
    if (!(H > 0)) return;
    var delta = k > 0 ? -H : H;
    for (var n = 0; n < Math.abs(k); n++) {
      var before = feed.scrollTop;
      if (k > 0) {
        var first = feed.firstElementChild;
        if (!first) return;
        if (feedIO) feedIO.unobserve(first);
        first.remove();
        feedState.start++;
        var el = makeFeedItem(feedState.start + feedWindow - 1);
        feed.appendChild(el);
        if (feedIO) feedIO.observe(el);
      } else {
        var last = feed.lastElementChild;
        if (!last) return;
        if (feedIO) feedIO.unobserve(last);
        last.remove();
        feedState.start--;
        var el2 = makeFeedItem(feedState.start);
        feed.insertBefore(el2, feed.firstChild);
        if (feedIO) feedIO.observe(el2);
      }
      var want = before + delta;
      if (Math.abs(feed.scrollTop - want) > 0.5) feed.scrollTop = want;
    }
  }

  function onFeedScroll() {
    var feed = $('feed');
    if (!feed || !feedState || feedWindow <= 1) return;
    // Ignore rubber-band overscroll: no real position to maintain there.
    if (feed.scrollTop < -1) return;
    if (feed.scrollTop > feed.scrollHeight - feed.clientHeight + 1) return;
    var H = feed.clientHeight;
    if (!(H > 0)) return;
    var idx = Math.round(feed.scrollTop / H);
    if (idx < 1) shiftFeed(idx - 1);
    else if (idx > feedWindow - 2) shiftFeed(idx - (feedWindow - 2));
  }

  function feedStep(d) {
    var feed = $('feed');
    if (!feed) return;
    var H = feed.clientHeight;
    feed.scrollTo({ top: (Math.round(feed.scrollTop / H) + d) * H, behavior: 'smooth' });
  }

  function feedAdvance() {
    var feed = $('feed');
    if (!feed || !feedState) return;
    var H = feed.clientHeight;
    var els = feed.children;
    for (var i = 0; i < els.length; i++) {
      if (parseInt(els[i].getAttribute('data-abs'), 10) === feedState.active) {
        feed.scrollTo({ top: (i + 1) * H, behavior: 'smooth' });
        return;
      }
    }
  }

  function reanchorFeed() {
    var feed = $('feed');
    if (!feed || !feedState) return;
    var H = feed.clientHeight;
    if (!(H > 0)) return;
    var els = feed.children;
    for (var i = 0; i < els.length; i++) {
      if (parseInt(els[i].getAttribute('data-abs'), 10) === feedState.active) {
        feed.scrollTop = i * H;
        return;
      }
    }
    // No known active item: at least re-align to a full item boundary.
    feed.scrollTop = Math.round(feed.scrollTop / H) * H;
  }

  function jumpFeedTo(index) {
    page = feedIdx(index);
    renderFeed();
    var feed = $('feed');
    var slot = Math.min(2, feedWindow - 1);
    var el = feed.children[slot];
    var v = el && el.querySelector('video');
    if (v) startPlay(v);
  }

  // MARK: - Shared rendering & navigation

  function render() {
    if (count === 1 && lib.videos.length) renderFeed();
    else renderGrid();
    updateFooter();
    updateSeg();
  }

  function updateFooter() {
    $('pageNo').textContent = lib.videos.length ? ('Page ' + (page + 1) + ' of ' + totalPages()) : 'No videos';
    $('countInfo').textContent = lib.videos.length ? (lib.videos.length + ' videos') : '';
    $('prevBtn').disabled = page <= 0;
    $('nextBtn').disabled = page >= totalPages() - 1;
  }

  function setPage(p) {
    page = Math.min(Math.max(p, 0), totalPages() - 1);
    // With any card locked, page only the unlocked cards; the locked cells
    // keep playing untouched. Otherwise rebuild the whole grid as before.
    var anyLocked = false;
    for (var i = 0; i < count; i++) { if (locked[i]) { anyLocked = true; break; } }
    if (!anyLocked || !lib.videos.length) {
      render();
      return;
    }
    for (var lane = 0; lane < count; lane++) {
      if (locked[lane]) continue;
      var idx = page * count + lane;
      replaceLane(lane, idx < lib.videos.length ? idx : null);
    }
    updateFooter();
  }

  function setCount(c) {
    if (c === count) return;
    // Anchor: the video in single mode, else the first locked (highlighted)
    // card, else the first visible video. The anchor stays on screen and
    // stays highlighted; going down to 1 makes it the one that plays.
    var anchor = page * count;
    var anchoredOnLock = false;
    if (count === 1) {
      anchor = (feedState && feedState.active != null) ? feedIdx(feedState.active) : page;
      anchoredOnLock = feedKeepsLock;   // the lock carried into single mode
    } else {
      for (var i = 0; i < count; i++) {
        if (locked[i] && laneIndex[i] != null && laneIndex[i] < lib.videos.length) {
          anchor = laneIndex[i]; anchoredOnLock = true; break;
        }
      }
    }
    count = c;
    localStorage.setItem('vmpCount', String(c));
    locked = [false, false, false, false];
    if (c === 1) {
      page = Math.max(0, Math.min(anchor, lib.videos.length - 1));
      feedKeepsLock = anchoredOnLock;
    } else {
      feedKeepsLock = false;
      page = Math.min(Math.floor(anchor / c), totalPages() - 1);
      if (anchoredOnLock) locked[anchor - page * c] = true;
    }
    render();
  }

  // Largest grid worth offering: never more cells than there are videos.
  function maxCount() { return Math.max(1, Math.min(4, lib.videos.length || 4)); }

  function updateSeg() {
    var max = maxCount();
    $('gridCount').textContent = String(count);
    $('gridBtn').disabled = max <= 1;
    $('gridBtn').title = count + ' video' + (count > 1 ? 's' : '') + ' on screen \u2014 tap to change';
  }

  function cycleCount() {
    var max = maxCount();
    var next = count >= max ? 1 : count + 1;
    setCount(next);
    toast(next + ' video' + (next > 1 ? 's' : '') + ' on screen');
  }

  function playFrom(index) {
    if (count === 1) {
      jumpFeedTo(index);
      closeDrawer();
      return;
    }
    setPage(Math.floor(index / count));
    var lane2 = index % count;
    var cell = grid.children[lane2];
    var v = cell && cell.querySelector('video');
    if (v) startPlay(v);
    closeDrawer();
  }

  // Launch several picked videos at once, one per slot (max 4).
  function playTogether(indices) {
    if (!indices.length) return;
    closeDrawer();
    if (indices.length === 1) { count = 1; localStorage.setItem('vmpCount', '1'); jumpFeedTo(indices[0]); updateSeg(); return; }
    count = indices.length;
    localStorage.setItem('vmpCount', String(count));
    locked = [false, false, false, false];
    feedKeepsLock = false;
    page = Math.floor(indices[0] / count);
    renderGrid(indices);
    updateFooter();
    updateSeg();
    playAll();
  }

  function allVideos() { return Array.prototype.slice.call(document.querySelectorAll('main video')); }
  function playAll() { allVideos().forEach(startPlay); }
  function togglePlayAll() {
    var vids = allVideos();
    if (vids.some(function (v) { return v.paused; })) playAll();
    else vids.forEach(function (v) { v.pause(); });
  }

  // Drawer multi-select.
  var selectMode = false;
  var selected = [];
  function setSelectMode(on) {
    selectMode = on;
    selected = [];
    $('selectBtn').classList.toggle('on', on);
    $('selectBtn').textContent = on ? 'Cancel' : 'Select';
    syncMultiBar();
    renderList($('search').value);
  }
  function syncMultiBar() {
    $('multiBar').classList.toggle('show', selectMode && selected.length > 0);
    $('multiPlay').textContent = selected.length === 1 ? 'Play 1 video' : 'Play ' + selected.length + ' together';
  }
  function toggleSelect(index, row, badge) {
    var at = selected.indexOf(index);
    if (at >= 0) selected.splice(at, 1);
    else if (selected.length >= 4) { toast('Up to 4 videos at once'); return; }
    else selected.push(index);
    renderList($('search').value);
    syncMultiBar();
  }

  // One button cycles the play mode: loop each video, play in order, shuffle.
  function currentMode() { return loopMode ? 'loop' : (randomMode ? 'shuffle' : 'order'); }

  function cycleMode() {
    var m = currentMode();
    var next = m === 'loop' ? 'order' : (m === 'order' ? 'shuffle' : 'loop');
    var wasRandom = randomMode;
    loopMode = next === 'loop';
    if (next !== 'loop') randomMode = next === 'shuffle';
    localStorage.setItem('vmpLoop', loopMode ? '1' : '0');
    localStorage.setItem('vmpRandom', randomMode ? '1' : '0');
    var videos = document.querySelectorAll('video');
    for (var i = 0; i < videos.length; i++) videos[i].loop = loopMode;
    syncModeButton();
    if (randomMode !== wasRandom) {
      applyOrder();
      selected = []; syncMultiBar();
      page = Math.min(page, totalPages() - 1);
      renderList($('search').value);
      render();
    }
    toast(next === 'loop' ? 'Loop \u2014 repeat each video'
        : next === 'order' ? 'In order \u2014 play the next video'
        : 'Shuffle \u2014 play a random video');
  }

  function syncModeButton() {
    var m = currentMode();
    var btn = $('modeBtn');
    btn.className = 'icon-btn ' + m;
    btn.title = m === 'loop' ? 'Loop each video \u2014 tap to change'
      : m === 'order' ? 'Play in order \u2014 tap to change' : 'Shuffle \u2014 tap to change';
    btn.setAttribute('aria-label', btn.title);
  }

  function renderList(filter) {
    var list = $('list');
    list.innerHTML = '';
    if (!lib.videos.length) {
      var msg = document.createElement('div');
      msg.id = 'drawerMsg';
      msg.textContent = 'No videos yet \u2014 open a folder in the Mac app.';
      list.appendChild(msg);
      return;
    }
    var f = (filter || '').toLowerCase();
    for (var i = 0; i < lib.videos.length; i++) {
      var item = lib.videos[i];
      if (f && item.name.toLowerCase().indexOf(f) === -1) continue;
      (function (index, it) {
        var row = document.createElement('div');
        row.className = 'item' + (WEAK[it.ext] ? ' dim' : '');
        row.title = WEAK[it.ext] ? 'This format may not play in a mobile browser' : it.name;
        var badge = document.createElement('div');
        badge.className = 'idx';
        var selAt = selected.indexOf(index);
        badge.textContent = selectMode && selAt >= 0 ? '\u2713' + (selAt + 1) : index + 1;
        if (selectMode && selAt >= 0) row.className += ' sel';
        var name = document.createElement('div');
        name.className = 'nm';
        name.textContent = it.name;
        var ext = document.createElement('small');
        ext.textContent = '.' + it.ext;
        name.appendChild(ext);
        row.appendChild(badge);
        row.appendChild(name);
        row.addEventListener('click', function () {
          if (selectMode) toggleSelect(index); else playFrom(index);
        });
        list.appendChild(row);
      })(i, item);
    }
  }

  function openDrawer() { $('drawer').classList.add('open'); $('backdrop').classList.add('show'); }
  function closeDrawer() { $('drawer').classList.remove('open'); $('backdrop').classList.remove('show'); }

  function fetchLibrary() {
    fetch('/api/library').then(function (r) {
      if (!r.ok) throw new Error('bad status');
      return r.json();
    }).then(function (data) {
      lib = data;
      originalVideos = data.videos;
      applyOrder();
      selected = []; syncMultiBar();
      $('title').textContent = lib.folder || 'Video Multi-Player';
      $('drawerTitle').textContent = 'Library \u00b7 ' + lib.videos.length;
      page = Math.min(page, totalPages() - 1);
      renderList($('search').value);
      render();
    }).catch(function () {
      $('title').textContent = 'Server unreachable';
    });
  }

  $('menuBtn').addEventListener('click', openDrawer);
  $('closeBtn').addEventListener('click', closeDrawer);
  $('backdrop').addEventListener('click', closeDrawer);
  $('refreshBtn').addEventListener('click', fetchLibrary);
  $('prevBtn').addEventListener('click', function () { setPage(page - 1); });
  $('nextBtn').addEventListener('click', function () { setPage(page + 1); });
  $('modeBtn').addEventListener('click', cycleMode);
  syncModeButton();
  $('revealBtn').addEventListener('click', function () { document.body.classList.toggle('zen'); });
  $('search').addEventListener('input', function (e) { renderList(e.target.value); });
  $('gridBtn').addEventListener('click', cycleCount);
  $('selectBtn').addEventListener('click', function () { setSelectMode(!selectMode); });
  $('multiPlay').addEventListener('click', function () { var pick = selected.slice(); setSelectMode(false); playTogether(pick); });
  $('playAllBtn').addEventListener('click', togglePlayAll);
  window.addEventListener('resize', function () {
    if (!lib.videos.length) return;
    if (count === 1 && feedState) reanchorFeed();
    else grid.className = layoutClass();
  });
  if (window.matchMedia('(min-width: 900px)').matches) openDrawer();
  fetchLibrary();
})();
</script>
</body>
</html>
"""##
}
