import '../core/truce/enemies.dart';
import 'store.dart';

/// What the Old General knows about the player. It never leaves the device.
class TruceMemory {
  TruceMemory(this._store);

  static const _key = 'truce';
  final Store _store;

  late final PlayerReads reads = PlayerReads.fromJson(_store.read(_key).map);

  void save() => _store.write(_key, reads.toJson());
}
