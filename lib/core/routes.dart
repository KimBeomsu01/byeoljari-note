// 화면 사이 이동. 다른 기능의 화면은 꼭 이 함수로 연다.
import 'package:flutter/material.dart';

import '../features/handover/entry_detail_screen.dart';
import '../features/resident_card/resident_card_screen.dart';

/// 별님 기록 모아보기 = 별님카드.
Future<void> openArchive(BuildContext context, String residentId) => openResidentCard(context, residentId);

/// 별님카드 (별도 화면으로).
Future<void> openResidentCard(BuildContext context, String residentId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResidentCardScreen(residentId: residentId)));
/// 기록(게시글) 한 건 크게 보기 · 수정 · 삭제.
Future<void> openEntry(BuildContext context, String entryId) => openEntryDetail(context, entryId);
