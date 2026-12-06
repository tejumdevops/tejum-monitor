import 'package:server_box/core/operations/activity.dart';
import 'package:server_box/data/store/stores.dart';

void recordOps(String id, OpsKind kind, OpsOutcome outcome, String action) {
  try {
    final p = Stores.setting.tejumOpsJournal;
    p.put(
      OpsEvent.append(
        p.fetch(),
        OpsEvent(DateTime.now(), id, kind, outcome, action),
      ),
    );
  } catch (_) {
    // Local activity storage failure must not change the operation result.
  }
}
