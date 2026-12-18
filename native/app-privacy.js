// UIKit handles leaving the app, including holding it in the switcher.
// Keep the in-page cover only for hidden pages and the existing access check.
(() => {
  const cover = document.getElementById('app-privacy-cover');
  if (!cover) return;
  let pending = null;
  let away = false;
  const driver = document.getElementById('screen-license');
  const wallet = document.getElementById('screen-walletDetail');
  let lastRoute;
  function onLicence() {
    return Boolean(driver?.classList.contains('active') ||
      (wallet?.classList.contains('active') && ['boat','white'].includes(wallet.dataset.kind)));
  }
  cover.addEventListener('cancel', event => event.preventDefault());
  function sync() {
    const protectedRoute = onLicence();
    if (lastRoute !== protectedRoute) {
      window.webkit?.messageHandlers?.hubPrivacyRoute?.postMessage(protectedRoute);
      lastRoute = protectedRoute;
    }
    if ((protectedRoute && (document.hidden || away || pending)) ||
        (cover.open && (document.hidden || away))) {
      cover.hidden = false;
      if (!cover.open) cover.showModal();
      return;
    }
    if (cover.open) cover.close();
    const restored = !cover.hidden;
    cover.hidden = true;
    if (restored) document.querySelector('#screen-license.active .lic-video')?.play().catch(() => {});
  }
  function holdUntil(check) {
    pending = check;
    sync();
    const finish = () => {
      if (pending === check) {
        pending = null;
        sync();
      }
    };
    Promise.resolve(check).then(finish, finish);
  }
  const observer = new MutationObserver(sync);
  for (const node of [driver, wallet]) {
    if (node) observer.observe(node, {attributes:true, attributeFilter:['class','data-kind']});
  }
  window.PrivacyController = {build: 'ios-native-12', holdUntil};
  // Leave a one-finger swipe to WebKit. If a finger is resting on the
  // sample and a second finger pans, only the moving finger drives scroll.
  function bindSample(button) {
    const scroll = button?.closest('.scroll');
    if (!scroll) return;
    let anchor, pan;
    const find = (touches,id) => Array.from(touches).find(t => t.identifier === id);
    function clear() { anchor = pan = null; }
    button.addEventListener('contextmenu', e => e.preventDefault());
    button.addEventListener('dragstart', e => e.preventDefault());
    scroll.addEventListener('touchstart', e => {
      if (e.touches.length === 1) {
        clear();
        if (button.contains(e.target)) anchor = e.touches[0];
      } else if (anchor && e.touches.length === 2) {
        const moving = Array.from(e.touches).find(t => t.identifier !== anchor.identifier);
        if (moving) pan = {id:moving.identifier, y:moving.clientY, top:scroll.scrollTop};
      } else clear();
    }, {passive:true});
    scroll.addEventListener('touchmove', e => {
      if (!anchor) return;
      const held = find(e.touches, anchor.identifier);
      if (!held || Math.hypot(held.clientX-anchor.clientX, held.clientY-anchor.clientY)>12) {
        clear();
        return;
      }
      if (!pan || e.touches.length !== 2 || !e.cancelable) return;
      const t = find(e.touches, pan.id);
      if (!t || Math.abs(t.clientY-pan.y)<5) return;
      e.preventDefault();
      scroll.scrollTop = pan.top + pan.y - t.clientY;
    }, {passive:false});
    scroll.addEventListener('touchend', e => {
      if (anchor && !find(e.touches,anchor.identifier)) clear();
      else pan = null;
    }, {passive:true});
    scroll.addEventListener('touchcancel', clear, {passive:true});
    window.addEventListener('pagehide', clear);
  }
  bindSample(document.getElementById('lic-qr-trigger'));
  bindSample(document.getElementById('dw-qr'));
  window.addEventListener('pagehide', () => { away = true; sync(); });
  window.addEventListener('pageshow', () => { away = false; sync(); });
  document.addEventListener('visibilitychange', sync);
  sync();
})();
