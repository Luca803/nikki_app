import 'package:material_ui/material_ui.dart';

import '../../backup/sftp_config.dart';
import '../../l10n/app_localizations.dart';

/// SFTP connection form. Calls [onSubmit] with the entered config; the
/// pinned host key fingerprint of [initial] is kept only if the host and
/// port are unchanged.
///
/// With [keepPassword], the password of [initial] is never put in the field:
/// the field starts empty and, left empty, submits the stored password as
/// long as the host, port and username are unchanged.
/// [secondaryLabel] and [onSecondary] add a second button that receives the
/// entered config too. [submitLabel] defaults to "Test connection".
class SftpForm extends StatefulWidget {
  const SftpForm({
    super.key,
    this.initial,
    required this.onSubmit,
    this.submitLabel,
    this.busy = false,
    this.error,
    this.keepPassword = false,
    this.secondaryLabel,
    this.onSecondary,
  });

  final SftpConfig? initial;
  final void Function(SftpConfig config) onSubmit;
  final String? submitLabel;
  final bool busy;
  final String? error;
  final bool keepPassword;
  final String? secondaryLabel;
  final void Function(SftpConfig config)? onSecondary;

  @override
  State<SftpForm> createState() => _SftpFormState();
}

class _SftpFormState extends State<SftpForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _user;
  late final TextEditingController _password;
  late final TextEditingController _baseDir;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    final c = widget.initial;
    _host = TextEditingController(text: c?.host ?? '');
    _port = TextEditingController(text: '${c?.port ?? 23}');
    _user = TextEditingController(text: c?.username ?? '');
    _password = TextEditingController(
      text: widget.keepPassword ? '' : c?.password ?? '',
    );
    _baseDir = TextEditingController(text: c?.baseDir ?? 'nikki');
  }

  @override
  void dispose() {
    for (final c in [_host, _port, _user, _password, _baseDir]) {
      c.dispose();
    }
    super.dispose();
  }

  AppLocalizations get _l => AppLocalizations.of(context);

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? _l.sftpRequired : null;

  String? _validPort(String? v) {
    final p = int.tryParse(v?.trim() ?? '');
    return (p == null || p < 1 || p > 65535) ? _l.sftpInvalidPort : null;
  }

  /// The stored password may be kept only for the same account: the same
  /// host, port and username as [SftpForm.initial].
  bool get _hasStoredPassword {
    final old = widget.initial;
    if (!widget.keepPassword || old == null) return false;
    return old.host == _host.text.trim() &&
        '${old.port}' == _port.text.trim() &&
        old.username == _user.text.trim();
  }

  String? _validPassword(String? v) => _hasStoredPassword ? null : _required(v);

  void _submit() => _emit(widget.onSubmit);

  void _emit(void Function(SftpConfig config) target) {
    if (!_formKey.currentState!.validate()) return;
    final host = _host.text.trim();
    final port = int.parse(_port.text.trim());
    final old = widget.initial;
    final keepPin = old != null && old.host == host && old.port == port;
    final password = _password.text.isEmpty && _hasStoredPassword
        ? old!.password
        : _password.text;
    target(
      SftpConfig(
        host: host,
        port: port,
        username: _user.text.trim(),
        password: password,
        baseDir: _baseDir.text.trim(),
        hostKeyFingerprint: keepPin ? old.hostKeyFingerprint : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = _l;
    const gap = SizedBox(height: 12);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const ValueKey('sftp-host'),
            controller: _host,
            enabled: !widget.busy,
            decoration: InputDecoration(labelText: l.sftpServer),
            keyboardType: TextInputType.url,
            autocorrect: false,
            validator: _required,
          ),
          gap,
          TextFormField(
            key: const ValueKey('sftp-port'),
            controller: _port,
            enabled: !widget.busy,
            decoration: InputDecoration(labelText: l.sftpPort),
            keyboardType: TextInputType.number,
            validator: _validPort,
          ),
          gap,
          TextFormField(
            key: const ValueKey('sftp-username'),
            controller: _user,
            enabled: !widget.busy,
            decoration: InputDecoration(labelText: l.sftpUsername),
            autocorrect: false,
            validator: _required,
          ),
          gap,
          TextFormField(
            key: const ValueKey('sftp-password'),
            controller: _password,
            enabled: !widget.busy,
            obscureText: !_showPassword,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            decoration: InputDecoration(
              labelText: l.sftpPassword,
              helperText: _hasStoredPassword ? l.sftpKeepPassword : null,
              suffixIcon: IconButton(
                tooltip: _showPassword ? l.hidePassword : l.showPassword,
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
            validator: _validPassword,
          ),
          gap,
          TextFormField(
            key: const ValueKey('sftp-basedir'),
            controller: _baseDir,
            enabled: !widget.busy,
            decoration: InputDecoration(labelText: l.sftpFolder),
            autocorrect: false,
            validator: _required,
          ),
          if (widget.error != null) ...[
            gap,
            Text(widget.error!, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: widget.busy ? null : _submit,
            child: widget.busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.submitLabel ?? l.testConnection),
          ),
          if (widget.secondaryLabel != null && widget.onSecondary != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: widget.busy ? null : () => _emit(widget.onSecondary!),
              child: Text(widget.secondaryLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
