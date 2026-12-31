// IDs in this result are scoped to one document. Only the local review can
// choose a tree target or accept a proposed person or relationship.
const scanEventTypes = {
  'BIRT',
  'DEAT',
  'RESI',
  'BAPM',
  'CHR',
  'BURI',
  'OCCU',
  'EDUC',
  'EMIG',
  'IMMI',
  'EVEN',
};
const scanLinkTypes = {'parent', 'partner', 'spouse', 'sibling'};

class ScanResult {
  ScanResult(this.people, this.links, {this.warning = ''});
  final List<ScanPerson> people;
  final List<ScanLink> links;
  final String warning;
}

class ScanPerson {
  ScanPerson(
    this.id, {
    this.given = '',
    this.surname = '',
    this.maiden = '',
    this.sex = 'U',
    this.role = '',
    this.page = '',
    this.evidence = '',
    this.uncertain = false,
    List<ScanEvent>? events,
  }) : events = events ?? [];
  final String id;
  String given, surname, maiden, sex;
  final String role;
  String page, evidence;
  final bool uncertain;
  final List<ScanEvent> events;
  String get name =>
      [given, surname].where((s) => s.trim().isNotEmpty).join(' ').trim();
  bool include = false;
  bool includeDetails = true;
  String? targetId;
}

class ScanEvent {
  ScanEvent(
    this.type, {
    this.date = '',
    this.place = '',
    this.value = '',
    this.detail = '',
    this.page = '',
    this.evidence = '',
    this.uncertain = false,
  }) : include = !uncertain;
  String type, date, place, value, detail;
  String page, evidence;
  final bool uncertain;
  bool include;
}

class ScanLink {
  ScanLink(
    this.from,
    this.to,
    this.kind, {
    this.page = '',
    this.evidence = '',
    this.date = '',
    this.uncertain = false,
  });
  String from, to;
  String kind, date;
  String page, evidence;
  final bool uncertain;
  bool include = false;
}
