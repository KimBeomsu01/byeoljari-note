import 'package:byeoljari_note/core/baseline.dart';
import 'package:byeoljari_note/core/models.dart';
import 'package:byeoljari_note/core/repository.dart';
import 'package:byeoljari_note/core/seed.dart';
import 'package:byeoljari_note/core/storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// 시연 자료 기준일 14:00 (오전 시나리오가 다 지난 시각).
final clockAt = DateTime(2026, 10, 28, 14, 0);
DateTime t(int h, int m) => DateTime(2026, 10, 28, h, m);
InMemoryRepository demo({SnapshotStore? store, String? snapshot}) =>
    InMemoryRepository(dataset: Dataset.demo, store: store, snapshot: snapshot, clock: () => clockAt);

void main() {
  classRuleTests();
  test('본 사람 수: 같은 사람은 몇 번 봐도 1, 최대는 그 반 담당 선생님 수', () {
    final repo = demo();
    final e = repo.entries.firstWhere((x) => x.residentId != null && x.isPost);
    final cls = repo.resident(e.residentId!).classId;
    final teachers = repo.teachersOf(cls);
    for (var i = 0; i < 3; i++) {
      for (final s in repo.allStaff) {
        repo.markRead(e.id, s.id, repo.now());
      }
    }
    expect(repo.viewCount(e), teachers.length);
  });

  test('시연 명단: 6반 36명 (Claude Design 반 이름)', () {
    final repo = demo();
    final counts = {for (final c in repo.classes) c.name: repo.residentsOf(c.id).length};
    expect(counts, {'물병자리': 7, '물고기자리': 6, '곰자리': 5, '은하수자리': 6, '양자리': 6, '고래자리': 6});
    expect(repo.residents.length, 36);
    expect(repo.rosterIsExample, isFalse);
  });

  test('기저치는 최근 14일 기록 (연구 평균 쪽으로 조금 당김)', () {
    final repo = demo();
    final b = repo.baselineOf(residentByName('이서준').id, t(9, 0));
    expect(b.value, inInclusiveRange(368, 371));
    expect(b.source, BaselineSource.personal);
  });

  test('시연 시작 상태: 디자인 화면 내용 (이상 건 2, 열린 호출 4, 결재 2, 정현우 할 일)', () {
    final repo = demo();
    expect(repo.openCases.map((c) => repo.resident(c.residentId).name), containsAll(['박승민', '이서준']));
    expect(repo.latestOf(residentByName('이서준').id)!.value, 384);
    expect(repo.caseById(repo.openCaseOf(residentByName('박승민').id)!.id).remeasureAt, t(9, 51));
    expect(repo.openCalls.map((c) => repo.resident(c.residentId).name), ['강시우', '이서준', '최도윤', '박승민']);
    final seojunCall = repo.openCalls.firstWhere((c) => c.residentId == residentByName('이서준').id);
    expect(seojunCall.level, CallLevel.urgent);
    expect(repo.doneCallsOn(clockAt), 14);
    expect(repo.messagesOf(seojunCall.id).where((m) => m.kind == 'text'), hasLength(4));
    expect(repo.prescriptionOf(seojunCall.id)!.code, 'J06.9');
    expect(repo.pendingApprovals, hasLength(2));
    expect(repo.openTempTasksOf(residentByName('정현우').id), hasLength(1));
    expect(repo.openTempTasksOf(residentByName('이서준').id), isEmpty, reason: '10:11 측정으로 자동 완료');
    expect(repo.calendarOn(clockAt), hasLength(10));
    final nari = repo.entries.firstWhere((e) => e.residentId == residentByName('한나리').id && e.createdAt == t(7, 50));
    expect(repo.likesOf(nari.id), hasLength(2));
  });

  test('체온 흐름: 37.6(평소 36.5) → 이상 대응 (호출은 자동으로 안 감) → 선생님 호출, 39.1 → 긴급 + 호출 긴급, 종료', () {
    final repo = demo();
    final minjun = residentByName('김민준').id;
    final callsBefore = repo.calls.length;

    final r1 = repo.saveMeasurement(residentId: minjun, value: 376, by: 'kim_haneul', at: t(14, 0));
    expect(r1.caseCreated, isTrue);
    expect(r1.caseItem!.kindLabel, '이상 대응');
    expect(r1.call, isNull, reason: '고열이어도 호출은 선생님이 확인하고 보낸다');
    expect(repo.calls.length, callsBefore);

    final call = repo.callNurse(residentId: minjun, by: 'kim_haneul', reason: '열이 나요');
    expect(call.level, CallLevel.observe);
    expect(call.caseId, r1.caseItem!.id);
    expect(repo.messagesOf(call.id).single.kind, 'vital');

    repo.assign(r1.caseItem!.id, 'park_soyeon', t(14, 2));
    expect(repo.noticesFor('kim_haneul').first.body, '박소연 수석간호사가 맡았어요');

    final r2 = repo.saveMeasurement(residentId: minjun, value: 391, by: 'kim_haneul', at: t(14, 30));
    expect(r2.caseCreated, isFalse, reason: '같은 이상 건에 붙음');
    expect(r2.escalated, isTrue);
    expect(repo.callById(call.id).level, CallLevel.urgent);
    expect(repo.messagesOf(call.id).where((m) => m.kind == 'vital'), hasLength(2), reason: '재측정 값 자동 첨부');
    expect(repo.noticesFor('han_kyungsoo').first.important, isTrue, reason: '원장에게 중요 알림');

    repo.close(r1.caseItem!.id, 'park_soyeon', t(15, 30), '해열 확인');
    expect(repo.openCaseOf(minjun), isNull);
  });

  test('처방: 임시 저장 → 발행하면 번호가 붙고 대화에 안내, 그 뒤로는 고칠 수 없다', () {
    final repo = demo();
    final call = repo.openCalls.first;
    repo.saveDraft(callId: call.id, doctorId: 'kang_dahye', code: 'J06.9', codeName: '급성 상기도 감염', opinion: '수분 섭취', items: const []);
    final p = repo.issuePrescription(call.id, 'kang_dahye');
    expect(p.issued, isTrue);
    expect(p.number, startsWith('Rx#'));
    expect(repo.messagesOf(call.id).last.kind, 'system');
    final again = repo.saveDraft(callId: call.id, doctorId: 'kang_dahye', code: 'X', codeName: 'X', opinion: 'X', items: const []);
    expect(again.code, 'J06.9');
  });

  test('결재 일괄 확인', () {
    final repo = demo();
    repo.approveAll('park_soyeon');
    expect(repo.pendingApprovals, isEmpty);
  });


  test('저장했다가 다시 열면 이어진다 (명단 · 호출 · 대화 포함)', () async {
    final store = MemorySnapshotStore();
    final repo = demo(store: store);
    final call = repo.openCalls.first;
    repo.sendMessage(call.id, 'park_soyeon', '확인했어요');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(store.value, isNotNull);

    final reopened = demo(snapshot: store.value);
    expect(reopened.residents.length, 36);
    expect(reopened.messagesOf(call.id).last.body, '확인했어요');
    expect(reopened.openCases.length, repo.openCases.length);
    expect(reopened.baselineOf(residentByName('이서준').id, t(9, 0)).value, repo.baselineOf(residentByName('이서준').id, t(9, 0)).value);
  });

  test('다른 화면의 변경 받아오기 (loadRemote)는 다시 저장하지 않는다', () async {
    final store = MemorySnapshotStore();
    final a = demo();
    final b = demo(store: store);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    store.value = null;
    a.approveAll('park_soyeon');
    expect(b.loadRemote(a.toSnapshot()), isTrue);
    expect(b.pendingApprovals, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(store.value, isNull);
    expect(b.loadRemote('{깨진'), isFalse);
    expect(b.residents.length, 36, reason: '실패하면 그대로');
  });


  test('망가진 저장 자료면 처음 상태로 연다', () {
    final repo = demo(snapshot: '{깨진 데이터');
    expect(repo.residents.length, 36);
  });

  test('측정 시점: 양자리 늦은 순서 별님은 오전 미기록', () {
    final repo = demo();
    final missed = repo.missedTempResidents(clockAt).map((r) => r.name);
    expect(missed, contains('남정우'));
    expect(missed, isNot(contains('김민준')));
    expect(missed.length, lessThanOrEqualTo(4));
  });

  test('프로필 사진: 최신순 기록, 그 반 담당(담임·배치)만 올리고, 저장했다 열어도 남는다', () {
    final repo = demo();
    final seojun = residentByName('이서준').id;
    final photos = repo.photosOf(seojun);
    expect(photos.length, 3);
    expect(photos.first.uploadedAt.isAfter(photos.last.uploadedAt), isTrue);

    expect(repo.canUploadPhoto('kim_haneul', seojun), isTrue); // 은하수자리 배치
    expect(repo.canUploadPhoto('lee_sujin', seojun), isTrue); // 은하수자리 담임
    expect(repo.canUploadPhoto('park_jieun', seojun), isFalse); // 물병자리 담임
    expect(() => repo.addPhoto(seojun, 'data:x', by: 'park_jieun'), throwsStateError);

    final p = repo.addPhoto(seojun, '/api/photo/abc', by: 'kim_haneul');
    expect(repo.profilePhotoOf(seojun)!.id, p.id);
    final again = demo(snapshot: repo.toSnapshot());
    expect(again.photosOf(seojun).map((x) => x.url), contains('/api/photo/abc'));
    expect(again.profilePhotoOf(seojun)!.url, '/api/photo/abc');
  });


  test('좋아요: 누르면 +1, 다시 누르면 취소', () {
    final repo = demo();
    final nari = repo.entries.firstWhere((e) => e.residentId == residentByName('한나리').id && e.createdAt == t(7, 50));
    expect(repo.likesOf(nari.id), hasLength(2));
    repo.toggleLike(nari.id, 'kim_haneul', clockAt);
    expect(repo.likesOf(nari.id), contains('kim_haneul'));
    repo.toggleLike(nari.id, 'kim_haneul', clockAt);
    expect(repo.likesOf(nari.id), isNot(contains('kim_haneul')));
    expect(repo.likesOf(nari.id), hasLength(2));
  });

  test('글 수정 · 삭제: 쓴 사람만, 이전 내용은 이력으로, 삭제는 숨김 표시 (저장했다 열어도 그대로)', () {
    final repo = demo();
    final nari = repo.entries.firstWhere((e) => e.residentId == residentByName('한나리').id && e.createdAt == t(7, 50));
    final author = nari.authorId;
    expect(repo.canEditEntry(nari, author), isTrue);
    expect(repo.canEditEntry(nari, author == 'kim_haneul' ? 'lee_sujin' : 'kim_haneul'), isFalse, reason: '다른 사람 글');
    final vital = repo.entries.firstWhere((e) => e.measurementId != null);
    expect(repo.canEditEntry(vital, vital.authorId), isFalse, reason: '체온 기록은 무효 처리로만');

    repo.editEntry(nari.id, body: '고친 내용', by: author, at: clockAt);
    expect(repo.entry(nari.id).body, '고친 내용');
    expect(repo.entry(nari.id).revisions.single.body, nari.body);
    expect(repo.entry(nari.id).updatedAt, clockAt);

    repo.deleteEntry(nari.id, by: author, at: clockAt);
    expect(repo.entries.any((e) => e.id == nari.id), isFalse);
    expect(repo.archiveEntriesOf(nari.residentId!).any((e) => e.id == nari.id), isFalse);
    expect(repo.entry(nari.id).deletedBy, author, reason: '기록 자체는 남는다');

    final again = demo(snapshot: repo.toSnapshot());
    expect(again.entries.any((e) => e.id == nari.id), isFalse);
    expect(again.entry(nari.id).body, '고친 내용');
  });

  test('간호사 호출 취소: 지우지 않고 취소됨, 별님카드에 남고, 끝낸 호출 수에는 안 센다', () {
    final repo = demo();
    final minjun = residentByName('김민준').id;
    final done = repo.doneCallsOn(clockAt);
    final call = repo.callNurse(residentId: minjun, by: 'kim_haneul', reason: '기침·콧물');
    expect(repo.openCallOf(minjun)!.id, call.id);
    repo.cancelCall(call.id, by: 'kim_haneul');
    expect(repo.callById(call.id).status, CallStatus.canceled);
    expect(repo.openCallOf(minjun), isNull);
    expect(repo.messagesOf(call.id).last.body, contains('호출을 취소했어요'));
    expect(repo.archiveEntriesOf(minjun).any((e) => e.kindLabel == '간호사 호출 취소'), isTrue);
    expect(repo.doneCallsOn(clockAt), done);
    final again = demo(snapshot: repo.toSnapshot());
    expect(again.callById(call.id).isCanceled, isTrue);
  });
}

// ── 담당 반
void classRuleTests() {
  test('담당 반이 없는 생활관 선생님: 모든 반이 보이지만 기록 · 고치기는 못 한다', () {
    final repo = demo();
    final t = repo.addStaff(name: '새선생', role: Role.care).id;
    final all = {for (final c in repo.classes) c.id};
    expect(repo.hasNoClass(t), isTrue);
    expect(repo.myClasses(t), all);
    expect(repo.measurableClasses(t), isEmpty);
    expect(repo.editableClasses(t), isEmpty);
    expect(repo.adminVisibleClasses(t), all);
    expect(repo.classDenied(t)!.title, '담당 반이 없어요');
    expect(repo.classDenied(t)!.body, contains('관리자에게 문의'));

    // 담당 반을 받으면 그 반만 보이고 기록한다. 다른 반 별님은 추가하거나 고치지 못한다.
    repo.setStaffClasses(t, {'milkyway'}, by: 'system');
    expect(repo.hasNoClass(t), isFalse);
    expect(repo.myClasses(t), {'milkyway'});
    expect(repo.measurableClasses(t), {'milkyway'});
    expect(repo.classDenied(t), isNull);
    expect(repo.classDenied(t, 'milkyway'), isNull);
    expect(repo.adminVisibleClasses(t), {'milkyway'});
    expect(repo.classDenied(t, 'whale')!.title, '내 담당 반이 아니에요');
  });

  test('관리자(사무)는 담당 반이 없어도 모든 반을 기록하고 고친다', () {
    final repo = demo();
    final all = {for (final c in repo.classes) c.id};
    final s = repo.addStaff(name: '새사람', role: Role.office).id;
    expect(repo.hasNoClass(s), isFalse);
    expect(repo.measurableClasses(s), all);
    expect(repo.editableClasses(s), all);
    expect(repo.classDenied(s, 'whale'), isNull);
    expect(repo.isManager(s), isTrue);
    expect(repo.isManager('admin'), isTrue);
  });

  test('간호 선생님: 담당 반이 없으면 모든 반, 정하면 그 반만 보고 기록한다. 별님 정보는 고치지 않는다', () {
    final repo = demo();
    final all = {for (final c in repo.classes) c.id};
    final n = repo.addStaff(name: '새간호', role: Role.nurse).id;
    expect(repo.hasNoClass(n), isFalse);
    expect(repo.myClasses(n), all);
    expect(repo.measurableClasses(n), all);
    expect(repo.adminVisibleClasses(n), all);
    expect(repo.editableClasses(n), isEmpty);
    expect(repo.classDenied(n), isNull);
    expect(repo.isManager(n), isFalse);

    repo.setStaffClasses(n, {'milkyway'}, by: 'system');
    expect(repo.myClasses(n), {'milkyway'});
    expect(repo.measurableClasses(n), {'milkyway'});
    expect(repo.adminVisibleClasses(n), {'milkyway'});
    expect(repo.editableClasses(n), isEmpty);
    expect(repo.classDenied(n, 'milkyway'), isNotNull);
  });

  test('반 담임 선생님 이름은 이름순으로 모두 나열한다 (간호 · 관리자 역할은 뺀다)', () {
    final repo = demo();
    expect(repo.teacherNamesOf('milkyway'), '김하늘, 이수진');
    repo.setStaffRole('lee_sujin', Role.nurse, by: 'system');
    expect(repo.teacherNamesOf('milkyway'), '김하늘');
    final c = repo.addClass(name: '새 반');
    expect(repo.teacherNamesOf(c.id), '없음');
  });
}
