import 'account_api.dart';
import 'local_store.dart';

class RemoteStore {
  const RemoteStore({required this.accounts, required this.accessToken});

  final AccountApi accounts;
  final String Function() accessToken;

  Future<StoredData?> load() => accounts.loadSnapshot(accessToken());
  Future<void> save(StoredData data) => accounts.saveSnapshot(accessToken(), data);
}
