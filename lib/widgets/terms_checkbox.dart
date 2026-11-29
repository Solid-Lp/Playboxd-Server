import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';

// "Li e concordo com os Termos de Uso e a Política de Privacidade".
// Obrigatório para criar conta (e-mail) e para concluir o cadastro pelo Google.
class TermsCheckbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const TermsCheckbox({super.key, required this.value, required this.onChanged});

  @override
  State<TermsCheckbox> createState() => _TermsCheckboxState();
}

class _TermsCheckboxState extends State<TermsCheckbox> {
  static const _accent = Color(0xFF39FF14);
  static const _textStyle = TextStyle(color: Colors.white70, fontSize: 13, height: 1.4);
  static const _linkStyle = TextStyle(
    color: _accent,
    fontSize: 13,
    fontWeight: FontWeight.bold,
    decoration: TextDecoration.underline,
    decorationColor: _accent,
  );

  // Recognizers dos links precisam ser descartados junto com o widget
  late final _termsTap = TapGestureRecognizer()..onTap = () => _open('/terms');
  late final _privacyTap = TapGestureRecognizer()..onTap = () => _open('/privacy');

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  void _open(String path) {
    launchUrl(
      Uri.parse('${ApiService.baseUrl}$path'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            value: widget.value,
            onChanged: (v) => widget.onChanged(v ?? false),
            activeColor: _accent,
            checkColor: Colors.black,
            side: const BorderSide(color: Colors.white54, width: 1.5),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          // Tocar no texto (fora dos links) também marca a caixa
          child: GestureDetector(
            onTap: () => widget.onChanged(!widget.value),
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text.rich(
                TextSpan(
                  style: _textStyle,
                  children: [
                    const TextSpan(text: 'Li e concordo com os '),
                    TextSpan(text: 'Termos de Uso', style: _linkStyle, recognizer: _termsTap),
                    const TextSpan(text: ' e a '),
                    TextSpan(text: 'Política de Privacidade', style: _linkStyle, recognizer: _privacyTap),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
