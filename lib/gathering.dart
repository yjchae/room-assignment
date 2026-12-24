/// 집회·신청 모델과 회비 계산. 신청 웹과 관리자 앱이 같은 코드를 쓴다 —
/// 웹 빌드에도 들어가므로 dart:io / flutter 를 import 하지 않는다.
library;

import 'dart:math' as math;

import 'models.dart'
    show FieldSpec, FreeScope, fieldOn, fieldSpecsFromJson, fieldSpecsToJson;

/// 나이 구분. 기본 다섯([values])에 집회마다 구분을 더할 수 있다 ([FeeRule.groups], PLAN_GATHERING §27.3).
/// [name] 은 금액 맵·JSON 의 키(id)라 한 번 정하면 안 바뀐다. 같은지는 [name] 으로만 본다 —
/// 이름([label])을 고친 구분도 같은 구분이다.
class AgeGroup {
  const AgeGroup(this.name, this.label);

  /// id. 기본 구분은 'adult' 같은 영어 이름, 더한 구분은 `c` + 무작위 6자 ([newId]).
  final String name;
  final String label;

  static const adult = AgeGroup('adult', '성인');
  static const youth = AgeGroup('youth', '중고등');
  static const child = AgeGroup('child', '초등');
  static const kinder = AgeGroup('kinder', '유치');
  static const infant = AgeGroup('infant', '영유아');

  /// 기본 구분 (표 순서). 집회의 구분은 [FeeRule.groups] 로 읽는다.
  static const values = [adult, youth, child, kinder, infant];

  /// 기본 다섯 중 하나인가.
  bool get isBuiltIn => values.contains(this);

  /// 더하는 구분의 새 id.
  static String newId() =>
      'c${List.generate(6, (_) => _rand.nextInt(36).toRadixString(36)).join()}';

  AgeGroup withLabel(String label) => AgeGroup(name, label);

  @override
  bool operator ==(Object other) => other is AgeGroup && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'AgeGroup($name, $label)';
}

/// 사전등록 할인 한 구간. 집회 시작 [fromDays]일 전 ~ [toDays]일 전(양 끝 포함)에
/// 신청하면 [pct]% 할인. fromDays ≥ toDays.
typedef EarlyDiscount = ({int fromDays, int toDays, int pct});

class FeeRule {
  FeeRule({
    List<AgeGroup>? groups,
    Map<AgeGroup, int>? full,
    Map<AgeGroup, int>? perNight,
    Map<AgeGroup, int>? dayOnly,
    Map<AgeGroup, int>? minAge,
    this.perRegistration = 0,
    this.fullDiscountPct = 0,
    List<EarlyDiscount>? early,
    List<DateTime>? freeDays,
    Map<DateTime, Map<AgeGroup, int>>? dayPrices,
    this.lodgingSeparate = false,
    Map<AgeGroup, int>? lodging,
  }) : groups = groups == null || groups.isEmpty
           ? [...AgeGroup.values]
           : groups,
       full = full ?? {},
       lodging = lodging ?? {},
       perNight = perNight ?? {},
       dayOnly = dayOnly ?? {},
       minAge = minAge ?? {...defaultMinAge},
       early = early ?? [],
       freeDays = freeDays ?? [],
       dayPrices = dayPrices ?? {};

  /// 이 집회의 나이 구분 (회비표 순서). 기본 = [AgeGroup.values]. 최소 1개 (§27.3).
  /// 금액 맵·[minAge] 는 여기 있는 구분만 읽고 쓴다 — 구분을 빼면 그 금액은 저장 때 떨어진다.
  /// 이름은 여기 든 [AgeGroup.label] 이 맞다 ([labelOf]).
  List<AgeGroup> groups;

  /// 전체 참석 정액. 키가 없으면 1박당 × 전체 박수.
  Map<AgeGroup, int> full;

  /// 부분 참석 1박당. 키가 없으면 0원.
  Map<AgeGroup, int> perNight;

  /// 당일(무박). 키가 없으면 0원. 날짜마다 바꾼 금액은 [dayPrices], 읽기는 [dayPriceOn].
  Map<AgeGroup, int> dayOnly;

  /// 구분이 시작되는 연 나이 (집회 연도 − 출생연도). 읽기는 [startAge].
  Map<AgeGroup, int> minAge;

  /// 신청 1건(가족·그룹)당 더하는 금액.
  int perRegistration;

  /// 전체 참석자 1인 금액에 적용하는 할인율(%).
  int fullDiscountPct;

  /// 사전등록 할인. 신청일이 집회 시작 며칠 전인지로 본다. 구간이 겹치면 큰 쪽 하나만.
  List<EarlyDiscount> early;

  /// 당일 무료인 날. 이 날 하루만 당일로 오면 당일 금액을 받지 않는다.
  /// 이 날을 끼고 1박이라도 묵으면 보통 금액 그대로다 ([quote]).
  List<DateTime> freeDays;
  bool isFreeDay(DateTime d) => freeDays.any((f) => _day(f) == _day(d));

  /// 날짜별 당일 금액 (PLAN_GATHERING §27.1). 그 날 하루 참가 금액을 구분별로 바꾼다 —
  /// 구분 키가 없으면 [dayOnly] 그대로. 무료 날([freeDays])이 이긴다. 읽기는 [dayPriceOn].
  /// ponytail: 당일 금액만 바꾼다. 1박당 금액까지 날짜별로 바꾸려면 nightPrices 를 같은 모양으로 더한다.
  Map<DateTime, Map<AgeGroup, int>> dayPrices;

  /// [d] 날에 금액을 지정해 둔 구분별 금액. 없으면 null.
  Map<AgeGroup, int>? pricesOn(DateTime d) {
    for (final e in dayPrices.entries) {
      if (_day(e.key) == _day(d)) return e.value;
    }
    return null;
  }

  /// [d] 날 하루 참가(당일) 금액 [g]. 무료 날 → 0원 · 그 날 지정 금액 · 없으면 [dayOnly].
  /// 보통 집회의 당일·숙박비 별도의 하루 참가 금액은 모두 이것으로 센다.
  int dayPriceOn(AgeGroup g, DateTime d) =>
      isFreeDay(d) ? 0 : pricesOn(d)?[g] ?? dayOnly[g] ?? 0;

  /// 숙박비 별도 (PLAN_GATHERING §20). 켜면 참가비(전체 참석 · 하루 참가)와 숙박비(1박)를 따로 받고,
  /// 신청서에서 숙박할 밤을 따로 고른다. 기본은 꺼짐 — 기존 집회도 켤 수 있다 (§22).
  bool lodgingSeparate;

  /// 숙박 1박 [구분]. 숙박비 별도일 때만 쓴다. 키가 없으면 0원.
  Map<AgeGroup, int> lodging;

  /// 기본 구분의 시작 나이. 키가 [AgeGroup] 이라(== 를 덮어씀) const 맵이 될 수 없다.
  static final Map<AgeGroup, int> defaultMinAge = Map.unmodifiable({
    AgeGroup.adult: 19,
    AgeGroup.youth: 13,
    AgeGroup.child: 7,
    AgeGroup.kinder: 4,
    AgeGroup.infant: 0,
  });

  /// [g] 가 시작되는 나이. 비었으면 기본 구분은 [defaultMinAge], 더한 구분은 0.
  int startAge(AgeGroup g) => minAge[g] ?? defaultMinAge[g] ?? 0;

  /// [g] 의 이 집회 이름 ([groups] 에 든 이름). 없는 구분이면 [g] 의 이름 그대로.
  String labelOf(AgeGroup g) =>
      groups.firstWhere((x) => x == g, orElse: () => g).label;

  /// 구분을 하나 더한다 (새 id, 표 맨 끝). 만든 구분을 돌려준다.
  AgeGroup addGroup(String label, int startAge) {
    var id = AgeGroup.newId();
    while (groups.any((g) => g.name == id)) {
      id = AgeGroup.newId();
    }
    final g = AgeGroup(id, label);
    groups.add(g);
    minAge[g] = startAge;
    return g;
  }

  /// [g] 를 뺀다 — 그 구분의 금액·시작 나이도 같이 지운다. 마지막 하나는 빼지 않는다 (false).
  bool removeGroup(AgeGroup g) {
    if (groups.length <= 1 || !groups.contains(g)) return false;
    groups.remove(g);
    for (final m in [
      full,
      perNight,
      dayOnly,
      minAge,
      lodging,
      ...dayPrices.values,
    ]) {
      m.remove(g);
    }
    dayPrices.removeWhere((_, m) => m.isEmpty);
    return true;
  }

  /// 연 나이 → 구분. [groups] 중 시작 나이가 높은 구분부터 보고 처음 걸리는 것(같으면 표 앞쪽).
  /// 어디에도 안 걸리면(출생연도 오타로 음수 등) 시작 나이가 가장 낮은 구분 — 기본 구분이면 영유아.
  AgeGroup groupOf(int age) {
    AgeGroup? hit, lowest;
    for (final g in groups) {
      final a = startAge(g);
      if (a <= age && (hit == null || a > startAge(hit))) hit = g;
      if (lowest == null || a < startAge(lowest)) lowest = g;
    }
    return hit ?? lowest ?? AgeGroup.infant;
  }

  /// 출생연도를 모르는 사람(0 = 운영자가 안 받거나 비움)의 구분 = 성인. 성인을 지웠으면 19세가 걸리는 구분.
  /// 시작 나이가 가장 높은 구분으로 보내면 '장년 60세~' 를 더하는 순간 모름이 전부 장년 금액이 된다 (§27.3).
  AgeGroup get unknownGroup => groups.contains(AgeGroup.adult)
      ? AgeGroup.adult
      : groupOf(defaultMinAge[AgeGroup.adult]!);

  /// [year] 집회에서 [birthYear] 생의 구분. 0 이하(모름)면 [unknownGroup]. 회비 계산은 모두 이것으로.
  AgeGroup groupOfBirth(int birthYear, int year) =>
      birthYear <= 0 ? unknownGroup : groupOf(year - birthYear);

  /// [start] 에 시작하는 집회에 [on] 날짜에 신청했을 때의 사전등록 할인율.
  int earlyPctOn(DateTime on, DateTime start) {
    final d = _nights(_day(on), _day(start));
    return early
        .where((e) => d <= e.fromDays && d >= e.toDays)
        .fold(0, (m, e) => math.max(m, e.pct));
  }

  /// 전체 참석자가 내는 금액 ([nights]박 집회, 전체참석 할인 반영). 정액이 비었으면
  /// 숙박비 별도 = 하루 참가 × 일수, 아니면 1박당 × 박수(하루짜리는 당일 금액).
  /// 날짜별 당일 금액([dayPrices])은 보지 않는다 — 전체 참석 금액은 그대로다 (§27.1).
  /// [quote] 와 신청 웹 회비표가 같이 쓴다.
  int fullPrice(AgeGroup g, int nights) {
    final base =
        full[g] ??
        (lodgingSeparate
            ? (dayOnly[g] ?? 0) * (nights + 1)
            : nights > 0
            ? (perNight[g] ?? 0) * nights
            : (dayOnly[g] ?? 0));
    return base * (100 - fullDiscountPct.clamp(0, 100)) ~/ 100;
  }

  /// 받는 돈이 하나도 없다 (모든 금액이 0 이거나 비어 있음). 신청 웹에서 회비·계좌를 숨긴다.
  /// 숙박비 별도면 쓰지 않는 1박당(perNight) 대신 숙박비(lodging)를 본다. 날짜별 당일 금액도 본다.
  /// ponytail: 기간 밖·일정 없는 날의 dayPrices 도 센다(날짜를 모르는 게터라). 그런 값만 남은 0원 집회는
  ///           무료로 안 보인다 — 문제가 되면 집회 설정 저장 때 기간 밖 dayPrices 를 지운다.
  bool get isFree => [
    for (final m in [
      full,
      lodgingSeparate ? lodging : perNight,
      dayOnly,
      ...dayPrices.values,
    ])
      ..._inGroups(m).values,
    perRegistration,
  ].every((v) => v == 0);

  /// [m] 에서 [groups] 에 있는 구분만 (원래 순서 그대로).
  Map<AgeGroup, int> _inGroups(Map<AgeGroup, int> m) => {
    for (final e in m.entries)
      if (groups.contains(e.key)) e.key: e.value,
  };

  /// 구분 목록이 기본과 같다 (id·이름·순서). 같으면 JSON 에 `groups` 를 쓰지 않는다.
  bool get _defaultGroups =>
      groups.length == AgeGroup.values.length &&
      [
        for (var i = 0; i < groups.length; i++)
          groups[i].name == AgeGroup.values[i].name &&
              groups[i].label == AgeGroup.values[i].label,
      ].every((b) => b);

  Map<String, dynamic> toJson() {
    final prices = {
      for (final e in dayPrices.entries)
        if (_inGroups(e.value).isNotEmpty)
          ymd(e.key): _groupsOut(_inGroups(e.value)),
    };
    return {
      // 기본과 다를 때만 쓴다 — 구분을 안 바꾼 집회는 회비 JSON 이 예전 그대로다 (§27.3).
      if (!_defaultGroups)
        'groups': [
          for (final g in groups) {'id': g.name, 'label': g.label},
        ],
      'full': _groupsOut(_inGroups(full)),
      'perNight': _groupsOut(_inGroups(perNight)),
      'dayOnly': _groupsOut(_inGroups(dayOnly)),
      'minAge': _groupsOut(_inGroups(minAge)),
      'perRegistration': perRegistration,
      'fullDiscountPct': fullDiscountPct,
      'early': [
        for (final e in early)
          {'fromDays': e.fromDays, 'toDays': e.toDays, 'pct': e.pct},
      ],
      'freeDays': [for (final d in freeDays) ymd(d)],
      // 값이 있을 때만 쓴다 (§27.1).
      if (prices.isNotEmpty) 'dayPrices': prices,
      // 켰을 때만 쓴다 — 끈 집회는 열고 저장해도 회비 JSON 이 예전 그대로다 (§22).
      if (lodgingSeparate) 'lodgingSeparate': true,
      if (_inGroups(lodging).isNotEmpty)
        'lodging': _groupsOut(_inGroups(lodging)),
    };
  }

  factory FeeRule.fromJson(Object? json) {
    final j = json is Map ? json : const {};
    final groups = _groupListIn(j['groups']);
    final ages = _groupsIn(j['minAge'], groups);
    final prices = <DateTime, Map<AgeGroup, int>>{};
    if (j['dayPrices'] is Map) {
      for (final e in (j['dayPrices'] as Map).entries) {
        final d = _date(e.key), m = _groupsIn(e.value, groups);
        if (d != null && m.isNotEmpty) prices[d] = m;
      }
    }
    return FeeRule(
      groups: groups,
      full: _groupsIn(j['full'], groups),
      perNight: _groupsIn(j['perNight'], groups),
      dayOnly: _groupsIn(j['dayOnly'], groups),
      // 구분마다 채운다 — 기본 구분은 기본 나이, 더한 구분인데 비었으면 0.
      minAge: {for (final g in groups) g: ages[g] ?? defaultMinAge[g] ?? 0},
      perRegistration: _int(j['perRegistration']),
      fullDiscountPct: _int(j['fullDiscountPct']),
      early: [
        for (final e in (j['early'] is List ? j['early'] as List : []))
          if (e is Map)
            (
              fromDays: _int(e['fromDays']),
              toDays: _int(e['toDays']),
              pct: _int(e['pct']),
            ),
      ],
      freeDays: [
        for (final d in (j['freeDays'] is List ? j['freeDays'] as List : []))
          ?_date(d),
      ],
      dayPrices: prices,
      lodgingSeparate: j['lodgingSeparate'] == true,
      lodging: _groupsIn(j['lodging'], groups),
    );
  }
}

/// 신청서의 참석자 한 명. 일정은 [daysIn] 으로 읽는다.
class Person {
  Person({
    String? id,
    required this.name,
    required this.gender,
    required this.birthYear,
    this.relation = '본인',
    this.days,
    this.checkIn,
    this.checkOut,
    this.phone,
    this.cell,
    String? zone,
    this.minister = false,
    this.staff = false,
    this.church,
    this.stays,
    Map<String, String>? extra,
  }) : id = id ?? newPersonId(),
       extra = extra ?? {},
       _zone = zone?.toUpperCase();

  /// 신청 웹에서 만들어져 관리자 앱의 참석자 id 로 그대로 이어진다.
  String id;
  String name;
  String gender; // 'M' | 'F' | '' (운영자가 성별 칸을 뺌)
  int birthYear;
  String relation;

  /// 참석하는 날 (신청 웹의 날짜 체크). null = 전체 참석.
  List<DateTime>? days;

  /// 숙박하는 밤 (그 밤이 시작되는 날짜). 숙박비 별도 집회의 신청서에서 따로 고른다.
  /// null = 고르지 않음(예전 신청·숙박비 별도가 아닌 집회) → 이어서 고른 날 사이를 숙박으로 본다.
  List<DateTime>? stays;

  /// 예전 신청서 형식(도착일~출발일). [days] 가 없을 때만 본다. null 이면 집회 시작일/종료일.
  DateTime? checkIn, checkOut;
  String? phone, cell;

  /// 존. 신청 웹에서 'a존'으로 써도 'A존'으로 저장·표시한다 (예전에 소문자로 들어온 신청도 읽을 때).
  String? get zone => _zone;
  set zone(String? v) => _zone = v?.toUpperCase();
  String? _zone;

  /// 신청서의 "사역자" 체크.
  bool minister;

  /// 신청서의 "스탭으로 신청합니다" 체크. 운영자가 담당구역을 배정할 때 본다.
  bool staff;

  /// 사역자가 섬기는 교회 이름. 사역자를 체크하면 필수.
  String? church;

  /// 사용자 정의 항목(교회·직분 등) 값.
  Map<String, String> extra;

  /// 집회 [start]~[end] 중 참석하는 날 (정렬, 기간 밖은 버린다).
  List<DateTime> daysIn(DateTime start, DateTime end) {
    final s = _day(start), e = _day(end);
    Iterable<DateTime> picked;
    if (days != null) {
      picked = days!.map(_day);
    } else {
      var from = _day(checkIn ?? s), to = _day(checkOut ?? e);
      if (from.isBefore(s)) from = s;
      if (from.isAfter(e)) from = e;
      if (to.isAfter(e)) to = e;
      if (to.isBefore(from)) to = from;
      picked = [
        for (var i = 0; i <= _nights(from, to); i++)
          from.add(Duration(days: i)),
      ];
    }
    final out = {
      for (final d in picked)
        if (!d.isBefore(s) && !d.isAfter(e)) d,
    }.toList()..sort();
    return [for (final d in out) DateTime(d.year, d.month, d.day)];
  }

  /// 집회 [start]~[end] 중 이 사람이 묵는 밤 (정렬). 숙박비 별도 집회([separate])이고 숙박을 골랐으면
  /// 고른 밤, 아니면 이어서 고른 날 사이 밤([nightsOf]). 마지막 날 밤은 집회 밖이라 버린다.
  List<DateTime> nightsIn(
    DateTime start,
    DateTime end, {
    required bool separate,
  }) {
    if (!separate || stays == null) return nightsOf(daysIn(start, end));
    final s = _day(start), e = _day(end);
    final out = {
      for (final d in stays!.map(_day))
        if (!d.isBefore(s) && d.isBefore(e)) d,
    }.toList()..sort();
    return [for (final d in out) DateTime(d.year, d.month, d.day)];
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'gender': gender,
    'birthYear': birthYear,
    'relation': relation,
    'days': days?.map(ymd).toList(),
    'checkIn': checkIn == null ? null : ymd(checkIn!),
    'checkOut': checkOut == null ? null : ymd(checkOut!),
    'phone': phone,
    'cell': cell,
    'zone': zone,
    if (minister) 'minister': true,
    if (staff) 'staff': true,
    if (church != null) 'church': church,
    if (stays != null) 'stays': stays!.map(ymd).toList(),
    'extra': extra,
  };

  factory Person.fromJson(Map j) => Person(
    id: j['id'] == null ? null : '${j['id']}',
    name: '${j['name'] ?? ''}',
    gender: switch (j['gender']) {
      'F' => 'F',
      '' => '',
      _ => 'M',
    },
    birthYear: _int(j['birthYear']),
    relation: '${j['relation'] ?? '본인'}',
    days: j['days'] is List
        ? [for (final d in j['days'] as List) ?_date(d)]
        : null,
    checkIn: _date(j['checkIn']),
    checkOut: _date(j['checkOut']),
    phone: _str(j['phone']),
    cell: _str(j['cell']),
    zone: _str(j['zone']),
    minister: j['minister'] == true,
    staff: j['staff'] == true,
    church: _str(j['church']),
    stays: j['stays'] is List
        ? [for (final d in j['stays'] as List) ?_date(d)]
        : null,
    extra: {
      if (j['extra'] is Map)
        for (final e in (j['extra'] as Map).entries) '${e.key}': '${e.value}',
    },
  );
}

class Bank {
  Bank({this.bank = '', this.account = '', this.holder = ''});
  String bank, account, holder;

  bool get isEmpty => account.trim().isEmpty;

  Map<String, dynamic> toJson() => {
    'bank': bank,
    'account': account,
    'holder': holder,
  };

  factory Bank.fromJson(Object? j) => j is Map
      ? Bank(
          bank: '${j['bank'] ?? ''}',
          account: '${j['account'] ?? ''}',
          holder: '${j['holder'] ?? ''}',
        )
      : Bank();
}

/// 집회 구분. 만들 때 정하고 나중에 바꾸지 않는다 (이미 만든 방·배정과 어긋난다).
enum GatheringKind {
  /// 신청자가 참석자가 된다. 방은 운영자가 호수로 만든다.
  gathering('집회'),

  /// 신청자가 재워 줄 가정이다. 확정하면 그 이름으로 방이 생기고,
  /// 운영자가 따로 등록한 참석자를 그 방에 배치한다.
  homestay('홈스테이');

  const GatheringKind(this.label);
  final String label;

  static GatheringKind parse(Object? s) =>
      values.asNameMap()['$s'] ?? gathering;
}

/// 홈스테이 신청서에서 수용 인원을 받는 사용자 정의 항목 이름.
/// 전용 칸을 새로 만들지 않고 이미 있는 항목 기능을 쓴다 — 값은 `people[0].extra` 에 들어간다.
const homestayCapacityField = '수용 인원';

/// 일정표 한 줄. [time] 은 '09:00' 같은 자유 문자열 — 비우면 종일 일정.
typedef ScheduleItem = ({DateTime date, String time, String title});

/// 홈스테이 신청자(가정)에게 보여 줄, 그 집에 배정된 참석자 한 명.
/// 운영자 메모(note)는 담지 않는다 — 신청자에게 보일 내용이 아니다.
/// [checkIn]~[checkOut] 은 이 집에 묵는 기간 — 기간을 나눈 사람은 이 집에 묵는 조각의 기간이다.
/// [nights] 는 중간에 빠진 밤이 있을 때만 채워진다(신청에서 날짜를 띄엄띄엄 고른 경우).
typedef AssignedGuest = ({
  String name,
  String gender,
  int age,
  String? phone,
  String? cell,
  String? zone,
  DateTime? checkIn,
  DateTime? checkOut,
  List<DateTime> nights,
});

/// 집회 설정 (서버 `gatherings` 한 행).
class Gathering {
  Gathering({
    this.id = '',
    required this.name,
    this.kind = GatheringKind.gathering,
    this.dateless = false,
    required this.start,
    required this.end,
    List<String>? themes,
    List<ScheduleItem>? schedule,
    List<DateTime>? offDays,
    this.place,
    this.address,
    this.notice,
    this.posterUrl,
    this.backgroundUrl,
    FeeRule? fee,
    Bank? bank,
    List<String>? formFields,
    Map<String, FieldSpec>? fieldSpecs,
    List<String>? hiddenFields,
    List<String>? shownFields,
    List<String>? requiredFields,
    this.open = false,
    this.deadline,
    this.ministerNoticeOn = true,
    String? ministerNotice,
    this.feeNote,
  }) : ministerNotice = ministerNotice ?? defaultMinisterNotice,
       themes = themes ?? [],
       schedule = schedule ?? [],
       offDays = offDays ?? [],
       fee = fee ?? FeeRule(),
       bank = bank ?? Bank(),
       formFields = formFields ?? [],
       fieldSpecs = fieldSpecs ?? {},
       hiddenFields = hiddenFields ?? [],
       shownFields = shownFields ?? [],
       requiredFields = requiredFields ?? [...defaultRequiredFields];

  /// 이 칸이 생기기 전 집회의 필수 항목 (서버 기본값과 같다).
  static const defaultRequiredFields = ['birthYear', 'gender'];

  /// '' = 아직 서버에 저장 안 됨.
  String id;
  String name;

  /// 집회냐 홈스테이냐. 홈스테이는 확정한 신청마다 방이 생긴다 (store.syncHomestayRooms).
  GatheringKind kind;
  bool get isHomestay => kind == GatheringKind.homestay;

  /// 날짜 없이 참가/미참가만 받는 집회. 만들 때만 정한다 (PLAN_GATHERING §25).
  /// 안쪽은 하루짜리 집회(start = end, 기준일)이고, 참가 = `Person.days` null, 미참가 = `[]`.
  /// 0박 참가자도 참석자로 가져와 방(그룹)에 배정한다 (`Store._wanted`).
  bool dateless;
  DateTime start, end;
  List<String> themes;

  /// 일정표. 기간 밖 날짜의 항목은 화면에 안 보이지만 지우지도 않는다
  /// (날짜를 잘못 바꿨다 되돌리면 그대로 살아 있게).
  List<ScheduleItem> schedule;

  /// 운영자가 정한 일정 없는 날. 신청 웹에서 부분 참석 날짜로 고를 수 없다.
  /// ponytail: 선택만 막는다 — 전체 참석·회비·숙박 계산은 그대로 시작일~종료일 전체로 센다.
  List<DateTime> offDays;
  bool isOff(DateTime d) => offDays.any((o) => _day(o) == _day(d));
  String? place, address, notice, posterUrl, backgroundUrl;
  FeeRule fee;
  Bank bank;

  /// 신청서에 나오는 사용자 정의 항목. 관리자 앱의 참석자 항목과 같은 이름.
  List<String> formFields;

  /// 추가 항목의 형식(셀렉트박스·숫자 …). 키가 없으면 텍스트 (PLAN_GATHERING §21).
  Map<String, FieldSpec> fieldSpecs;
  FieldSpec specOf(String field) => fieldSpecs[field] ?? const FieldSpec();

  /// 서버에서 읽은 행에 `field_specs` 칸이 있었다. 이때만 빈 값({})도 보낸다 — 칸이 없는
  /// DB(schema.sql 을 아직 안 돌림)에 보내면 저장이 통째로 실패하기 때문이다.
  bool _hasSpecsColumn = false;

  /// 운영자가 신청서에서 뺀 기본 항목: 'birthYear' · 'gender' · 'cell' · 'zone' · 'minister'.
  /// 출생연도를 빼면 모두 성인 금액으로 계산한다.
  List<String> hiddenFields;

  /// 기본이 '안 받음'인 기본 항목. 켠 집회에서만 신청서에 나온다 ([shownFields]).
  /// 나중에 생긴 칸을 여기 두면 이미 신청 받는 집회의 신청서가 말없이 바뀌지 않는다.
  static const optInFields = {'staff'};

  /// 운영자가 켠, 기본이 '안 받음'인 기본 항목: 'staff'.
  List<String> shownFields;

  /// 신청서에 [field] 칸이 나오는가.
  bool asks(String field) => optInFields.contains(field)
      ? shownFields.contains(field)
      : !hiddenFields.contains(field);

  /// 운영자가 필수로 정한 기본 항목. 신청서에 나오는 칸만 뜻이 있다 ([requires]).
  /// 선택 항목을 비우면 출생연도는 성인 금액, 성별은 '' = 모름으로 들어간다.
  List<String> requiredFields;

  /// 신청서에서 [field] 칸을 꼭 채워야 하는가.
  bool requires(String field) => asks(field) && requiredFields.contains(field);
  bool open;

  /// 이 날까지 신청 받는다.
  DateTime? deadline;

  static const defaultMinisterNotice =
      '사역자의 경우 추가 할인이 있을 수 있습니다. 주최 측에 문의해 주세요.';

  /// 사역자를 체크한 신청자에게 신청 완료·조회 화면에서 보여 줄 안내.
  bool ministerNoticeOn;
  String ministerNotice;

  /// 신청 웹 회비표 아래 안내 문구 (서버 `fee_note`, PLAN_GATHERING §27.2). null = 자동 문구(나이 설명 두 줄).
  /// 집회관리자(주인)·수퍼어드민만 고친다 — 서버 트리거 `_fee_note_owner` 가 다른 사람의 변경을 FORBIDDEN 으로 막는다.
  String? feeNote;

  /// 서버에서 읽은 행에 `fee_note` 칸이 있었다. [_hasSpecsColumn] 과 같은 이유로 이때만 null 도 보낸다.
  bool _hasFeeNoteColumn = false;

  /// [people] 신청에 사역자 안내를 보여 주는가 — 사역자를 체크한 사람이 있을 때만.
  bool ministerNoticeFor(Iterable<Person> people) =>
      asks('minister') &&
      ministerNoticeOn &&
      ministerNotice.trim().isNotEmpty &&
      people.any((p) => p.minister);

  int get nights => _nights(_day(start), _day(end));

  /// 신청 받는 중인가. 서버(`_assert_open`)와 같은 규칙 — 마감일 당일까지.
  bool acceptingOn(DateTime now) =>
      open && (deadline == null || !_day(now).isAfter(_day(deadline!)));

  /// 집회 기간의 날짜들 (시작일 ~ 종료일).
  List<DateTime> get days =>
      [for (var i = 0; i <= nights; i++) _day(start).add(Duration(days: i))]
          .map((d) => DateTime(d.year, d.month, d.day))
          .toList();

  /// [d] 날의 일정 (시간 순). 운영자 편집 화면과 신청 웹이 같은 순서를 본다.
  List<ScheduleItem> scheduleOn(DateTime d) => [
    for (final s in schedule)
      if (_day(s.date) == _day(d)) s,
  ]..sort((a, b) => a.time.compareTo(b.time));

  /// 집회 기간 안에 적어 둔 일정이 하나라도 있는가.
  bool get hasSchedule => days.any((d) => scheduleOn(d).isNotEmpty);

  /// 이 신청에 입금이 없는가 — 무료 집회이거나 무료 날 당일로만 오는 신청.
  /// 할인으로 0원이 된 신청은 아니다 (입금 확인 흐름 그대로).
  /// 날짜 없는 집회에서 전원 미참가인 신청도 입금이 없다 ([Quote.noPayment]).
  bool freeFor(Quote q) => fee.isFree || q.noPayment;

  Quote quoteFor(
    List<Person> people,
    DateTime appliedAt, {
    Discount discount = Discount.none,
  }) => quote(
    fee,
    start: start,
    end: end,
    people: people,
    appliedAt: appliedAt,
    discount: discount,
    dateless: dateless,
    freeFields: freeFields,
    freeScopes: {for (final f in freeFields) f: specOf(f).freeScope},
  );

  /// 체크하면 회비가 무료인 항목 이름 (예: '탈북민'). 신청서에 묻는 항목만 ([FieldSpec.free]).
  List<String> get freeFields => [
    for (final f in formFields)
      if (specOf(f).free) f,
  ];

  Gathering copy() => Gathering.fromRow({...toRow(), 'id': id});

  /// 서버에 쓰는 칸들. id 는 넣지 않는다 (insert 때 서버가 만든다).
  Map<String, dynamic> toRow() => {
    'name': name,
    'kind': kind.name,
    // 켰을 때만 쓴다 — 기존 집회 행이 그대로고, 칸이 없는 DB 에서도 기존 집회 저장이 안 깨진다.
    if (dateless) 'dateless': true,
    'themes': themes,
    'schedule': [
      for (final s in schedule)
        {'date': ymd(s.date), 'time': s.time, 'title': s.title},
    ],
    'off_days': [for (final d in offDays) ymd(d)],
    'place': place,
    'address': address,
    'notice': notice,
    'start_date': ymd(start),
    'end_date': ymd(end),
    'poster_url': posterUrl,
    'background_url': backgroundUrl,
    'fee': fee.toJson(),
    'bank': bank.toJson(),
    'form_fields': formFields,
    if (fieldSpecs.isNotEmpty || _hasSpecsColumn)
      'field_specs': fieldSpecsToJson(fieldSpecs),
    'hidden_fields': hiddenFields,
    'shown_fields': shownFields,
    'required_fields': requiredFields,
    'open': open,
    'deadline': deadline == null ? null : ymd(deadline!),
    'minister_notice_on': ministerNoticeOn,
    'minister_notice': ministerNotice,
    // 공백뿐이면 null(자동 문구)로 보낸다. 내용은 다듬지 않는다 — 바꾼 것으로 보여 트리거에 막힌다.
    if (feeNote != null || _hasFeeNoteColumn)
      'fee_note': (feeNote ?? '').trim().isEmpty ? null : feeNote,
  };

  factory Gathering.fromRow(Map r) =>
      Gathering(
          id: '${r['id'] ?? ''}',
          name: '${r['name'] ?? ''}',
          kind: GatheringKind.parse(r['kind']),
          dateless: r['dateless'] == true,
          start: _date(r['start_date']) ?? DateTime.now(),
          end: _date(r['end_date']) ?? DateTime.now(),
          schedule: _scheduleIn(r['schedule']),
          offDays: [for (final d in (r['off_days'] as List? ?? [])) ?_date(d)],
          themes: [for (final t in (r['themes'] as List? ?? [])) '$t'],
          place: _str(r['place']),
          address: _str(r['address']),
          notice: _str(r['notice']),
          posterUrl: _str(r['poster_url']),
          backgroundUrl: _str(r['background_url']),
          fee: FeeRule.fromJson(r['fee']),
          bank: Bank.fromJson(r['bank']),
          formFields: [for (final f in (r['form_fields'] as List? ?? [])) '$f'],
          fieldSpecs: fieldSpecsFromJson(r['field_specs']),
          hiddenFields: [
            for (final f in (r['hidden_fields'] as List? ?? [])) '$f',
          ],
          shownFields: [
            for (final f in (r['shown_fields'] as List? ?? [])) '$f',
          ],
          requiredFields: r['required_fields'] is List
              ? [for (final f in r['required_fields'] as List) '$f']
              : null,
          open: r['open'] == true,
          deadline: _date(r['deadline']),
          ministerNoticeOn: r['minister_notice_on'] != false,
          ministerNotice: _str(r['minister_notice']),
          feeNote: _str(r['fee_note']),
        )
        .._hasSpecsColumn = r.containsKey('field_specs')
        .._hasFeeNoteColumn = r.containsKey('fee_note');
}

enum RegStatus {
  pending('입금대기'),
  confirmed('입금확인'),
  cancelled('취소');

  const RegStatus(this.label);
  final String label;

  /// 무료 집회는 입금이 없으니 '대기' / '확정'.
  String labelFor({required bool free}) => switch (this) {
    pending when free => '대기',
    confirmed when free => '확정',
    _ => label,
  };

  static RegStatus parse(Object? s) => values.asNameMap()['$s'] ?? pending;
}

/// 신청 1건 (서버 `registrations` 한 행 또는 조회 함수 결과).
class Registration {
  Registration({
    required this.id,
    required this.gatheringId,
    required this.phone,
    required this.people,
    this.depositor,
    this.memo,
    this.quoted = 0,
    this.status = RegStatus.pending,
    this.paid = 0,
    this.paidAt,
    this.paidRef,
    this.adminMemo,
    this.discount = Discount.none,
    List<AssignedGuest>? assigned,
    required this.createdAt,
  }) : assigned = assigned ?? [];

  String id, gatheringId, phone;

  /// 운영자가 이 신청(가족·그룹 전체)에 준 지정 할인. 신청자는 못 바꾼다.
  Discount discount;
  List<Person> people;
  String? depositor, memo, adminMemo;

  /// 신청 웹이 보여준 금액 (참고용).
  int quoted;
  RegStatus status;
  int paid;
  DateTime? paidAt;

  /// 은행 내역으로 자동 확인한 근거 거래(`BankTx.ref`). null 이면 운영자가 손으로 확인한 것.
  String? paidRef;
  bool get autoPaid => paidRef != null;

  /// 홈스테이에서 이 가정에 배정된 참석자. `lookup_registration` 이 같이 돌려준다.
  /// 운영자 앱이 읽는 `registrations` 행에는 없어서 그때는 항상 비어 있다.
  List<AssignedGuest> assigned;

  /// 신청 시각 (한국 시간). 사전등록 할인 기준.
  DateTime createdAt;

  String get applicant => people.isEmpty ? '' : people.first.name;
  String get depositorName =>
      (depositor ?? '').trim().isNotEmpty ? depositor!.trim() : applicant;

  factory Registration.fromRow(Map r) => Registration(
    id: '${r['id']}',
    gatheringId: '${r['gathering_id']}',
    phone: '${r['phone'] ?? ''}',
    people: [
      for (final p in (r['people'] as List? ?? []))
        if (p is Map) Person.fromJson(p),
    ],
    depositor: _str(r['depositor']),
    memo: _str(r['memo']),
    quoted: _int(r['quoted']),
    status: RegStatus.parse(r['status']),
    paid: _int(r['paid']),
    paidAt: _date(r['paid_at']),
    paidRef: _str(r['paid_ref']),
    adminMemo: _str(r['admin_memo']),
    discount: Discount(
      pct: _int(r['discount_pct']),
      amount: _int(r['discount_amount']),
      note: _str(r['discount_note']),
    ),
    assigned: [
      for (final a in (r['assigned'] as List? ?? []))
        if (a is Map)
          (
            name: '${a['name'] ?? ''}',
            gender: '${a['gender'] ?? ''}',
            age: _int(a['age']),
            phone: _str(a['phone']),
            cell: _str(a['cell']),
            zone: _str(a['zone']),
            checkIn: _date(a['checkIn']),
            checkOut: _date(a['checkOut']),
            nights: [
              for (final n in (a['nights'] as List? ?? []))
                if (_date(n) != null) _date(n)!,
            ],
          ),
    ],
    createdAt: (DateTime.tryParse('${r['created_at']}') ?? DateTime.now())
        .toLocal(),
  );
}

// ---------------------------------------------------------------------------
// 회비 계산
// ---------------------------------------------------------------------------

class QuoteLine {
  const QuoteLine(
    this.person,
    this.group,
    this.days,
    this.full,
    this.amount, {
    this.freeDay = false,
    this.lodging = 0,
    this.stayNights,
    this.dateless = false,
    this.exemptBy,
    this.exemptScope = FreeScope.all,
  });
  final Person person;
  final AgeGroup group;

  /// 참석하는 날 (집회 기간 안, 정렬).
  final List<DateTime> days;
  final bool full;
  final int amount;

  /// 무료 날 하루만 당일로 온다 (묵는 날 없이, 당일로 오는 날이 모두 무료 날).
  final bool freeDay;

  /// 숙박비. [amount] 에 들어 있다. 숙박비 별도가 아닌 집회는 0.
  final int lodging;

  /// 참가비 = 이 사람 금액에서 숙박비를 뺀 것.
  int get participation => amount - lodging;

  /// 숙박비 별도 집회에서 묵는 밤([Person.nightsIn]). null = 숙박비 별도가 아님 → 이어진 날로 센다.
  final List<DateTime>? stayNights;
  bool get separate => stayNights != null;

  /// 날짜 없는 집회의 줄 ([Gathering.dateless]). [stay] 가 '참가' / '미참가' 가 된다.
  final bool dateless;

  /// 회비 무료 항목(예: '탈북민')에 체크해 0원이 된 사람이면 그 항목 이름 ([FieldSpec.free]).
  final String? exemptBy;
  bool get exempt => exemptBy != null;

  /// [exemptBy] 가 빼 준 범위. 참가비만·숙박비만은 숙박비 별도 줄에서만 온다 (§28.3).
  final FreeScope exemptScope;

  /// 고른 날([picked])에 내는 금액 = 회비표 요금으로 센다. 그 밤을 묵으면 1박 요금,
  /// 당일로 오면 그 날 당일 요금([FeeRule.dayPriceOn])
  /// (숙박비 별도면 참가일마다 하루 참가 + 묵는 밤마다 숙박 1박). 무료 날은 0원이고 전체 참석자도 같다 —
  /// 마지막 날처럼 묵지 않고 떠나는 날은 앞 밤 요금에 들어 있어 0원이다. 이 사람 금액([amount])을 넘지 않는다.
  /// ponytail: 1박당 금액을 비워 둔 집회는 0원으로 나온다. 정액만 쓰는 집회가 생기면 정액 ÷ 박수로 보탠다.
  int amountOn(Set<DateTime> picked, FeeRule fee) {
    final nightly = (separate ? fee.lodging : fee.perNight)[group] ?? 0;
    final visits = separate ? days : dayVisitDays(days);
    // 무료 범위가 참가비만·숙박비만이면 그 쪽은 0원으로 센다 (§28.3).
    final nightPart = exemptScope == FreeScope.lodging
        ? 0
        : nightly *
              (stayNights ?? nightsOf(days)).where(picked.contains).length;
    final dayPart = exemptScope == FreeScope.participation
        ? 0
        : visits
              .where(picked.contains)
              .fold<int>(0, (t, d) => t + fee.dayPriceOn(group, d));
    return math.min(nightPart + dayPart, amount);
  }

  /// 이 사람이 묵는 박수. 0 = 당일만.
  int get nights => stayNights?.length ?? nightsOf(days).length;

  /// "전체" / "1박" / "당일" / "1박 + 당일" / "당일(무료)".
  /// 숙박비 별도면 "전체 · 숙박 2박" / "2일 · 숙박 안 함" / "1일(무료) · 숙박 1박".
  /// 회비 무료 항목에 체크한 사람은 끝에 "(탈북민 무료)" — 오지 않는 사람(날짜 없는 집회의 미참가)은 붙이지 않는다.
  String get stay => exemptBy == null || days.isEmpty
      ? _stay
      : '$_stay($exemptBy ${exemptScope.short})';

  String get _stay {
    if (dateless) return days.isEmpty ? '미참가' : '참가';
    if (separate) {
      final attend = full ? '전체' : '${days.length}일${freeDay ? '(무료)' : ''}';
      return '$attend · ${nights > 0 ? '숙박 $nights박' : '숙박 안 함'}';
    }
    if (full) return '전체';
    final visits = dayVisits(days);
    return [
          if (nights > 0) '$nights박',
          if (visits > 0) visits == 1 ? '당일' : '당일 $visits일',
        ].join(' + ') +
        (freeDay ? '(무료)' : '');
  }
}

/// 고른 날 중 다음 날도 고른 날 = 그 밤을 묵는다.
List<DateTime> nightsOf(List<DateTime> days) {
  final set = days.map(_day).toSet();
  return [
    for (final d in days)
      if (set.contains(_day(d).add(const Duration(days: 1)))) d,
  ];
}

/// 앞뒤 날을 모두 안 고른 날 = 당일로만 오는 날.
List<DateTime> dayVisitDays(List<DateTime> days) {
  final set = days.map(_day).toSet();
  bool has(DateTime d, int off) => set.contains(d.add(Duration(days: off)));
  return [
    for (final d in set.toList()..sort())
      if (!has(d, -1) && !has(d, 1)) DateTime(d.year, d.month, d.day),
  ];
}

/// 당일로만 오는 날의 수.
int dayVisits(List<DateTime> days) => dayVisitDays(days).length;

/// 지정 할인. 운영자가 신청 1건에 비율([pct]%) 또는 금액([amount]원)으로 준다.
class Discount {
  const Discount({this.pct = 0, this.amount = 0, this.note});
  final int pct, amount;

  /// 사유. 신청자 조회 화면에도 보인다.
  final String? note;

  static const none = Discount();

  bool get isEmpty => pct <= 0 && amount <= 0;
}

class Quote {
  const Quote(
    this.lines,
    this.earlyPct,
    this.perRegistration, [
    this.discount = Discount.none,
    this.noShow = false,
    this.order = const [],
  ]);
  final List<QuoteLine> lines;
  final int earlyPct;
  final int perRegistration;
  final Discount discount;

  /// 날짜 없는 집회에서 신청 전원이 미참가. 금액·그룹당 금액이 0이고 입금이 없다.
  final bool noShow;

  /// 구분 순서 ([FeeRule.groups]). [summary] 가 이 순서로 센다. 비면 기본 구분 순서.
  final List<AgeGroup> order;

  int get subtotal => lines.fold(0, (s, l) => s + l.amount);

  /// 숙박비 별도 집회의 신청인가. 금액 표가 참가비·숙박비 합계를 나눠 보인다.
  bool get separatesLodging => lines.any((l) => l.separate);

  /// 참가비 합계 / 숙박비 합계 (할인 전). 둘을 더하면 [subtotal].
  int get participationTotal => subtotal - lodgingTotal;
  int get lodgingTotal => lines.fold(0, (s, l) => s + l.lodging);

  /// 무료 날 당일로만 오는 신청 (날짜를 아직 안 고른 사람은 빼고 본다). 입금이 없다.
  bool get freeDayOnly => _freeDayOnly(lines);

  /// 회비 무료 항목에 체크한 사람·무료 날 당일만 오는 사람뿐인 신청 ([_noCharge]).
  bool get exemptOnly =>
      lines.any((l) => l.exempt && l.days.isNotEmpty) && _noCharge(lines);

  /// 입금이 없는 신청 — 무료 날 당일만 오거나, 회비 무료 항목에 체크한 사람뿐이거나,
  /// 날짜 없는 집회에서 전원 미참가.
  bool get noPayment => _noCharge(lines) || noShow;

  /// 할인 후 금액의 원 미만을 버리도록 계산한다 (할인액 쪽이 올림).
  int get earlyDiscount => subtotal - subtotal * (100 - earlyPct) ~/ 100;

  /// 지정 할인 전 합계. 신청 웹이 저장한 금액(`quoted`)은 이것과 비교한다.
  int get beforeDiscount => subtotal - earlyDiscount + perRegistration;

  /// 지정 할인액 = 합계(그룹당 포함)의 pct% + amount. 합계보다 크게 빼지 않는다.
  int get specialDiscount {
    final b = beforeDiscount;
    return math.min(b, b - b * (100 - discount.pct) ~/ 100 + discount.amount);
  }

  int get total => beforeDiscount - specialDiscount;

  /// 고른 날에 낼 금액 — 사람별 [QuoteLine.amountOn] 합에 사전등록·지정 할인(%)을 적용한다.
  /// 그룹당 금액과 지정 할인(원)은 날짜에 속하지 않아 빼고 보지만, 신청 합계([total])는 넘지 않는다.
  int totalOn(Set<DateTime> picked, FeeRule fee) {
    final sum = lines.fold(0, (s, l) => s + l.amountOn(picked, fee));
    final off = sum * (100 - earlyPct) ~/ 100 * (100 - discount.pct) ~/ 100;
    return math.min(off, total);
  }

  /// "성인 2 · 중고등 1 · 유치 1"
  String get summary {
    final c = <AgeGroup, int>{};
    for (final l in lines) {
      c[l.group] = (c[l.group] ?? 0) + 1;
    }
    final groups = order.isEmpty ? AgeGroup.values : order;
    return [
      for (final g in groups)
        if (c[g] != null) '${g.label} ${c[g]}',
      // 순서에 없는 구분(있을 수 없지만)은 뒤에 붙인다 — 사람 수가 빠지지 않게.
      for (final e in c.entries)
        if (!groups.contains(e.key)) '${e.key.label} ${e.value}',
    ].join(' · ');
  }
}

/// 신청 합계와 내역. 신청 웹·조회·관리자 화면 전부 이것 하나를 부른다.
/// [appliedAt] = 신청일 (사전등록 할인 기준).
///
/// - 모든 날에 참석하면 전체 참석(정액), 아니면 부분 참석
///   (1박당 × 이어진 날 사이 박수 + 당일 × 앞뒤 없이 혼자 고른 날 수).
/// - 혼자 고른 날의 당일 금액은 그 날 금액([FeeRule.dayPriceOn]) — 무료 날([FeeRule.freeDays])은 0원,
///   날짜별 금액([FeeRule.dayPrices])이 있으면 그 값. 묵는 날·전체 참석 금액은 그대로 받는다.
/// - 일정은 집회 기간 안으로 잘라서 본다.
/// - 부분 참석 금액은 전체 참석자가 내는 금액을 넘지 않는다.
/// - 참석자가 없으면 그룹당 금액도 붙지 않는다 (빈 신청서에 금액이 뜨지 않게).
/// - 숙박비 별도([FeeRule.lodgingSeparate])면 [_separateLine] — 참가비 + 숙박비 (PLAN_GATHERING §20).
/// - [dateless](날짜 없는 집회)면 참가 = 하루짜리 전체 참석 금액, 미참가(`days` 빈 목록) = 0원.
///   무료 날·숙박비 별도는 보지 않고, 전원 미참가면 그룹당 금액도 없다 ([Quote.noShow], §25).
///   false 면 계산이 한 글자도 안 바뀐다.
Quote quote(
  FeeRule fee, {
  required DateTime start,
  required DateTime end,
  required List<Person> people,
  required DateTime appliedAt,
  Discount discount = Discount.none,
  bool dateless = false,
  Iterable<String> freeFields = const [],
  Map<String, FreeScope> freeScopes = const {},
}) {
  final s = _day(start);
  final e = _day(end).isBefore(s) ? s : _day(end);
  final allNights = _nights(s, e);

  // 회비 무료 항목(예: 탈북민)에 체크한 사람은 0원 — 무료 날·할인·숙박비 별도와 상관없이 (§28).
  // 숙박비 별도 집회는 범위(참가비만·숙박비만)를 고를 수 있다 (§28.3).
  // 일정·구분은 그대로 적어 두어 참석자 화면·엑셀이 평소처럼 읽는다.
  QuoteLine? exemptLine(Person p) {
    final by = freeFields.where((f) => p.extra[f] == fieldOn).firstOrNull;
    if (by == null) return null;
    // 참가비만·숙박비만 (§28.3) — 숙박비 별도 집회만. 평소 계산에서 한쪽만 0원으로.
    final scope = fee.lodgingSeparate && !dateless
        ? freeScopes[by] ?? FreeScope.all
        : FreeScope.all;
    if (scope != FreeScope.all) {
      final b = _separateLine(fee, p, s, e);
      final lodging = scope == FreeScope.participation ? b.lodging : 0;
      return QuoteLine(
        p,
        b.group,
        b.days,
        b.full,
        scope == FreeScope.participation ? b.lodging : b.participation,
        freeDay: b.freeDay,
        lodging: lodging,
        stayNights: b.stayNights,
        exemptBy: by,
        exemptScope: scope,
      );
    }
    final to = dateless ? s : e;
    final g = fee.groupOfBirth(p.birthYear, s.year);
    final days = p.daysIn(s, to);
    return QuoteLine(
      p,
      g,
      days,
      dateless ? days.isNotEmpty : days.length == _nights(s, to) + 1,
      0,
      stayNights: fee.lodgingSeparate && !dateless
          ? p.nightsIn(s, e, separate: true)
          : null,
      dateless: dateless,
      exemptBy: by,
    );
  }

  QuoteLine line(Person p) {
    if (exemptLine(p) case final x?) return x;
    if (dateless) {
      // 기간을 기준일 하루로 본다 — 저장된 end 가 어긋나 있어도 참가 = 전체 참석.
      final g = fee.groupOfBirth(p.birthYear, s.year);
      final days = p.daysIn(s, s);
      final isFull = days.isNotEmpty;
      final amount = isFull ? fee.fullPrice(g, 0) : 0;
      return QuoteLine(p, g, days, isFull, amount, dateless: true);
    }
    if (fee.lodgingSeparate) return _separateLine(fee, p, s, e);
    final g = fee.groupOfBirth(p.birthYear, s.year);
    final days = p.daysIn(s, e);

    final nightly = fee.perNight[g] ?? 0;
    final fullPrice = fee.fullPrice(g, allNights);

    final isFull = days.length == allNights + 1;
    final freeDay =
        !isFull &&
        days.isNotEmpty &&
        nightsOf(days).isEmpty &&
        days.every(fee.isFreeDay);
    final amount = isFull
        ? fullPrice
        : math.min(
            nightly * nightsOf(days).length +
                dayVisitDays(days)
                    .fold<int>(0, (t, d) => t + fee.dayPriceOn(g, d)),
            fullPrice,
          );
    return QuoteLine(p, g, days, isFull, amount, freeDay: freeDay);
  }

  final lines = people.map(line).toList();
  // 모두 무료 날 당일로만 오거나 회비 무료 항목에 체크했으면 가족당 금액도 붙이지 않는다.
  final freeOnly = _noCharge(lines);
  // 날짜 없는 집회에서 전원 미참가면 그룹당 금액도 없다.
  final noShow =
      dateless && lines.isNotEmpty && lines.every((l) => l.days.isEmpty);
  return Quote(
    lines,
    lines.isEmpty ? 0 : fee.earlyPctOn(appliedAt, s).clamp(0, 100),
    lines.isEmpty || freeOnly || noShow ? 0 : fee.perRegistration,
    lines.isEmpty
        ? Discount.none
        : Discount(
            pct: discount.pct.clamp(0, 100),
            amount: math.max(0, discount.amount),
            note: discount.note,
          ),
    noShow,
    fee.groups,
  );
}

/// 숙박비 별도 집회의 한 사람.
/// - 참가비: 모든 날 참가 = 전체 참석 정액(비우면 하루 × 일수, 전체참석 할인).
///   아니면 참가일마다 그 날 하루 참가 금액([FeeRule.dayPriceOn]: 무료 날 0원 · 날짜별 금액 · 하루 참가)의 합
///   — 전체 참석 금액을 넘지 않는다.
/// - 숙박비: 숙박 1박 × 고른 밤 수. 상한·전체참석 할인 없음.
/// 1박당(perNight) 금액은 쓰지 않는다 — 끄면 되살아나도록 지우지는 않는다.
QuoteLine _separateLine(FeeRule fee, Person p, DateTime s, DateTime e) {
  final g = fee.groupOfBirth(p.birthYear, s.year);
  final days = p.daysIn(s, e);
  final nights = p.nightsIn(s, e, separate: true);
  final allDays = _nights(s, e) + 1;

  final fullPrice = fee.fullPrice(g, allDays - 1);

  final isFull = days.length == allDays;
  final participation = isFull
      ? fullPrice
      : math.min(
          days.fold<int>(0, (t, d) => t + fee.dayPriceOn(g, d)),
          fullPrice,
        );
  final lodging = (fee.lodging[g] ?? 0) * nights.length;
  // 무료 날에만 오고 묵지도 않는다 = 낼 돈이 없다.
  final freeDay =
      !isFull && days.isNotEmpty && nights.isEmpty && days.every(fee.isFreeDay);
  return QuoteLine(
    p,
    g,
    days,
    isFull,
    participation + lodging,
    freeDay: freeDay,
    lodging: lodging,
    stayNights: nights,
  );
}

/// 내는 사람이 없다 — 모두 무료 날 당일만 오거나 회비 무료 항목에 체크했다 (날짜 안 고른 사람은 빼고 본다).
/// 무료 항목에 체크했어도 오지 않는 사람(고른 날 없음)은 무료 날처럼 '내지 않는 사람'으로 세지 않는다 —
/// 그렇지 않으면 날짜를 안 고른 사람끼리인 신청에서 가족당 금액이 빠진다.
/// 참가비만·숙박비만 무료인 사람은 실제로 0원일 때만 '내지 않는 사람'이다 (§28.3).
bool _noCharge(List<QuoteLine> lines) {
  bool waived(QuoteLine l) => l.exempt && l.amount == 0;
  return lines.any((l) => l.freeDay || (waived(l) && l.days.isNotEmpty)) &&
      lines.every((l) => l.freeDay || waived(l) || l.days.isEmpty);
}

bool _freeDayOnly(List<QuoteLine> lines) =>
    lines.any((l) => l.freeDay) &&
    lines.every((l) => l.freeDay || l.days.isEmpty);

// ---------------------------------------------------------------------------
// 표시 도우미 (두 앱 공용)
// ---------------------------------------------------------------------------

String ymd(DateTime d) => '${d.year}-${_pad2(d.month)}-${_pad2(d.day)}';

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// "10-09(금)"
String mdw(DateTime d) =>
    '${_pad2(d.month)}-${_pad2(d.day)}(${_weekdays[d.weekday - 1]})';

/// [d] 의 [n]일 전 날짜.
DateTime daysBefore(DateTime d, int n) => DateTime(d.year, d.month, d.day - n);

/// "2박3일" / "당일"
String stayLabel(int nights) => nights == 0 ? '당일' : '$nights박${nights + 1}일';

/// 415000 → "415,000원"
String won(int n) =>
    '${n < 0 ? '-' : ''}${n.abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원';

String digitsOnly(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

/// "01012345678" → "010-1234-5678". 모양이 다르면 그대로.
String fmtPhone(String p) {
  final d = digitsOnly(p);
  if (d.length == 11) {
    return '${d.substring(0, 3)}-${d.substring(3, 7)}-${d.substring(7)}';
  }
  if (d.length == 10) {
    return '${d.substring(0, 3)}-${d.substring(3, 6)}-${d.substring(6)}';
  }
  return p;
}

/// 서버와 같은 규칙: 010 등 01X 로 시작하는 10~11자리.
bool validPhone(String p) => RegExp(r'^01[0-9]{8,9}$').hasMatch(digitsOnly(p));

/// 신청 한 건에 넣을 수 있는 사람 수 (신청자 포함). 교회 단위 단체 신청까지 받는다.
/// 최종 관문은 서버의 `_check_input` — 바꾸면 supabase/schema.sql 도 같이 고친다.
const maxPeople = 200;

final _rand = math.Random.secure();

String newPersonId() =>
    List.generate(16, (_) => _rand.nextInt(36).toRadixString(36)).join();

String _pad2(int n) => n.toString().padLeft(2, '0');

/// 날짜만 남긴 UTC. 일수 계산이 서머타임 등에 흔들리지 않게 UTC 로 뺀다.
DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

int _nights(DateTime from, DateTime to) => to.difference(from).inDays;

Map<String, int> _groupsOut(Map<AgeGroup, int> m) => {
  for (final e in m.entries) e.key.name: e.value,
};

/// 금액 맵 JSON → [groups] 에 있는 구분만 (키 = id).
Map<AgeGroup, int> _groupsIn(Object? m, List<AgeGroup> groups) {
  final ids = {for (final g in groups) g.name: g};
  return {
    if (m is Map)
      for (final e in m.entries) ?ids['${e.key}']: _int(e.value),
  };
}

/// 회비 JSON 의 `groups` → 구분 목록. 없거나 비었으면 기본 다섯. id 가 비었거나 겹친 줄은 버린다.
List<AgeGroup> _groupListIn(Object? j) {
  final out = <AgeGroup>[];
  if (j is List) {
    for (final e in j) {
      if (e is! Map) continue;
      final id = '${e['id'] ?? ''}'.trim();
      if (id.isEmpty || out.any((g) => g.name == id)) continue;
      final builtIn = AgeGroup.values.where((g) => g.name == id).firstOrNull;
      final label = '${e['label'] ?? ''}';
      out.add(AgeGroup(id, label.isEmpty ? builtIn?.label ?? id : label));
    }
  }
  return out.isEmpty ? [...AgeGroup.values] : out;
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String? _str(Object? v) => v == null || '$v'.isEmpty ? null : '$v';

/// 서버의 schedule jsonb → 일정 목록. 날짜가 없거나 깨진 줄은 버린다.
List<ScheduleItem> _scheduleIn(Object? j) => [
  if (j is List)
    for (final e in j)
      if (e is Map && _date(e['date']) != null)
        (
          date: _date(e['date'])!,
          time: '${e['time'] ?? ''}',
          title: '${e['title'] ?? ''}',
        ),
];

/// "2026-10-09" → 그 날 0시(현지). 없거나 깨졌으면 null.
DateTime? _date(Object? v) {
  final d = v == null ? null : DateTime.tryParse('$v');
  return d == null ? null : DateTime(d.year, d.month, d.day);
}
