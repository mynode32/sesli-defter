import 'package:flutter/material.dart';
import 'package:sesli_defter/services/voice_service.dart';
import 'package:sesli_defter/theme/app_theme.dart';

class VoiceRecordSheet extends StatefulWidget {
  const VoiceRecordSheet({
    super.key,
    required this.voiceEngine,
  });

  final VoiceEngine voiceEngine;

  static Future<String?> show(
    BuildContext context, {
    required VoiceEngine voiceEngine,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => VoiceRecordSheet(voiceEngine: voiceEngine),
    );
  }

  @override
  State<VoiceRecordSheet> createState() => _VoiceRecordSheetState();
}

class _VoiceRecordSheetState extends State<VoiceRecordSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  String _transcript = '';
  String? _errorMessage;
  bool _isListening = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
    _beginListening();
  }

  Future<void> _beginListening() async {
    setState(() {
      _errorMessage = null;
      _isListening = true;
    });

    final started = await widget.voiceEngine.startListening(
      onResult: (text, isFinal) {
        if (!mounted || _closed) return;
        setState(() {
          _transcript = text;
        });
        if (isFinal && text.trim().isNotEmpty) {
          _finishWithTranscript();
        }
      },
      onError: (msg) {
        if (!mounted || _closed) return;
        setState(() {
          _isListening = false;
          _errorMessage = msg;
        });
      },
      onDone: () {
        if (!mounted || _closed) return;
        setState(() {
          _isListening = false;
        });
      },
    );

    if (!started && mounted) {
      setState(() {
        _isListening = false;
      });
    }
  }

  Future<void> _finishWithTranscript() async {
    if (_closed) return;
    _closed = true;
    await widget.voiceEngine.stopListening();
    if (!mounted) return;
    Navigator.of(context).pop(_transcript.trim());
  }

  @override
  void dispose() {
    _closed = true;
    _pulseController.dispose();
    widget.voiceEngine.stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _transcript.trim().isNotEmpty;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: AppTheme.border,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _isListening ? 'Dinliyorum, konuşabilirsin...' : 'Konuşma durdu',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Örnek: "Mehmet\'e bugün çalıştım 6 bin TL alacak var"',
              style: TextStyle(fontSize: 15, color: AppTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final scale = _isListening
                    ? 1.0 + (_pulseController.value * 0.14)
                    : 1.0;
                return Transform.scale(scale: scale, child: child);
              },
              child: GestureDetector(
                onTap: () async {
                  if (_isListening) {
                    if (_transcript.trim().isNotEmpty) {
                      await _finishWithTranscript();
                    } else {
                      await widget.voiceEngine.stopListening();
                      if (mounted) {
                        setState(() => _isListening = false);
                      }
                    }
                  } else {
                    await _beginListening();
                  }
                },
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isListening
                        ? AppTheme.listeningAmber
                        : AppTheme.primaryGreen,
                    boxShadow: [
                      BoxShadow(
                        color: (_isListening
                                ? AppTheme.listeningAmber
                                : AppTheme.primaryGreen)
                            .withValues(alpha: 0.28),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isListening ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 48,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 84),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.border, width: 1.3),
              ),
              child: Text(
                hasText
                    ? _transcript
                    : (_errorMessage ?? 'Söylediklerin burada anında görünecek...'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: hasText ? FontWeight.w600 : FontWeight.w400,
                  color: _errorMessage != null && !hasText
                      ? AppTheme.expenseColor
                      : (hasText ? AppTheme.textPrimary : AppTheme.textSecondary),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('İptal'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryGreen,
                    ),
                    onPressed: hasText
                        ? _finishWithTranscript
                        : (_isListening ? null : _beginListening),
                    icon: Icon(
                      hasText ? Icons.check_rounded : Icons.refresh_rounded,
                    ),
                    label: Text(hasText ? 'Kayda Geç' : 'Tekrar Dinle'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
