import '../../services/update_service.dart';

typedef ChatEntry = MapEntry<String, Map<String, dynamic>>;

class HomeState {
  const HomeState({
    this.tab = 0,
    this.chats,
    this.adminPinned = const [],
    this.myPins = const [],
    this.chatPins = const [],
    this.myGroups = const [],
    this.archivedIds = const {},
    this.drafts = const {},
    this.requestFrom = const {},
    this.update,
    this.updateHidden = false,
  });

  final int tab;
  // null حتى يصل أول رد من قاعدة البيانات
  final List<ChatEntry>? chats;
  final List<String> adminPinned;
  final List<String> myPins;
  final List<String> chatPins;
  final List<String> myGroups;
  final Set<String> archivedIds;
  final Map<String, String> drafts;
  final Set<String> requestFrom;
  final UpdateInfo? update;
  final bool updateHidden;

  HomeState copyWith({
    int? tab,
    List<ChatEntry>? chats,
    List<String>? adminPinned,
    List<String>? myPins,
    List<String>? chatPins,
    List<String>? myGroups,
    Set<String>? archivedIds,
    Map<String, String>? drafts,
    Set<String>? requestFrom,
    UpdateInfo? update,
    bool? updateHidden,
  }) {
    return HomeState(
      tab: tab ?? this.tab,
      chats: chats ?? this.chats,
      adminPinned: adminPinned ?? this.adminPinned,
      myPins: myPins ?? this.myPins,
      chatPins: chatPins ?? this.chatPins,
      myGroups: myGroups ?? this.myGroups,
      archivedIds: archivedIds ?? this.archivedIds,
      drafts: drafts ?? this.drafts,
      requestFrom: requestFrom ?? this.requestFrom,
      update: update ?? this.update,
      updateHidden: updateHidden ?? this.updateHidden,
    );
  }
}
