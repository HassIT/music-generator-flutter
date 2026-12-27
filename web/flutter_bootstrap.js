{{flutter_js}}
{{flutter_build_config}}

// Kein Service Worker: unter webOS/file:// bringt die Registrierung
// (/flutter_service_worker.js) den WebAppMgr-Renderer zum Absturz.
_flutter.loader.load({});
