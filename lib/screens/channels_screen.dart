import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/channels/channel_cubit.dart';
import '../blocs/channels/channels_cubit.dart';

const _blue = Color(0xFF1E5A99);
const _emojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

String _time(int ms) {
  if (ms == 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final n = DateTime.now();
  String two(int x) => x.toString().padLeft(2, '0');
  final sameDay = d.year == n.year && d.month == n.month && d.day == n.day;
  return sameDay
      ? '${two(d.hour)}:${two(d.minute)}'
      : '${d.year}/${two(d.month)}/${two(d.day)}';
}

/// ينفذ العملية ويُظهر رسالة عند الفشل
Future<bool> _run(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } catch (_) {
    messenger.showSnackBar(
        const SnackBar(content: Text('تعذر تنفيذ العملية، حاول مرة أخرى')));
    return false;
  }
}

Future<bool> _confirm(BuildContext context, String title) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(title),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('تأكيد')),
          ],
        ),
      ),
    ) ??
    false;

class _Avatar extends StatelessWidget {
  const _Avatar(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        width: 50,
        height: 50,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF3B8BD9), _blue],
          ),
        ),
        child: Text(
          name.isEmpty ? '#' : String.fromCharCode(name.runes.first),
          style: const TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.text, {this.onRetry});
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: _blue),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (onRetry != null)
            TextButton(
                onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ]),
      );
}

class ChannelsScreen extends StatelessWidget {
  const ChannelsScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => ChannelsCubit(),
        child: const _ChannelsView(),
      );
}

class _ChannelsView extends StatefulWidget {
  const _ChannelsView();

  @override
  State<_ChannelsView> createState() => _ChannelsViewState();
}

class _ChannelsViewState extends State<_ChannelsView> {
  String _query = '';

  void _open(Channel c) {
    final cubit = context.read<ChannelsCubit>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: _ChannelPage(c.id),
        ),
      ),
    );
  }

  Future<void> _create() async {
    final cubit = context.read<ChannelsCubit>();
    final name = TextEditingController();
    final about = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              autofocus: true,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'اسم القناة'),
            ),
            TextField(
              controller: about,
              maxLength: 200,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'الوصف'),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (name.text.trim().isNotEmpty) Navigator.pop(c, true);
                },
                child: const Text('إنشاء القناة'),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok == true && mounted) {
      await _run(context,
          () => cubit.create(name.text.trim(), about.text.trim()));
    }
  }

  BoxDecoration _soft() {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: scheme.surfaceContainerHighest.withOpacity(0.45),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: scheme.outlineVariant.withOpacity(0.4)),
    );
  }

  Widget _followButton(Channel c) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          visualDensity: VisualDensity.compact,
          shape: const StadiumBorder(),
        ),
        onPressed: () => _run(context,
            () => context.read<ChannelsCubit>().setFollow(c.id, true)),
        child: const Text('متابعة'),
      );

  Widget _appear(Key key, Widget child) => TweenAnimationBuilder<double>(
        key: key,
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        builder: (_, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
              offset: Offset(0, 16 * (1 - t)), child: child),
        ),
        child: child,
      );

  Widget _tile(Channel c, ChannelsState s) {
    final joined = s.mine.contains(c.id);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return _appear(
      ValueKey('tile_${c.id}'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _open(c),
            child: Ink(
              decoration: _soft(),
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                _Avatar(c.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(
                        joined
                            ? (c.lastText.isEmpty
                                ? 'لا توجد منشورات بعد'
                                : c.lastText)
                            : '${c.followers} متابع',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                joined
                    ? Text(_time(c.lastAt),
                        style: TextStyle(fontSize: 11, color: muted))
                    : _followButton(c),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// بطاقة أفقية في قسم الاكتشاف
  Widget _discover(Channel c) => _appear(
        ValueKey('card_${c.id}'),
        Container(
          width: 150,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => _open(c),
              child: Ink(
                decoration: _soft(),
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _Avatar(c.name),
                    const SizedBox(height: 10),
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${c.followers} متابع',
                        style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 8),
                    _followButton(c),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Text(text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      );

  /// هيكل تحميل نابض بدل الدائرة
  Widget _skeleton() => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.35, end: 1),
        duration: const Duration(milliseconds: 700),
        builder: (_, t, child) => Opacity(opacity: t, child: child),
        child: Column(children: [
          for (var i = 0; i < 4; i++)
            Container(
              height: 76,
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: _soft(),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'new_channel',
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          onPressed: _create,
          icon: const Icon(Icons.add_rounded),
          label: const Text('قناة جديدة'),
        ),
        body: BlocBuilder<ChannelsCubit, ChannelsState>(
          builder: (context, s) {
            final all = s.all;
            final found = (all ?? const <Channel>[])
                .where((c) =>
                    c.name.toLowerCase().contains(_query.toLowerCase()))
                .toList();
            final mine = found.where((c) => s.mine.contains(c.id)).toList();
            final others = found
                .where((c) => !s.mine.contains(c.id))
                .toList()
              ..sort((a, b) => b.followers.compareTo(a.followers));
            return CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 130,
                  backgroundColor: const Color(0xFF071C33),
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(bottom: Radius.circular(28)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  flexibleSpace: const FlexibleSpaceBar(
                    titlePadding: EdgeInsetsDirectional.only(
                        start: 20, bottom: 14),
                    title: Text('القنوات',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900)),
                    background: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [_blue, Color(0xFF071C33)],
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: 24),
                          child: Icon(Icons.campaign_rounded,
                              size: 72, color: Colors.white24),
                        ),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'ابحث عن قناة',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        border: OutlineInputBorder(
                          borderSide: BorderSide.none,
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                    ),
                  ),
                ),
                if (all == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: s.error
                          ? _Empty(
                              Icons.cloud_off_rounded, 'تعذر تحميل القنوات',
                              onRetry: context.read<ChannelsCubit>().load)
                          : _skeleton(),
                    ),
                  )
                else ...[
                  if (mine.isNotEmpty) ...[
                    SliverToBoxAdapter(child: _header('قنواتي')),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (_, i) => _tile(mine[i], s),
                        childCount: mine.length,
                      ),
                    ),
                  ],
                  if (others.isNotEmpty) ...[
                    SliverToBoxAdapter(child: _header('اكتشف قنوات')),
                    if (_query.isEmpty)
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height:
                              150 + MediaQuery.textScalerOf(context).scale(56),
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 9),
                            itemCount: others.length,
                            itemBuilder: (_, i) => _discover(others[i]),
                          ),
                        ),
                      )
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (_, i) => _tile(others[i], s),
                          childCount: others.length,
                        ),
                      ),
                  ],
                  if (found.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: 80),
                        child:
                            _Empty(Icons.campaign_outlined, 'لا توجد قنوات'),
                      ),
                    ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ChannelPage extends StatelessWidget {
  const _ChannelPage(this.id);
  final String id;

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => ChannelCubit(id),
        child: _ChannelBody(id),
      );
}

class _ChannelBody extends StatefulWidget {
  const _ChannelBody(this.id);
  final String id;

  @override
  State<_ChannelBody> createState() => _ChannelBodyState();
}

class _ChannelBodyState extends State<_ChannelBody> {
  final _input = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final cubit = context.read<ChannelCubit>();
    final ok = await _run(context, () => cubit.publish(text));
    if (!mounted) return;
    if (ok) _input.clear();
    setState(() => _sending = false);
  }

  void _actions(ChannelPost p, bool owner) {
    final cubit = context.read<ChannelCubit>();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in _emojis)
                  IconButton(
                    onPressed: () {
                      Navigator.pop(c);
                      _run(context, () => cubit.react(p.id, e));
                    },
                    icon: Text(e, style: const TextStyle(fontSize: 24)),
                  ),
              ],
            ),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('نسخ'),
              onTap: () {
                Navigator.pop(c);
                Clipboard.setData(ClipboardData(text: p.text));
              },
            ),
            if (owner)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('حذف المنشور'),
                onTap: () async {
                  Navigator.pop(c);
                  if (await _confirm(context, 'حذف هذا المنشور؟') && mounted) {
                    await _run(context, () => cubit.deletePost(p.id));
                  }
                },
              ),
          ]),
        ),
      ),
    );
  }

  Widget _post(ChannelPost p, ChannelState s, bool owner) {
    final counts = <String, int>{};
    for (final e in (s.reactions[p.id] ?? const {}).values) {
      counts[e] = (counts[e] ?? 0) + 1;
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(p.id),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(0, 12 * (1 - t)), child: child),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        elevation: 0,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onLongPress: () => _actions(p, owner),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.text, style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final e in counts.entries)
                        ActionChip(
                          label: Text('${e.key} ${e.value}'),
                          onPressed: () => _run(
                              context,
                              () => context
                                  .read<ChannelCubit>()
                                  .react(p.id, e.key)),
                        ),
                    ]),
                  ),
                  Text(_time(p.at), style: const TextStyle(fontSize: 11)),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final channels = context.watch<ChannelsCubit>();
    final matches =
        (channels.state.all ?? []).where((c) => c.id == widget.id);
    final Channel? c = matches.isEmpty ? null : matches.first;
    final owner = c?.ownerUid == channels.uid;
    final joined = channels.state.mine.contains(widget.id);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: c == null
              ? const Text('القناة')
              : ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _Avatar(c.name),
                  title: Text(c.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${c.followers} متابع'),
                ),
          actions: [
            if (c != null)
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'about') {
                    showDialog(
                      context: context,
                      builder: (_) => Directionality(
                        textDirection: TextDirection.rtl,
                        child: AlertDialog(
                          title: Text(c.name),
                          content: Text(c.description.isEmpty
                              ? 'لا يوجد وصف'
                              : c.description),
                        ),
                      ),
                    );
                  } else if (v == 'leave') {
                    await _run(
                        context, () => channels.setFollow(c.id, false));
                  } else if (await _confirm(
                          context, 'حذف القناة وكل منشوراتها؟') &&
                      mounted) {
                    final nav = Navigator.of(context);
                    if (await _run(context, () => channels.delete(c.id))) {
                      nav.pop();
                    }
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'about', child: Text('عن القناة')),
                  if (owner)
                    const PopupMenuItem(
                        value: 'delete', child: Text('حذف القناة'))
                  else if (joined)
                    const PopupMenuItem(
                        value: 'leave', child: Text('إلغاء المتابعة')),
                ],
              ),
          ],
        ),
        body: c == null
            ? const _Empty(Icons.campaign_outlined, 'هذه القناة غير متوفرة')
            : Column(children: [
                Expanded(
                  child: BlocBuilder<ChannelCubit, ChannelState>(
                    builder: (context, s) {
                      final posts = s.posts;
                      if (posts == null) {
                        return s.error
                            ? const _Empty(Icons.cloud_off_rounded,
                                'تعذر تحميل المنشورات')
                            : const Center(
                                child: CircularProgressIndicator());
                      }
                      if (posts.isEmpty) {
                        return const _Empty(
                            Icons.campaign_outlined, 'لا توجد منشورات بعد');
                      }
                      return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: posts.length,
                        itemBuilder: (_, i) => _post(posts[i], s, owner),
                      );
                    },
                  ),
                ),
                SafeArea(
                  top: false,
                  child: owner
                      ? Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(children: [
                            Expanded(
                              child: TextField(
                                controller: _input,
                                minLines: 1,
                                maxLines: 5,
                                maxLength: 4000,
                                decoration: InputDecoration(
                                  counterText: '',
                                  hintText: 'اكتب منشوراً',
                                  filled: true,
                                  border: OutlineInputBorder(
                                    borderSide: BorderSide.none,
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              onPressed: _sending ? null : _send,
                              icon: _sending
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.send_rounded),
                            ),
                          ]),
                        )
                      : Padding(
                          padding: const EdgeInsets.all(12),
                          child: joined
                              ? const Text('المشرف فقط يمكنه النشر')
                              : SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                    onPressed: () => _run(context,
                                        () => channels.setFollow(c.id, true)),
                                    child: const Text('متابعة القناة'),
                                  ),
                                ),
                        ),
                ),
              ]),
      ),
    );
  }
}
