import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/local_store.dart';

class Channel {
  Channel(this.id, Map v)
      : name = '${v['name'] ?? ''}',
        description = '${v['description'] ?? ''}',
        ownerUid = '${v['ownerUid'] ?? ''}',
        followers = (v['followers'] as num?)?.toInt() ?? 0,
        lastText = '${v['lastText'] ?? ''}',
        lastAt = ((v['lastAt'] ?? v['createdAt']) as num?)?.toInt() ?? 0;

  final String id, name, description, ownerUid, lastText;
  final int followers, lastAt;
}

class ChannelsState {
  const ChannelsState({
    this.all,
    this.mine = const {},
    this.error = false,
  });

  /// null يعني أن التحميل لم ينته
  final List<Channel>? all;
  final Set<String> mine;
  final bool error;
}

/// قائمة القنوات ومتابعاتي (نظام الدردشة فقط)
class ChannelsCubit extends Cubit<ChannelsState> {
  ChannelsCubit() : super(const ChannelsState()) {
    load();
  }

  final uid = FirebaseAuth.instance.currentUser!.uid;
  DatabaseReference get _db => FirebaseDatabase.instance.ref();
  StreamSubscription? _allSub, _mineSub;
  List<Channel>? _all;
  Set<String> _mine = {};

  void load() {
    _allSub?.cancel();
    _mineSub?.cancel();
    emit(ChannelsState(all: _all, mine: _mine));
    _allSub = _db.child('channels').onSaved.listen((e) {
      final v = e.snapshot.value;
      _all = [
        if (v is Map)
          for (final entry in v.entries)
            if (entry.value is Map)
              Channel('${entry.key}', entry.value as Map),
      ]..sort((a, b) => b.lastAt.compareTo(a.lastAt));
      emit(ChannelsState(all: _all, mine: _mine));
    }, onError: _fail);
    _mineSub = _db.child('user_channels/$uid').onSaved.listen((e) {
      final v = e.snapshot.value;
      _mine = v is Map ? v.keys.map((k) => '$k').toSet() : <String>{};
      emit(ChannelsState(all: _all, mine: _mine));
    }, onError: _fail);
  }

  void _fail(Object _) =>
      emit(ChannelsState(all: _all, mine: _mine, error: true));

  Future<void> create(String name, String description) {
    final id = _db.child('channels').push().key!;
    return _db.update({
      'channels/$id': {
        'name': name,
        'description': description,
        'ownerUid': uid,
        'followers': 0,
        'createdAt': ServerValue.timestamp,
      },
      'user_channels/$uid/$id': true,
    });
  }

  Future<void> setFollow(String id, bool follow) => _db.update({
        'channel_followers/$id/$uid': follow ? true : null,
        'user_channels/$uid/$id': follow ? true : null,
        'channels/$id/followers': ServerValue.increment(follow ? 1 : -1),
      });

  Future<void> delete(String id) => _db.update({
        'channels/$id': null,
        'channel_posts/$id': null,
        'channel_followers/$id': null,
        'channel_reactions/$id': null,
        'user_channels/$uid/$id': null,
      });

  @override
  Future<void> close() {
    _allSub?.cancel();
    _mineSub?.cancel();
    return super.close();
  }
}
