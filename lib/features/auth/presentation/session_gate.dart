import '../../../l10n/garaj_strings.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/application/failures.dart';
import '../../../core/application/garage_controller.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/garaj_theme.dart';
import '../../../core/widgets/garaj_widgets.dart';

/// The account the app should show, or null for the sign-in screen.
String? sessionUserId(bool previewMode) => previewMode || AppConfig.forcePreview
    ? previewUserId
    : (AppConfig.configured
          ? Supabase.instance.client.auth.currentUser?.id
          : null);

/// Watches the session above the navigator. Forms open on the root navigator,
/// over the tabs and so over [SessionGate]; while covered, the gate's
/// subscriptions are paused and it cannot react. When the account behind the
/// open screens ends or changes, this closes every route above the tabs
/// (forms, sheets, dialogs) and, if nobody is signed in any more, forgets the
/// account's data in memory.
class SessionBoundary extends ConsumerStatefulWidget {
  const SessionBoundary({
    required this.navigatorKey,
    required this.child,
    super.key,
  });
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  @override
  ConsumerState<SessionBoundary> createState() => _SessionBoundaryState();
}

class _SessionBoundaryState extends ConsumerState<SessionBoundary> {
  StreamSubscription<AuthState>? _auth;
  String? _user;
  @override
  void initState() {
    super.initState();
    _user = sessionUserId(ref.read(sessionModeProvider));
    if (AppConfig.configured) {
      _auth = Supabase.instance.client.auth.onAuthStateChange.listen(
        (_) => _check(),
      );
    }
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  void _check() {
    final user = sessionUserId(ref.read(sessionModeProvider));
    final previous = _user;
    if (user == previous) return;
    _user = user;
    if (previous == null) return;
    // Navigation and provider writes wait for the frame in progress.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.navigatorKey.currentState?.popUntil((route) => route.isFirst);
      if (user == null && ref.read(garageProvider).userId == previous) {
        unawaited(ref.read(garageProvider.notifier).closeAccount());
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionModeProvider, (_, _) => _check());
    return widget.child;
  }
}

class SessionGate extends ConsumerStatefulWidget {
  const SessionGate({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends ConsumerState<SessionGate> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  StreamSubscription<AuthState>? _subscription;
  bool _sent = false, _busy = false;
  String? _error;
  String? _initialized;
  @override
  void initState() {
    super.initState();
    if (AppConfig.configured) {
      _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((
        _,
      ) {
        if (mounted) setState(() => _initialized = null);
      });
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _initialize(String userId, bool preview) async {
    if (_initialized == userId) return;
    _initialized = userId;
    try {
      await ref
          .read(garageProvider.notifier)
          .initialize(userId, preview: preview);
      if (mounted) setState(() {});
    } catch (error) {
      _initialized = null;
      if (mounted) setState(() => _error = userMessage(error));
    }
  }

  Future<void> _send() async {
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) {
      setState(() => _error = GarajStrings.tr.uiGecerliBirEPostaAdresiGirin);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: _email.text.trim(),
      );
      if (mounted) setState(() => _sent = true);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = authMessage(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = GarajStrings.tr.uiBaglantiKurulamadiTekrarDeneyin,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_code.text.length != 6) {
      setState(() => _error = GarajStrings.tr.uiEPostadaki6HaneliKoduGirin);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.verifyOTP(
        email: _email.text.trim(),
        token: _code.text.trim(),
        type: OtpType.email,
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = authMessage(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = GarajStrings.tr.uiKodDogrulanamadiTekrarDeneyin,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = ref.watch(sessionModeProvider) || AppConfig.forcePreview;
    final userId = sessionUserId(preview);
    final state = ref.watch(garageProvider);
    if (userId != null) {
      if (state.userId != userId || state.loading) {
        if (_initialized != userId) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _initialize(userId, preview),
          );
        }
        return Scaffold(
          body: Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!),
                  ),
          ),
        );
      }
      return widget.child;
    }
    _initialized = null;
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: p.accent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          Icons.garage_rounded,
                          size: 30,
                          color: p.onAccent,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        GarajStrings.tr.appName,
                        style: context.text.headlineLarge,
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    GarajStrings.tr.uiGirisSlogan,
                    style: context.text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 20),
                  for (final (icon, text) in [
                    (
                      Icons.event_available_outlined,
                      GarajStrings.tr.uiGirisFaydaHatirlatma,
                    ),
                    (
                      Icons.menu_book_outlined,
                      GarajStrings.tr.uiGirisFaydaDefter,
                    ),
                    (
                      Icons.cloud_sync_outlined,
                      GarajStrings.tr.uiGirisFaydaCevrimdisi,
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: p.soft(p.accent),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(icon, size: 19, color: p.accent),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(text, style: context.text.bodyMedium),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (AppConfig.configured) ...[
                    Text(
                      _sent
                          ? GarajStrings.tr.uiEPostaniKontrolEt
                          : GarajStrings.tr.uiGarajinaGirisYap,
                      style: context.text.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _email,
                      enabled: !_busy && !_sent,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: GarajStrings.tr.uiEPostaAdresi,
                        prefixIcon: Icon(Icons.alternate_email),
                      ),
                    ),
                    if (_sent) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _code,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        autofillHints: const [AutofillHints.oneTimeCode],
                        decoration: InputDecoration(
                          labelText: GarajStrings.tr.ui6HaneliKod,
                        ),
                        onSubmitted: (_) => _verify(),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : (_sent ? _verify : _send),
                      child: Text(
                        _busy
                            ? GarajStrings.tr.uiLutfenBekleyin
                            : _sent
                            ? GarajStrings.tr.uiGirisYap
                            : GarajStrings.tr.uiGirisKoduGonder,
                      ),
                    ),
                    if (_sent)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () {
                                setState(() {
                                  _sent = false;
                                  _code.clear();
                                });
                              },
                        child: Text(GarajStrings.tr.uiEPostaAdresiniDegistir),
                      ),
                  ] else ...[
                    PanelCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            GarajStrings
                                .tr
                                .uiBulutBaglantisiHenuzYapilandirilmadi,
                            style: context.text.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            GarajStrings
                                .tr
                                .uiSupabaseProjeBilgileriEklendigindeEPosta,
                            style: context.text.bodySmall,
                          ),
                          if (AppConfig.previewAllowed) ...[
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () {
                                ref
                                    .read(sessionModeProvider.notifier)
                                    .preview(true);
                              },
                              icon: const Icon(Icons.phone_android),
                              label: Text(GarajStrings.tr.uiYerelOnizlemeyiAc),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              GarajStrings
                                  .tr
                                  .uiGelistirmeOnizlemesiVerilerYalnizcaBuCihazda,
                              style: context.text.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    InfoNote(
                      _error!,
                      icon: Icons.error_outline_rounded,
                      tone: Tone.danger,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
