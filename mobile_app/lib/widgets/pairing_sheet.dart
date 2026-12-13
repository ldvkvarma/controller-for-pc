import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_constants.dart';
import '../theme/app_theme.dart';

/// Result captured from the Manual IP & 6-digit PIN pairing sheet.
class PairingFormInput {
  const PairingFormInput({
    required this.ipAddress,
    required this.port,
    required this.pin,
    required this.useTls,
  });

  final String ipAddress;
  final int port;
  final String pin;
  final bool useTls;
}

/// Bottom sheet modal for entering PC IP address (fallback) and 6-digit pairing PIN.
class PairingBottomSheet extends StatefulWidget {
  const PairingBottomSheet({
    super.key,
    this.initialIp = '',
    this.initialPort = AppConstants.defaultWsPort,
    this.initialUseTls = true,
    this.lockTargetAddress = false,
    this.pcTitle,
  });

  final String initialIp;
  final int initialPort;
  final bool initialUseTls;
  final bool lockTargetAddress;
  final String? pcTitle;

  static Future<PairingFormInput?> show(
    BuildContext context, {
    String initialIp = '',
    int initialPort = AppConstants.defaultWsPort,
    bool initialUseTls = true,
    bool lockTargetAddress = false,
    String? pcTitle,
  }) {
    return showModalBottomSheet<PairingFormInput>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCharcoal,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PairingBottomSheet(
        initialIp: initialIp,
        initialPort: initialPort,
        initialUseTls: initialUseTls,
        lockTargetAddress: lockTargetAddress,
        pcTitle: pcTitle,
      ),
    );
  }

  @override
  State<PairingBottomSheet> createState() => _PairingBottomSheetState();
}

class _PairingBottomSheetState extends State<PairingBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  final TextEditingController _pinController = TextEditingController();
  late bool _useTls;

  @override
  void initState() {
    super.initState();
    _ipController = TextEditingController(text: widget.initialIp);
    _portController = TextEditingController(text: widget.initialPort.toString());
    _useTls = widget.initialUseTls;
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String? _validateIpv4(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return 'Enter your Windows PC IPv4 address';
    final parts = value.split('.');
    if (parts.length != 4) return 'Enter a valid IPv4 (e.g. 192.168.1.100)';
    for (final part in parts) {
      final num? octet = int.tryParse(part);
      if (octet == null || octet < 0 || octet > 255) {
        return 'Enter a valid IPv4 (e.g. 192.168.1.100)';
      }
    }
    return null;
  }

  String? _validatePort(String? raw) {
    final parsed = int.tryParse((raw ?? '').trim());
    if (parsed == null || parsed < 1024 || parsed > 65535) {
      return 'Port 1024-65535';
    }
    return null;
  }

  String? _validatePin(String? raw) {
    final clean = (raw ?? '').trim();
    if (!RegExp(r'^\d{6}$').hasMatch(clean)) {
      return 'Enter the 6-digit PIN shown on your Windows server';
    }
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      PairingFormInput(
        ipAddress: _ipController.text.trim(),
        port: int.parse(_portController.text.trim()),
        pin: _pinController.text.trim(),
        useTls: _useTls,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.pcTitle != null
                    ? 'Pair with ${widget.pcTitle}'
                    : 'Connect & Pair PC',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Enter the PC IPv4 from your Windows server console and the 6-digit Pairing PIN.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _ipController,
                      readOnly: widget.lockTargetAddress,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'PC IPv4 Address',
                        hintText: '192.168.1.100',
                      ),
                      validator: _validateIpv4,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _portController,
                      readOnly: widget.lockTargetAddress,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        hintText: '8765',
                      ),
                      validator: _validatePort,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: '6-Digit Pairing PIN',
                  hintText: '850664',
                  counterText: '',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                validator: _validatePin,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Encrypted TLS (wss://)'),
                subtitle: const Text(
                  'Recommended for local Wi-Fi security',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                value: _useTls,
                onChanged: widget.lockTargetAddress
                    ? null
                    : (val) => setState(() => _useTls = val),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('Pair & Connect'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
