import 'package:flutter_test/flutter_test.dart';

import 'cases/profiles.dart' as cards;
import 'cases/gedcom_roundtrip.dart' as exchange;
import 'cases/parent_selection.dart' as family;
import 'cases/concurrent_edits.dart' as store;

void main() {
  group('Profiles, search and export', cards.main);
  group('GEDCOM, GEDZIP and Strom', exchange.main);
  group('Families and tree', family.main);
  group('Projects, backup and research', store.main);
}
