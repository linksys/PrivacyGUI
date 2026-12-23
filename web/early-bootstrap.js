// early-bootstrap.js
// Extracted inline scripts for CSP compliance (removes need for 'unsafe-inline' in script-src)
// These scripts must run synchronously before body renders.

(function () {
  'use strict';

  // 1. PWA install prompt early capture
  window.deferredBeforeInstallPromptEvent = null;
  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault();
    window.deferredBeforeInstallPromptEvent = e;
    console.log('PWA: Early capture of beforeinstallprompt');
  });

  // 2. Theme detection and application
  var appSettingsString = window.localStorage.getItem('flutter.AppSettings');

  if (appSettingsString) {
    try {
      var settings = JSON.parse(JSON.parse(appSettingsString));
      var themeMode = settings.themeMode;
      if (themeMode === 'system') {
        var prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
        document.documentElement.setAttribute('data-theme', prefersDark ? 'dark' : 'light');
      } else {
        document.documentElement.setAttribute('data-theme', themeMode);
      }
    } catch (error) {
      console.error('app settings parse error: ', error);
    }
  } else {
    console.log('app settings not found, by system');
    var prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
    document.documentElement.setAttribute('data-theme', prefersDark ? 'dark' : 'light');
  }

  // 3. Splash screen removal utility
  //
  // Called by flutter_native_splash's FlutterNativeSplash.remove(), which
  // allows Flutter's first frame in the same call. #splash-branding is a fixed
  // overlay above the Flutter view (web/index.html), so instead of cutting it
  // away we fade it out over the app's first frame.
  //
  // The intro ends when the dot lands (the `splash-dot-in` animation). If
  // Flutter is ready before that, the fade waits for it so the mark never
  // disappears half drawn — bounded by SPLASH_INTRO_MAX_WAIT_MS in case the
  // event never fires (a backgrounded tab does not run CSS animations).
  // Reduced motion skips both the wait and the fade.
  //
  // remove() is called from both app.dart and router_provider.dart, so this
  // must be idempotent.
  var SPLASH_EXIT_MS = 360;
  var SPLASH_INTRO_MAX_WAIT_MS = 1300;
  var splashIntroDone = false;
  var onSplashIntroDone = null;
  var splashRemoving = false;

  document.addEventListener('animationend', function (e) {
    if (e.animationName !== 'splash-dot-in') return;
    splashIntroDone = true;
    if (onSplashIntroDone) onSplashIntroDone();
  });

  window.removeSplashFromWeb = function () {
    if (splashRemoving) return;
    splashRemoving = true;

    var branding = document.getElementById('splash-branding');
    var finish = function () {
      var splash = document.getElementById('splash');
      if (splash) splash.remove();
      if (branding) branding.remove();
      document.body.style.background = 'transparent';
    };

    var reducedMotion = window.matchMedia &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (!branding || reducedMotion) {
      finish();
      return;
    }

    var leaving = false;
    var leave = function () {
      if (leaving) return;
      leaving = true;
      onSplashIntroDone = null;
      branding.classList.add('is-leaving');
      setTimeout(finish, SPLASH_EXIT_MS);
    };

    if (splashIntroDone) {
      leave();
      return;
    }
    onSplashIntroDone = leave;
    setTimeout(leave, SPLASH_INTRO_MAX_WAIT_MS);
  };
})();
