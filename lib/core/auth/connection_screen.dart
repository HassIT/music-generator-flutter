import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_theme.dart';
import 'connection_controller.dart';

/// Screen for entering and testing the Music Generator backend address and
/// optional access token. Values are stored in platform secure storage.
class ConnectionScreen extends ConsumerStatefulWidget {
  const ConnectionScreen({super.key});

  @override
  ConsumerState<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends ConsumerState<ConnectionScreen> {
  final TextEditingController _serverController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _initialized = false;
  bool _testing = false;
  bool _saving = false;
  bool _obscureToken = true;
  String? _testMessage;
  bool _testSuccess = false;

  @override
  void dispose() {
    _serverController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _testing = true;
      _testMessage = null;
    });
    final error = await ref
        .read(connectionControllerProvider.notifier)
        .test(
          serverUrl: _serverController.text,
          token: _tokenController.text,
        );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testSuccess = error == null;
      _testMessage = error ?? 'Verbindung erfolgreich.';
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref
          .read(connectionControllerProvider.notifier)
          .save(
            serverUrl: _serverController.text,
            token: _tokenController.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Verbindung gespeichert.')));
      Navigator.of(context).maybePop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _testSuccess = false;
        _testMessage = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final settings = ref.watch(connectionControllerProvider).value;
    if (!_initialized && settings != null) {
      _serverController.text = settings.serverUrl;
      _tokenController.text = settings.token;
      _initialized = true;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Verbindung')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (config.useFakeRepository)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.gold),
                ),
                child: const Text(
                  'Demo-Modus aktiv (USE_FAKE_REPOSITORY=true): Die App nutzt '
                  'eine lokale Beispieldatenbank. Serveradresse und Token '
                  'werden ignoriert.',
                  style: TextStyle(color: AppColors.logoText, fontSize: 13),
                ),
              ),
            const Text(
              'SERVERADRESSE',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('connection-server-field'),
              controller: _serverController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                hintText: 'http://mein-mac.local:8766',
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Adresse und Port des Music Generator auf dem Rechner im '
                'lokalen Netzwerk. Ohne Schema wird http:// ergänzt.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'ZUGANGSSCHLÜSSEL (OPTIONAL)',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('connection-token-field'),
              controller: _tokenController,
              obscureText: _obscureToken,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                hintText: 'Token, falls auf dem Rechner gesetzt',
                suffixIcon: IconButton(
                  tooltip: _obscureToken ? 'Token anzeigen' : 'Token verbergen',
                  onPressed: () =>
                      setState(() => _obscureToken = !_obscureToken),
                  icon: Icon(
                    _obscureToken
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Wird verschlüsselt im sicheren Speicher des Geräts abgelegt '
                'und bei jeder Anfrage als Bearer-Token gesendet.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
            const SizedBox(height: 24),
            if (_testMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _testSuccess
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      size: 18,
                      color: _testSuccess ? AppColors.success : AppColors.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _testMessage!,
                        style: TextStyle(
                          color: _testSuccess
                              ? AppColors.success
                              : AppColors.error,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('connection-test-button'),
                    onPressed: _testing || _saving ? null : _test,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.text,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _testing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Verbindung testen'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('connection-save-button'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Speichern'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bereits aktiv',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.7,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Gespeicherte Einstellungen werden sofort für Bibliothek, '
                    'Generator und Player übernommen. Downloads bleiben lokal '
                    'auf dem Gerät erhalten.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
