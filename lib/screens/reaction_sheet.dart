import 'package:flutter/material.dart';

/// التفاعلات السريعة كما كانت
const List<String> kQuickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

// قواعد قاعدة البيانات تقبل 8 وحدات كحد أقصى للتفاعل،
// فلا تُضف إيموجي مركّباً طويلاً مثل صور العائلة
const List<(IconData, String, String)> _groups = [
  (
    Icons.emoji_emotions_rounded,
    'وجوه',
    '😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 😉 😊 😇 🥰 😍 🤩 😘 😗 😚 😋 😛 😜 🤪 😝 '
        '🤑 🤗 🤭 🤫 🤔 🤐 🤨 😐 😑 😶 😏 😒 🙄 😬 🤥 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 '
        '🤮 🤧 🥵 🥶 🥴 😵 🤯 🤠 🥳 😎 🤓 🧐 😕 😟 🙁 😮 😯 😲 😳 🥺 😦 😧 😨 😰 '
        '😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 💩 🤡 👻 👽 🤖'
  ),
  (
    Icons.back_hand_rounded,
    'إشارات',
    '👍 👎 👌 🤌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ ✋ 🤚 🖐️ 🖖 👋 💪 🙏 '
        '👏 🙌 👐 🤲 🤝 ✊ 👊 🤛 🤜 ✍️ 💅 🤳 👀 🧠 🫡 🫶'
  ),
  (
    Icons.favorite_rounded,
    'قلوب',
    '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 💯 💢 💥 💫 '
        '💦 💤 ✅ ❌ ❓ ❗ ⚠️'
  ),
  (
    Icons.celebration_rounded,
    'احتفال',
    '🎉 🎊 🎈 🎂 🎁 🏆 🥇 🥈 🥉 ⭐ 🌟 ✨ 🔥 👑 💎 🚀 🎯 🎮 ⚽ 🏀 🎵 🎶 '
        '🎤 🎬 📸 💡 📌 💰'
  ),
  (
    Icons.local_cafe_rounded,
    'طبيعة وطعام',
    '🌹 🌸 🌺 🌻 🌴 🍀 🌙 ☀️ ⛅ 🌧️ ❄️ 🌈 🐶 🐱 🦁 🐯 🐻 🐼 🐵 🙈 🙉 🙊 '
        '🦋 🐝 🍎 🍉 🍓 🍌 🍕 🍔 🍟 🌮 🍩 🍪 🍫 ☕ 🍵 🥤'
  ),
];

/// ورقة اختيار التفاعل: الستة السريعة وزر (+) يفتح اللوحة الموسعة.
/// تعيد الإيموجي المختار أو null
Future<String?> showReactionSheet(BuildContext context, {String? selected}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ReactionSheet(selected: selected),
  );
}

class _ReactionSheet extends StatefulWidget {
  const _ReactionSheet({this.selected});

  final String? selected;

  @override
  State<_ReactionSheet> createState() => _ReactionSheetState();
}

class _ReactionSheetState extends State<_ReactionSheet> {
  bool _expanded = false;
  int _group = 0;

  Widget _emoji(String e, double size) {
    final mine = e == widget.selected;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => Navigator.pop(context, e),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(4),
        decoration: mine
            ? BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.18),
              )
            : null,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(e, style: TextStyle(fontSize: size)),
        ),
      ),
    );
  }

  Widget _plusButton() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Material(
        color: scheme.primary.withValues(alpha: _expanded ? 0.22 : 0.10),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: AnimatedRotation(
              turns: _expanded ? 0.125 : 0,
              duration: const Duration(milliseconds: 220),
              child: Icon(Icons.add_rounded, color: scheme.primary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel() {
    final scheme = Theme.of(context).colorScheme;
    final emojis = _groups[_group].$3.split(' ');
    final height = MediaQuery.of(context).size.height * 0.38;
    return SizedBox(
      height: height.clamp(180.0, 340.0),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < _groups.length; i++)
                Expanded(
                  child: IconButton(
                    tooltip: _groups[i].$2,
                    isSelected: i == _group,
                    color: i == _group
                        ? scheme.primary
                        : Theme.of(context).hintColor,
                    icon: Icon(_groups[i].$1),
                    onPressed: () => setState(() => _group = i),
                  ),
                ),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: GridView.builder(
              key: ValueKey(_group),
              padding: const EdgeInsets.only(top: 8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 52,
              ),
              itemCount: emojis.length,
              itemBuilder: (_, i) => _emoji(emojis[i], 28),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                for (final e in kQuickReactions)
                  Expanded(child: _emoji(e, 28)),
                Expanded(child: _plusButton()),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? _panel()
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
