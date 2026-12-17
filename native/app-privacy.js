// UIKit handles leaving the app, including holding it in the switcher.
// Keep the in-page cover only for hidden pages and the existing access check.
(() => {
  const cover = document.getElementById('app-privacy-cover');
  if (!cover) return;
  let pending = null;
  let away = false;
  cover.addEventListener('cancel', event => event.preventDefault());
  function sync() {
    if (document.hidden || away || pending) {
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
  window.PrivacyController = {build: 'ios-native-11', holdUntil};
  window.addEventListener('pagehide', () => { away = true; sync(); });
  window.addEventListener('pageshow', () => { away = false; sync(); });
  document.addEventListener('visibilitychange', sync);
  sync();
})();
