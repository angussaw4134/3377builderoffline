(() => {
  const actions = window.Capacitor?.Plugins?.HubQuickActions;
  if (!actions) return;
  const allowed = new Set(['registrations', 'qrcheck']);
  let queued = '', running = false, again = false;
  function ready() {
    return !document.hidden && demoActivated && demoLoggedIn && !!window.HubDevice?.current() &&
      !document.querySelector('dialog[open], #edit-modal-overlay.show, #screen-splash.active, #app-privacy-cover:not([hidden])');
  }
  async function check() {
    if (!ready()) return;
    if (running) { again = true; return; }
    running = true;
    try {
      const {route} = await actions.take();
      if (allowed.has(route)) queued = route;
      if (queued && ready()) {
        const next = queued;
        queued = '';
        if (!document.getElementById('screen-' + next)?.classList.contains('active')) show(next);
      }
    } catch {
      // A normal app launch must stay usable if the native bridge is unavailable.
    } finally {
      running = false;
      if (again) { again = false; queueMicrotask(check); }
    }
  }
  const schedule = () => requestAnimationFrame(check);
  actions.addListener('shortcut', schedule);
  window.addEventListener('pageshow', schedule);
  window.addEventListener('focus', schedule);
  window.addEventListener('larpit-session-ended', () => { queued = ''; });
  document.addEventListener('visibilitychange', schedule);
  document.addEventListener('close', schedule, true);
  const observer = new MutationObserver(schedule);
  for (const id of ['screen-home','edit-modal-overlay','app-privacy-cover']) {
    const node = document.getElementById(id);
    if (node) observer.observe(node, {attributes:true,attributeFilter:['class','hidden']});
  }
  schedule();
})();
