import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../platform_api.dart';

class OnboardShopScreen extends ConsumerStatefulWidget {
  final VoidCallback onDone;
  const OnboardShopScreen({super.key, required this.onDone});

  @override
  ConsumerState<OnboardShopScreen> createState() => _OnboardShopScreenState();
}

class _OnboardShopScreenState extends ConsumerState<OnboardShopScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;

  // Logo picker state
  Uint8List? _logoBytes;
  String? _logoName;

  // Shop type: MOBILE | COMPUTER | BOTH
  String _shopType = 'BOTH';

  final _shopName = TextEditingController();
  final _gstin = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();
  final _address = TextEditingController();
  final _branchName = TextEditingController(text: 'Main Branch');
  final _branchCode = TextEditingController();
  final _ownerName = TextEditingController();
  final _ownerPhone = TextEditingController();
  final _ownerEmail = TextEditingController();
  final _ownerPassword = TextEditingController();

  @override
  void dispose() {
    for (final c in [
      _shopName, _gstin, _city, _pincode, _address, _branchName,
      _branchCode, _ownerName, _ownerPhone, _ownerEmail, _ownerPassword,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String _autoBranchCode() {
    final city = _city.text.trim().toUpperCase();
    final p = city.isEmpty ? 'SHOP' : city.substring(0, city.length.clamp(0, 3));
    return '${p}01';
  }

  String _generatePassword() {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final rand = DateTime.now().millisecondsSinceEpoch;
    final buf = StringBuffer();
    for (int i = 0; i < 8; i++) {
      buf.write(chars[(rand + i * 31) % chars.length]);
    }
    return buf.toString();
  }

  Future<void> _pickLogo() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final file = res?.files.firstOrNull;
    if (file == null || file.bytes == null) return;
    if (file.bytes!.length > 2 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logo must be under 2 MB')),
      );
      return;
    }
    setState(() {
      _logoBytes = file.bytes;
      _logoName = file.name;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final req = OnboardRequest(
        shopName: _shopName.text.trim(),
        shopType: _shopType,
        gstin: _gstin.text.trim().isEmpty ? null : _gstin.text.trim(),
        city: _city.text.trim(),
        pincode: _pincode.text.trim(),
        addressLine: _address.text.trim(),
        branchName: _branchName.text.trim(),
        branchCode: _branchCode.text.trim().toUpperCase(),
        ownerName: _ownerName.text.trim(),
        ownerPhone: _ownerPhone.text.trim(),
        ownerEmail:
            _ownerEmail.text.trim().isEmpty ? null : _ownerEmail.text.trim(),
        ownerPassword: _ownerPassword.text,
      );
      final api = ref.read(platformApiProvider);
      final onboard = await api.onboardShop(req);

      // Upload logo if picked
      if (_logoBytes != null && _logoName != null) {
        try {
          await api.uploadLogo(
            shopId: onboard.shop.id,
            bytes: _logoBytes!,
            filename: _logoName!,
          );
        } catch (_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Shop created but logo upload failed. You can add it later.'),
            ),
          );
        }
      }

      ref.invalidate(platformStatsProvider);
      ref.invalidate(shopsListProvider);
      if (!mounted) return;
      await _showSuccessDialog(req.ownerPhone, req.ownerPassword, req.shopName);
      if (!mounted) return;
      widget.onDone();
    } on DioException catch (e) {
      final data = e.response?.data;
      String msg = 'Failed to onboard shop.';
      if (data is Map && data['message'] is String) {
        msg = data['message'] as String;
      } else if (data is Map && data['error'] is String) {
        msg = data['error'] as String;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showSuccessDialog(
      String phone, String password, String shopName) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: Row(
          children: const [
            Icon(Icons.check_circle, color: Color(0xFF22C55E)),
            SizedBox(width: 10),
            Text('Shop onboarded!'),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$shopName has been created on a free trial. Share these credentials with the shop owner. They can change the password in Settings.',
                style: const TextStyle(fontSize: 13.5, height: 1.5),
              ),
              const SizedBox(height: 16),
              _CopyRow(label: 'Phone', value: phone),
              const SizedBox(height: 8),
              _CopyRow(label: 'Password', value: password),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Onboard a new shop',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  'Fill in the shop & owner details. We\'ll create the account on a free trial.',
                  style: TextStyle(
                      fontSize: 13, color: context.palette.muted),
                ),
                const SizedBox(height: 22),
                _SectionCard(
                  title: 'Shop Details',
                  icon: Icons.storefront_outlined,
                  children: [
                    _ShopTypeSelector(
                      value: _shopType,
                      onChanged: (v) => setState(() => _shopType = v),
                    ),
                    _LogoPickerField(
                      bytes: _logoBytes,
                      onPick: _pickLogo,
                      onClear: () => setState(() {
                        _logoBytes = null;
                        _logoName = null;
                      }),
                    ),
                    _fieldRow([
                      _field(
                        label: 'Shop name *',
                        controller: _shopName,
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Required'
                            : null,
                        hint: 'Vybix Mobile World',
                      ),
                      _field(
                        label: 'GSTIN',
                        controller: _gstin,
                        hint: '32ABCDE1234F1Z5',
                      ),
                    ]),
                    _fieldRow([
                      _field(
                        label: 'City',
                        controller: _city,
                        hint: 'Kochi',
                      ),
                      _field(
                        label: 'Pincode',
                        controller: _pincode,
                        hint: '682016',
                        keyboardType: TextInputType.number,
                      ),
                    ]),
                    _field(
                      label: 'Address line',
                      controller: _address,
                      hint: 'MG Road, near metro station',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _SectionCard(
                  title: 'Main Branch',
                  icon: Icons.account_tree_outlined,
                  children: [
                    _fieldRow([
                      _field(
                        label: 'Branch name *',
                        controller: _branchName,
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Required'
                            : null,
                      ),
                      _field(
                        label: 'Branch code *',
                        controller: _branchCode,
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Required'
                            : null,
                        hint: 'e.g. KCH01',
                        suffix: IconButton(
                          tooltip: 'Suggest code from city',
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          onPressed: () {
                            setState(() {
                              _branchCode.text = _autoBranchCode();
                            });
                          },
                        ),
                      ),
                    ]),
                  ],
                ),
                const SizedBox(height: 16),
                _SectionCard(
                  title: 'Shop Owner (first login)',
                  icon: Icons.person_outline,
                  children: [
                    _fieldRow([
                      _field(
                        label: 'Owner name *',
                        controller: _ownerName,
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? 'Required'
                            : null,
                      ),
                      _field(
                        label: 'Owner phone *',
                        controller: _ownerPhone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(12),
                        ],
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.length < 6) return 'Enter a valid phone';
                          return null;
                        },
                      ),
                    ]),
                    _fieldRow([
                      _field(
                        label: 'Email (optional)',
                        controller: _ownerEmail,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      _field(
                        label: 'Temporary password *',
                        controller: _ownerPassword,
                        validator: (v) => (v == null || v.length < 6)
                            ? 'Min 6 characters'
                            : null,
                        suffix: IconButton(
                          tooltip: 'Generate',
                          icon: const Icon(Icons.password, size: 18),
                          onPressed: () {
                            setState(() {
                              _ownerPassword.text = _generatePassword();
                            });
                          },
                        ),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.info_outline,
                            size: 14, color: context.palette.muted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            "The shop owner can reset this password from Settings after logging in.",
                            style: TextStyle(
                                fontSize: 11.5,
                                color: context.palette.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _submit,
                    icon: _loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.add_business),
                    label: Text(_loading ? 'Creating…' : 'Create shop'),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fieldRow(List<Widget> fields) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 560 || fields.length == 1) {
        return Column(
          children: [
            for (int i = 0; i < fields.length; i++) ...[
              fields[i],
              if (i < fields.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < fields.length; i++) ...[
            Expanded(child: fields[i]),
            if (i < fields.length - 1) const SizedBox(width: 14),
          ],
        ],
      );
    });
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    String? hint,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    Widget? suffix,
  }) {
    return Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.palette.muted,
              )),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            validator: validator,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            decoration: InputDecoration(
              hintText: hint,
              suffixIcon: suffix,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: VybixColors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon,
                      size: 17, color: VybixColors.primary),
                ),
                const SizedBox(width: 10),
                Text(title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 16),
            for (int i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1) const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShopTypeSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _ShopTypeSelector({required this.value, required this.onChanged});

  static const _options = <({String value, String label, IconData icon})>[
    (value: 'MOBILE', label: 'Mobile Shop', icon: Icons.smartphone),
    (value: 'COMPUTER', label: 'Computer Shop', icon: Icons.laptop_mac),
    (value: 'BOTH', label: 'Mobile & Computer', icon: Icons.devices_other),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What does this shop sell? *',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.muted,
            )),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, c) {
          final stack = c.maxWidth < 520;
          final cards = <Widget>[
            for (final o in _options)
              Expanded(
                child: _ShopTypeCard(
                  label: o.label,
                  icon: o.icon,
                  selected: value == o.value,
                  onTap: () => onChanged(o.value),
                ),
              ),
          ];
          if (stack) {
            return Column(
              children: [
                for (final o in _options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ShopTypeCard(
                      label: o.label,
                      icon: o.icon,
                      selected: value == o.value,
                      onTap: () => onChanged(o.value),
                    ),
                  ),
              ],
            );
          }
          return Row(children: [
            for (int i = 0; i < cards.length; i++) ...[
              cards[i],
              if (i < cards.length - 1) const SizedBox(width: 10),
            ],
          ]);
        }),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.info_outline, size: 14, color: palette.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Affects default product categories and dashboard emphasis. Can be changed later.',
                style: TextStyle(fontSize: 11.5, color: palette.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ShopTypeCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _ShopTypeCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: selected
          ? VybixColors.primary.withValues(alpha: 0.12)
          : palette.surface2,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? VybixColors.primary : palette.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(colors: [
                          VybixColors.primary,
                          VybixColors.accent,
                        ])
                      : null,
                  color: selected ? null : palette.surface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: selected ? Colors.transparent : palette.border),
                ),
                child: Icon(icon,
                    size: 18,
                    color:
                        selected ? Colors.white : palette.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? VybixColors.primary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? VybixColors.primary : Colors.transparent,
                  border: Border.all(
                    color: selected ? VybixColors.primary : palette.border,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check,
                        size: 12, color: Colors.white)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoPickerField extends StatelessWidget {
  final Uint8List? bytes;
  final VoidCallback onPick;
  final VoidCallback onClear;

  const _LogoPickerField({
    required this.bytes,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Shop logo (optional)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.muted,
            )),
        const SizedBox(height: 8),
        Row(
          children: [
            InkWell(
              onTap: onPick,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: palette.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: bytes == null ? palette.border : VybixColors.primary,
                    width: bytes == null ? 1 : 1.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: bytes != null
                    ? Image.memory(bytes!, fit: BoxFit.cover)
                    : Center(
                        child: Icon(Icons.add_photo_alternate_outlined,
                            size: 26, color: palette.muted),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: onPick,
                        icon: const Icon(Icons.upload, size: 16),
                        label: Text(
                            bytes == null ? 'Choose image' : 'Change image'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                        ),
                      ),
                      if (bytes != null) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: onClear,
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: 'Remove',
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'PNG, JPG or WEBP · max 2 MB · square works best',
                    style: TextStyle(fontSize: 11.5, color: palette.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CopyRow extends StatelessWidget {
  final String label;
  final String value;
  const _CopyRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.palette.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.muted,
                )),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 16),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('$label copied'),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 1),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
