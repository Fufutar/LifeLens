import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'lens_persona.dart';

/// 自定义健康助手页面：修改名称、欢迎语、选择内置柔和形象或从手机相册选头像。
class PersonaPage extends StatefulWidget {
  const PersonaPage({super.key, required this.initial});

  final LensPersona initial;

  @override
  State<PersonaPage> createState() => _PersonaPageState();
}

class _PersonaPageState extends State<PersonaPage> {
  final _store = const LensPersonaStore();
  late final _name = TextEditingController(text: widget.initial.displayName);
  late final _tagline = TextEditingController(
    text: widget.initial.displayTagline,
  );
  late String _presetId = widget.initial.presetId;
  late String? _customAvatarPath = widget.initial.customAvatarPath;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _tagline.dispose();
    super.dispose();
  }

  LensPersona get _preview => LensPersona(
    name: _name.text.trim().isEmpty ? LensPersona.defaultName : _name.text.trim(),
    tagline: _tagline.text.trim().isEmpty
        ? LensPersona.defaultTagline
        : _tagline.text.trim(),
    presetId: _presetId,
    customAvatarPath: _customAvatarPath,
  );

  static const _channel = MethodChannel('cn.lifelens.lifelens/storage');

  Future<void> _pickPhoto() async {
    try {
      final savedPath = await _channel.invokeMethod<String>('pickAvatarImage');
      if (savedPath == null || savedPath.isEmpty || !mounted) return;
      setState(() => _customAvatarPath = savedPath);
    } catch (_) {
      if (mounted) showLLToast(context, '打开相册失败，请检查权限');
    }
  }

  void _resetDefaults() {
    setState(() {
      _name.text = LensPersona.defaultName;
      _tagline.text = LensPersona.defaultTagline;
      _presetId = 'moss';
      _customAvatarPath = null;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || name.runes.length > 16) {
      showLLToast(context, '助手名字需要 1–16 个字');
      return;
    }
    setState(() => _saving = true);
    final next = _preview;
    try {
      await _store.save(next);
      if (!mounted) return;
      Navigator.pop(context, next);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showLLToast(context, '保存失败，请重试');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return Scaffold(
      appBar: AppBar(
        title: const Text('助手形象'),
        actions: [
          TextButton(
            onPressed: _resetDefaults,
            style: TextButton.styleFrom(foregroundColor: LL.inkSoft),
            child: const Text('恢复默认'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(LL.gutter, 12, LL.gutter, 28),
        children: [
          // 实时预览卡片（Muse / Dots 风格居中呈现）
          LLCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              children: [
                LensAvatar(persona: preview, size: 76, showRing: true),
                const SizedBox(height: 14),
                Text(
                  preview.displayName,
                  style: LL.title.copyWith(fontSize: 20),
                ),
                const SizedBox(height: 6),
                Text(
                  preview.displayTagline,
                  textAlign: TextAlign.center,
                  style: LL.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader('选择形象'),
          LLCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final preset in lensPresets)
                      _PresetOption(
                        preset: preset,
                        selected:
                            !preview.hasCustomAvatar && _presetId == preset.id,
                        onTap: () => setState(() {
                          _presetId = preset.id;
                          _customAvatarPath = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, color: LL.line),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickPhoto,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: LL.brand,
                          side: const BorderSide(color: LL.brandSoft),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: Text(
                          preview.hasCustomAvatar ? '更换相册头像' : '从相册选一张头像',
                        ),
                      ),
                    ),
                    if (preview.hasCustomAvatar) ...[
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () =>
                            setState(() => _customAvatarPath = null),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: LL.inkSoft,
                          side: const BorderSide(color: LL.line),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('用内置形象'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader('名称与开场白'),
          LLCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _name,
                  maxLength: 16,
                  onChanged: (_) => setState(() {}),
                  style: LL.body,
                  decoration: const InputDecoration(
                    labelText: '助手名字',
                    hintText: LensPersona.defaultName,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _tagline,
                  maxLength: 48,
                  maxLines: 2,
                  minLines: 1,
                  onChanged: (_) => setState(() {}),
                  style: LL.body,
                  decoration: const InputDecoration(
                    labelText: '欢迎语',
                    hintText: LensPersona.defaultTagline,
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('保存形象设置'),
          ),
        ],
      ),
    );
  }
}

class _PresetOption extends StatelessWidget {
  const _PresetOption({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final LensPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? preset.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: LensAvatar(
            persona: LensPersona(presetId: preset.id),
            size: 42,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          preset.label.substring(0, 2),
          style: TextStyle(
            fontSize: 11,
            color: selected ? preset.primary : LL.inkFaint,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}
