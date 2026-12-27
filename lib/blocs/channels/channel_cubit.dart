import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/local_store.dart';

class ChannelPost {
  ChannelPost(this.id, this.text, this.at);

  final String id, text;
  final int at;
}

class ChannelState {
  const ChannelState({
    this.posts,
    this.reactions = const {},
    this.error = false,
  });

  /// الأحدث أولاً، و null يعني التحميل
  final List<ChannelPost>? posts;

  /// postId ← (uid ← الإيموجي)
  final Map<String, Map<String, String>> reactions;
  final bool error;
}

class ChannelCubit extends Cubit<ChannelState> {
  ChannelCubit(this.channelId) : super(const ChannelState()) {
    _postsSub = _db.child('channel_posts/$channelId').onSaved.listen((e) {
      final v = e.snapshot.value;
      _posts = [
        if (v is Map)
          for (final entry in v.entries)
            if (entry.value is Map)
              ChannelPost(
                '${entry.key}',
                '${(entry.value as Map)['text'] ?? ''}',
                ((entry.value as Map)['at'] as num?)?.toInt() ?? 0,
              ),
      ]..sort((a, b) => b.id.compareTo(a.id));
      _emit();
    }, onError: _fail);
    _reactSub = _db.child('channel_reactions/$channelId').onSaved.listen((e) {
      final v = e.snapshot.value;
      _reactions = {
        if (v is Map)
          for (final entry in v.entries)
            if (entry.value is Map)
              '${entry.key}': (entry.value as Map)
                  .map((k, r) => MapEntry('$k', '$r')),
      };
      _emit();
    }, onError: _fail);
  }

  final String channelId;
  final uid = FirebaseAuth.instance.currentUser!.uid;
  DatabaseReference get _db => FirebaseDatabase.instance.ref();
  StreamSubscription? _postsSub, _reactSub;
  List<ChannelPost>? _posts;
  Map<String, Map<String, String>> _reactions = {};

  void _emit() => emit(ChannelState(posts: _posts, reactions: _reactions));

  void _fail(Object _) => emit(
      ChannelState(posts: _posts, reactions: _reactions, error: true));

  Future<void> publish(String text) {
    final id = _db.child('channel_posts/$channelId').push().key!;
    return _db.update({
      'channel_posts/$channelId/$id': {
        'text': text,
        'at': ServerValue.timestamp,
      },
      'channels/$channelId/lastText': text,
      'channels/$channelId/lastAt': ServerValue.timestamp,
    });
  }

  Future<void> deletePost(String postId) {
    final rest = (_posts ?? []).where((p) => p.id != postId).toList();
    return _db.update({
      'channel_posts/$channelId/$postId': null,
      'channel_reactions/$channelId/$postId': null,
      'channels/$channelId/lastText': rest.isEmpty ? null : rest.first.text,
      'channels/$channelId/lastAt': rest.isEmpty ? null : rest.first.at,
    });
  }

  /// الضغط على نفس التفاعل مرة ثانية يزيله
  Future<void> react(String postId, String emoji) {
    final same = _reactions[postId]?[uid] == emoji;
    return _db
        .child('channel_reactions/$channelId/$postId/$uid')
        .set(same ? null : emoji);
  }

  @override
  Future<void> close() {
    _postsSub?.cancel();
    _reactSub?.cancel();
    return super.close();
  }
}
