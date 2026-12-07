// 운영 DB (회원 계정) 흐름: 빈 상태 → 관리자가 반 · 별님 추가 → 가입 승인 · 담당 반 → 아카이브 · 되돌리기 → 기록 검색.
import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:flutter_test/flutter_test.dart';

final clockAt = DateTime(2026, 12, 8, 10, 0);

void main() {
  test('운영 DB는 빈 상태에서 시작한다 (예시 없음)', () {
    final repo = InMemoryRepository(dataset: Dataset.dev, clock: () => clockAt);
    expect(repo.classes, isEmpty);
    expect(repo.residents, isEmpty);
    expect(repo.allStaff, isEmpty);
    expect(repo.entries, isEmpty);
  });

  test('예전 개발 DB의 예시 명단은 열 때 버린다', () {
    const old = '{"v":1,"schema":2,"dataset":"dev","roster":{"staff":[{"id":"ex_care","name":"예시","role":"care","example":true}],'
        '"classes":[{"id":"ex_class","name":"예시반","color":1,"homeroomId":"ex_care","order":0,"sex":"남","example":true}],'
        '"residents":[{"id":"ex_resident","classId":"ex_class","name":"예시 별님","order":0,"example":true}],"users":{"mobile":"ex_care"}}}';
    final repo = InMemoryRepository(dataset: Dataset.dev, snapshot: old, clock: () => clockAt);
    expect(repo.classes, isEmpty);
    expect(repo.residents, isEmpty);
    expect(repo.allStaff, isEmpty);
  });

  test('관리자: 반 · 별님 추가 → 가입 승인(담당 반) → 아카이브 · 되돌리기, 모든 일이 기록에 남고 찾을 수 있다', () {
    final repo = InMemoryRepository(dataset: Dataset.dev, clock: () => clockAt);
    repo.ensureMember('admin', '관리자', role: Role.office);
    final c = repo.addClass(name: '왜요쌤 자리', by: 'admin');
    final names = ['김범수', '유태안', '이상문', '강진모', '김용태'];
    for (final n in names) {
      repo.addResident(
        classId: c.id,
        name: n,
        sex: n == '유태안' ? '여' : '남',
        birthDate: DateTime(1990, 1, 1),
        admittedAt: DateTime(2026, 12, 8),
        by: 'admin',
      );
    }
    expect(repo.residentsOf(c.id).map((r) => r.name), names);

    // 반을 고르고 가입한 선생님 → 그 반 담당 (여러 명 가능), 반 없이 가입한 선생님 → 담당 반 없음(모든 반이 보임)
    repo.approveMember('t1', '선생님1', {c.id}, by: 'admin');
    repo.approveMember('t2', '선생님2', {}, by: 'admin');
    repo.approveMember('t3', '선생님3', {c.id}, by: 'admin');
    expect(repo.teachersOf(c.id), {'t1', 't3'});
    expect(repo.classesOf('t2'), isEmpty);
    expect(repo.myClasses('t2'), {c.id}, reason: '담당 반이 없으면 모든 반');
    repo.setStaffClasses('t2', {c.id}, by: 'admin');
    expect(repo.teachersOf(c.id), {'t1', 't2', 't3'});

    // 확인해 주세요: 같은 반 담당(쓴 사람 빼고)
    final yu = repo.residents.firstWhere((r) => r.name == '유태안');
    final e = repo.addEntry(Entry(
        id: '', scope: EntryScope.resident, authorId: 't1', kindLabel: '확인해 주세요', createdAt: clockAt,
        classId: c.id, residentId: yu.id, body: '확인해 주세요', needsConfirm: true));
    expect(repo.confirmTargets(e), {'t2', 't3'});
    expect(repo.badgeCount('t2'), 1);
    repo.confirm(e.id, 't2');
    expect(repo.badgeCount('t2'), 0);
    expect(repo.confirmCount(e), (1, 2));

    // 아카이브 → 앱 명단에서 빠지고, 되돌리면 다시 (입퇴소 반복)
    repo.archiveResident(yu.id, by: 'admin');
    expect(repo.residents.any((r) => r.id == yu.id), isFalse);
    expect(repo.archivedResidents.single.id, yu.id);
    expect(repo.archiveEntriesOf(yu.id), isNotEmpty, reason: '기록은 그대로');
    repo.restoreResident(yu.id, by: 'admin');
    repo.archiveResident(yu.id, by: 'admin');
    repo.restoreResident(yu.id, by: 'admin');
    expect(repo.residents.any((r) => r.id == yu.id), isTrue);

    repo.updateResident(yu.id, by: 'admin', name: '유태안', birthDate: DateTime(1995, 5, 5));
    final logs = repo.logsOf(yu.id).map((l) => l.text).toList();
    expect(logs.where((t) => t.contains('퇴소')), hasLength(2));
    expect(logs.where((t) => t.contains('다시 입소')), hasLength(2));
    expect(logs.any((t) => t.contains('추가했어요') && t.contains('입소 2026.12.08')), isTrue);
    expect(logs.any((t) => t.contains('생년월일 1995.05.05')), isTrue);
    expect(repo.searchLogs('퇴소').length, 2);
    expect(repo.searchLogs('왜요쌤').isNotEmpty, isTrue);

    // 저장했다가 다시 열어도 그대로
    final again = InMemoryRepository(dataset: Dataset.dev, snapshot: repo.toSnapshot(), clock: () => clockAt);
    expect(again.teachersOf(c.id), {'t1', 't2', 't3'});
    expect(again.logs.length, repo.logs.length);
    expect(again.resident(yu.id).birthDate, DateTime(1995, 5, 5));
  });

  test('복약 가이드: 간호 선생님 · 관리자가 글 · 사진 · PDF 블록으로 고치고, 예전 글 하나 형식도 읽는다', () {
    final repo = InMemoryRepository(dataset: Dataset.dev, clock: () => clockAt);
    repo.ensureMember('n1', '간호', role: Role.nurse);
    repo.ensureMember('c1', '생활');
    repo.ensureMember('admin', '관리자', role: Role.office);
    expect(() => repo.saveMedGuide('x', by: 'c1'), throwsStateError);
    expect(repo.canEditMedGuide('admin'), isTrue);
    final blocks = [
      MedGuideBlock(id: repo.newBlockId(), type: MedBlockType.text, text: '아침 약은 식후 30분'),
      MedGuideBlock(id: repo.newBlockId(), type: MedBlockType.image, url: '/api/photo/a'),
      MedGuideBlock(id: repo.newBlockId(), type: MedBlockType.pdf, url: '/api/photo/b', name: '투약표.pdf'),
    ];
    repo.saveMedGuideBlocks(blocks, by: 'admin');
    expect(repo.medGuide!.body, '아침 약은 식후 30분');
    repo.saveMedGuideBlocks([blocks[2], blocks[0]], by: 'n1'); // 사진 지우고 PDF를 위로
    final again = InMemoryRepository(dataset: Dataset.dev, snapshot: repo.toSnapshot(), clock: () => clockAt);
    expect(again.medGuideBlocks.map((b) => b.type), [MedBlockType.pdf, MedBlockType.text]);
    expect(again.medGuideBlocks.first.name, '투약표.pdf');
    expect(again.medGuide!.updatedBy, 'n1');

    final old = MedGuide.fromJson({'body': '예전 글', 'updatedBy': 'n1', 'updatedAt': clockAt.toIso8601String()});
    expect(old.blocks.single.type, MedBlockType.text);
    expect(old.body, '예전 글');
  });
}
