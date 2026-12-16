// 시트 · 창 · 화면: 글 상세 · 수정 · 삭제 · 복약 가이드 · 알림 · 프로필 · 기록하기 · 기록 남기기 · 거르기 · 간호쌤 호출 · 사진 기록.
import { app, mutate, residentCircle, confirmBar, deviationColor, photoUrl, ms, markRead, APP_VERSION } from './core.js';
import { esc, icon, sheet, dialog, customDialog, page, popMenu, toast, haptic, refreshPages, pushLayer } from './ui.js';
import { fmtC, fmtTemp, diffWords, hhmm, displayName, relTime } from './repo.js';
import { uploadFile, request } from './store.js';
import { openQuick, blockedWithoutClass } from './quick.js';

const when = (t) => { const d = new Date(t); return `${d.getMonth() + 1}월 ${d.getDate()}일 ${hhmm(t)}`; };

// ── 글 상세 (한 화면에 크게)
export function entryKindName(e) {
  if (e.measurementId) return '체온 기록';
  if (e.scope === 'facility') return '전체 공지';
  return e.kindLabel;
}

export function openEntry(entryId) {
  const e0 = app.repo.entry(entryId);
  markRead(entryId);
  page(e0 ? entryKindName(e0) : '기록', {
    render: (p) => {
      const repo = app.repo, me = app.me;
      const e = repo.entry(entryId);
      if (!e || e.deletedAt) { p.content.innerHTML = '<div class="empty" style="padding-top:120px">삭제된 글이에요</div>'; return; }
      const r = e.residentId ? repo.resident(e.residentId) : null;
      const cls = repo.classOf(e.classId ?? r?.classId);
      const author = repo.staff(e.authorId);
      const m = e.measurementId ? repo.measurement(e.measurementId) : null;
      const canEdit = repo.canEditEntry(e, me);
      const canFix = m && !m.voidedAt && m.recordedBy === me;
      let vital = '';
      if (m) {
        const note = m.voidedAt ? `${m.voidReason ?? '잘못 잰 값'} · 무효` : `${diffWords(repo.diffOf(m))} · 평소 ${fmtC(repo.baselineBefore(m).value)}`;
        const color = m.voidedAt ? 'var(--g500)' : deviationColor(repo.sideOf(m));
        vital = `<div style="margin-top:14px;padding:14px;border-radius:20px;background:var(--g50);display:flex;align-items:baseline;gap:8px">
          <span class="num" style="font-size:var(--f24);line-height:1.33;font-weight:700;${m.voidedAt ? 'color:var(--g400);text-decoration:line-through' : ''}">${fmtC(m.value)}</span>
          <span style="font-size:var(--f12);line-height:1.5;font-weight:600;color:${color}">${esc(note)}</span></div>`;
      }
      p.content.innerHTML = `
        <div class="card sh">
          <div class="row" style="flex-wrap:wrap;gap:6px 8px"><span class="tag blue">${esc(e.scope === 'facility' ? '전체' : (cls?.name ?? ''))}</span>
            ${r ? `<span class="row" style="gap:6px">${residentCircle(r.id, 28)}<span style="font-size:var(--f16);line-height:1.5;font-weight:700">${esc(r.name)}</span></span>` : ''}</div>
          <div class="num" style="margin-top:10px;font-size:var(--f12);line-height:1.5;color:var(--g500)">${esc(displayName(author))} · ${when(ms(e.createdAt))}${e.updatedAt ? ' · 수정됨' : ''}</div>
          ${vital}
          ${e.title ? `<div style="margin-top:14px;font-size:var(--f20);line-height:1.4;font-weight:700">${esc(e.title)}</div>` : ''}
          ${e.body ? `<div style="margin-top:10px;font-size:var(--f15);line-height:1.7;color:var(--g800);white-space:pre-wrap;word-break:break-word;user-select:text">${esc(e.body)}</div>` : ''}
          ${e.photoCount > 0 ? `<div class="row" style="margin-top:10px;gap:4px;font-size:var(--f12);color:var(--g500)">${icon('photo_outlined', 16)}사진 ${e.photoCount}장</div>` : ''}
          ${e.task ? `<div class="row" style="margin-top:12px;gap:6px;font-size:var(--f12);line-height:1.5;font-weight:600;color:var(--g700)"><span style="color:${e.task.done ? 'var(--blue)' : 'var(--g400)'}">${icon(e.task.done ? 'check_circle_rounded' : 'radio_button_unchecked_rounded', 18)}</span>${esc(e.task.done ? `${e.task.label} 완료${e.task.doneAt ? ` · ${hhmm(ms(e.task.doneAt))}` : ''}` : `할 일 · ${e.task.label}`)}</div>` : ''}
          ${e.needsConfirm ? `<div style="margin-top:16px">${confirmBar(e)}</div>` : ''}
          <div style="margin-top:16px;padding-top:12px;border-top:1px solid var(--g100)" class="row" aria-label="본 사람 ${repo.viewCount(e)}명"><span style="color:var(--g500)">${icon('visibility_outlined', 16)}</span><span style="margin-left:4px;font-size:var(--f12);font-weight:600;color:var(--g600)">${repo.viewCount(e)}</span></div>
        </div>
        ${(e.revisions ?? []).length ? `<div style="margin-top:12px;padding:0 4px;font-size:var(--f12);color:var(--g500)">수정 ${e.revisions.length}번 · 마지막 ${when(ms(e.updatedAt ?? e.revisions[e.revisions.length - 1].editedAt))}</div>` : ''}
        ${canEdit ? `<div class="row" style="margin-top:20px;gap:10px"><button class="btn gray h52 press" style="flex:1" data-act="detail-edit" data-id="${esc(e.id)}">${icon('edit_outlined', 18)}<span>수정</span></button>
          <button class="btn outline h52 press" style="flex:1" data-act="detail-delete" data-id="${esc(e.id)}">${icon('delete_outline_rounded', 18)}<span>삭제</span></button></div>` : ''}
        ${canFix ? `<div class="row" style="margin-top:20px;gap:10px"><button class="btn gray h52 press" style="flex:1" data-act="detail-remeasure" data-rid="${esc(m.residentId)}">${icon('thermostat_rounded', 18)}<span>다시 재기</span></button>
          <button class="btn outline h52 press" style="flex:1" data-act="detail-void" data-mid="${esc(m.id)}">${icon('block_rounded', 18)}<span>잘못 잰 값</span></button></div>
          <div style="margin-top:8px;text-align:center;font-size:var(--f12);color:var(--g500)">체온 기록은 지우지 않고 "무효"로 남겨요.</div>` : ''}`;
    },
  });
}

/// 카드의 "⋯": 수정 · 삭제.
export function showPostActions(entryId) {
  sheet(`<div style="padding:4px 16px 12px">
    <button class="menu-item" data-act="post-edit" data-id="${esc(entryId)}">${icon('edit_outlined', 24)}수정</button>
    <button class="menu-item" style="color:var(--red)" data-act="post-delete" data-id="${esc(entryId)}">${icon('delete_outline_rounded', 24)}삭제</button></div>`, {
    bind: (s) => s.el.addEventListener('click', (e) => { if (e.target.closest('[data-act]')) s.close(); }, true),
  });
}

export function editPost(entryId) {
  const e = app.repo.entry(entryId);
  if (!e) return;
  const hasTitle = !!e.title;
  sheet(`<div style="padding:0 20px 20px">
    <div class="sheet-title">글 수정</div>
    ${hasTitle ? `<input class="input" style="margin-top:16px" data-f="title" value="${esc(e.title)}" placeholder="제목">` : ''}
    <textarea class="input" style="margin-top:${hasTitle ? 10 : 16}px" rows="5" data-f="body" placeholder="내용">${esc(e.body ?? '')}</textarea>
    <div style="margin-top:8px;font-size:var(--f12);line-height:1.5;color:var(--g500)">고치기 전 내용은 수정 이력으로 남아요.</div>
    <button class="btn violet h52 full press" style="margin-top:16px" data-f="save">저장</button></div>`, {
    bind: (s) => {
      const body = s.el.querySelector('[data-f="body"]');
      const save = s.el.querySelector('[data-f="save"]');
      const sync = () => { save.disabled = !body.value.trim(); };
      body.addEventListener('input', sync);
      sync();
      setTimeout(() => body.focus(), 300);
      save.addEventListener('click', () => {
        const title = hasTitle ? s.el.querySelector('[data-f="title"]').value.trim() : null;
        const text = body.value.trim();
        mutate((r) => r.editEntry(entryId, { body: text, title, by: r.me }));
        s.close();
        toast('글을 고쳤어요');
      });
    },
  });
}

export async function deletePost(entryId) {
  const ok = await dialog({
    title: '이 글을 삭제할까요?', body: '인수인계와 별님카드에서 보이지 않게 돼요.',
    actions: [{ label: '취소', value: false }, { label: '삭제', value: true, primary: true, danger: true }],
  });
  if (!ok) return false;
  mutate((r) => r.deleteEntry(entryId, r.me));
  haptic(15);
  toast('글을 삭제했어요');
  return true;
}

// ── 복약 가이드
/// 블록 하나 = 글과 붙인 파일이 섞인 문서 한 덩이. 저장할 때는 같은 group 의 조각들로 나란히 둔다 (group 이 없는 예전 조각은 하나가 한 블록).
function mgGroups(blocks) {
  const out = [];
  for (const b of blocks) {
    if (b.group && out.length && out.at(-1)[0].group === b.group) out.at(-1).push(b);
    else out.push([b]);
  }
  return out;
}
const mgW = (b) => (b.width && b.width < 100 ? ` style="width:${Math.max(20, Math.round(b.width))}%"` : '');
const mgPart = (b) => b.type === 'text' ? `<div class="txt">${esc(b.text ?? '')}</div>`
  : b.type === 'image' ? `<div class="im"${mgW(b)}>${b.url ? `<img src="${esc(photoUrl(b.url))}" alt="" loading="lazy" decoding="async">` : ''}</div>`
  : `<div class="pdf"${mgW(b)} data-url="${esc(b.url ?? '')}"><div style="height:160px;display:flex;align-items:center"><div class="spin"></div></div></div>`;

/// 편집 창: 문서를 쓰듯이 글을 쓰고, 커서 자리에 사진 · PDF를 붙인다 (복사한 사진 붙여넣기도). 저장하면 조각 목록, 닫으면 null.
function mgEdit(initial) {
  return new Promise((resolve) => {
    let done = false, built = false, busy = false, active = null;
    const group = initial[0]?.group ?? app.repo.id('blk');
    const p = page(initial.length ? '블록 고치기' : '블록 추가', {
      onClose: () => { if (!done) resolve(null); },
      render: (pg) => {
        if (built) return; // 자료가 바뀌어도 쓰던 글은 그대로 둔다
        built = true;
        pg.content.innerHTML = `<div class="mg-edit"></div>
          <div class="mg-bar"><button class="at" data-at="image">${icon('image_outlined', 20)}<span>사진</span></button>
            <button class="at" data-at="pdf">${icon('picture_as_pdf_outlined', 20)}<span>PDF</span></button>
            <span class="st" hidden><span class="spin sm"></span>올리는 중…</span><span class="grow"></span>
            <button class="btn violet h44 press" data-at="save" style="padding:0 22px">저장</button></div>`;
        const box = pg.content.querySelector('.mg-edit');
        const grow = (ta) => { ta.style.height = 'auto'; ta.style.height = ta.scrollHeight + 'px'; };
        const textSeg = (text) => {
          const ta = document.createElement('textarea');
          ta.className = 'mg-ta';
          ta.rows = 1;
          ta.value = text;
          ta.addEventListener('input', () => grow(ta));
          ta.addEventListener('focus', () => { active = ta; });
          return ta;
        };
        // 붙인 파일: 오른쪽 아래 손잡이를 끌면 폭이 바뀐다 (20~100%)
        const fileSeg = (type, url, name, width) => {
          const d = document.createElement('div');
          d.className = 'mg-file mg-block';
          d.dataset.type = type; d.dataset.url = url ?? ''; d.dataset.name = name ?? '';
          const setW = (w) => { const v = Math.min(100, Math.max(20, Math.round(w))); d.dataset.width = v; d.style.width = v + '%'; const pc = d.querySelector('.pc'); if (pc) pc.textContent = v + '%'; };
          d.innerHTML = `${mgPart({ type, url, name })}<span class="pc"></span><button class="x" aria-label="파일 빼기">${icon('close_rounded', 18)}</button><span class="rs" aria-label="크기 조절">${icon('open_in_full_rounded', 18)}</span>`;
          setW(width ?? 100);
          const rs = d.querySelector('.rs');
          let x0 = null, w0 = 100;
          rs.addEventListener('pointerdown', (e) => { x0 = e.clientX; w0 = Number(d.dataset.width); rs.setPointerCapture(e.pointerId); e.preventDefault(); });
          rs.addEventListener('pointermove', (e) => { if (x0 != null) setW(w0 + (e.clientX - x0) / box.clientWidth * 100); });
          const end = () => { x0 = null; };
          rs.addEventListener('pointerup', end);
          rs.addEventListener('pointercancel', end);
          return d;
        };
        const hint = () => {
          const tas = box.querySelectorAll('.mg-ta');
          tas.forEach((ta, i) => { ta.placeholder = i === 0 && box.children.length === 1 ? '예: 아침 약은 식후 30분에 드려요.' : ''; ta.style.minHeight = box.children.length === 1 ? '160px' : ''; grow(ta); });
        };
        // 글 칸과 파일이 번갈아 놓인다: 처음과 끝, 파일 사이에는 늘 글 칸이 있다
        for (const b of initial) {
          const last = box.lastElementChild;
          if (b.type === 'text') {
            if (last?.classList.contains('mg-ta')) last.value += '\n' + (b.text ?? '');
            else box.append(textSeg(b.text ?? ''));
          } else {
            if (!last?.classList.contains('mg-ta')) box.append(textSeg(''));
            box.append(fileSeg(b.type, b.url, b.name, b.width));
          }
        }
        if (!box.lastElementChild?.classList.contains('mg-ta')) box.append(textSeg(''));
        active = box.querySelector('.mg-ta');
        hint();
        for (const pdf of box.querySelectorAll('.pdf[data-url]')) renderPdf(pdf, pdf.dataset.url);
        setTimeout(() => active?.focus(), 350);

        const setBusy = (b) => {
          busy = b;
          pg.content.querySelector('.mg-bar .st').hidden = !b;
          for (const x of pg.content.querySelectorAll('.mg-bar button')) x.disabled = b;
        };
        /// 파일을 올려 지금 커서 자리에 넣는다: 커서가 있는 글 칸을 둘로 나누고 그 사이에 둔다.
        const attach = async (type, file) => {
          if (busy) return;
          setBusy(true);
          try {
            if (type === 'pdf' && file.size > 20 * 1024 * 1024) throw new Error('PDF는 20MB까지 올릴 수 있어요.');
            const url = await uploadFile(type === 'image' ? await shrinkImage(file) : file);
            const ta = active && box.contains(active) ? active : box.querySelector('.mg-ta:last-of-type');
            const at = Math.min(ta.selectionStart ?? ta.value.length, ta.value.length);
            const before = ta.value.slice(0, at).replace(/\n$/, ''), after = ta.value.slice(at).replace(/^\n/, '');
            ta.value = before;
            const seg = fileSeg(type, url, type === 'pdf' ? file.name : null);
            const next = textSeg(after);
            ta.after(seg, next);
            hint();
            const pdf = seg.querySelector('.pdf[data-url]');
            if (pdf) renderPdf(pdf, pdf.dataset.url);
            active = next;
            next.focus();
            next.setSelectionRange(0, 0);
          } catch (e) {
            toast(e?.message?.startsWith('PDF는') ? e.message : '파일을 올리지 못했어요. 다시 해 주세요.', { error: true });
          } finally { setBusy(false); }
        };
        // 복사한 사진 붙여넣기: 글을 붙여넣을 때는 끼어들지 않는다
        pg.el.addEventListener('paste', (e) => {
          const item = [...(e.clipboardData?.items ?? [])].find((i) => i.kind === 'file' && i.type.startsWith('image/'));
          const file = item?.getAsFile();
          if (!file) return;
          e.preventDefault();
          attach('image', file);
        });
        pg.content.addEventListener('click', async (e) => {
          const x = e.target.closest('.mg-file .x');
          if (x) { // 붙인 파일을 뺀다: 앞뒤 글 칸을 하나로 잇는다
            const seg = x.closest('.mg-file'), a = seg.previousElementSibling, b = seg.nextElementSibling;
            const at = a.value.length;
            a.value = [a.value, b.value].filter(Boolean).join('\n');
            seg.remove(); b.remove();
            hint();
            active = a; a.focus(); a.setSelectionRange(at, at);
            return;
          }
          const act = e.target.closest('[data-at]')?.dataset.at;
          if (!act || busy) return;
          if (act === 'save') {
            const out = [];
            for (const el of box.children) {
              if (el.classList.contains('mg-ta')) {
                const text = el.value.trim();
                if (text) out.push({ id: app.repo.id('blk'), type: 'text', text, url: null, name: null, group });
              } else {
                out.push({ id: app.repo.id('blk'), type: el.dataset.type, text: '', url: el.dataset.url || null, name: el.dataset.name || null, group, ...(Number(el.dataset.width) < 100 ? { width: Number(el.dataset.width) } : {}) });
              }
            }
            if (!out.length) { toast('글을 쓰거나 파일을 붙여 주세요', { error: true }); return; }
            done = true; resolve(out); p.close();
            return;
          }
          const file = await pickFile(act === 'image' ? 'image/*' : 'application/pdf');
          if (file) attach(act, file);
        });
      },
    });
  });
}

export function openMedGuide() {
  page('복약 가이드', {
    render: (pg) => {
      const repo = app.repo, me = app.me;
      const g = repo.medGuide;
      const groups = mgGroups(g?.blocks ?? []);
      const canEdit = repo.canEditMedGuide(me);
      const label = (parts) => parts.length === 1
        ? (parts[0].type === 'text' ? '글' : parts[0].type === 'image' ? '사진' : (parts[0].name ?? 'PDF'))
        : (parts.some((x) => x.type === 'text') ? '글 · 파일' : '파일');
      const ico = (parts) => parts.some((x) => x.type === 'text') ? 'notes_rounded' : parts.length === 1 && parts[0].type === 'pdf' ? 'picture_as_pdf_outlined' : 'image_outlined';
      pg.content.innerHTML = `
        ${g ? `<div style="padding:0 0 10px 4px;font-size:var(--f12);color:var(--g500)">${esc(displayName(repo.staff(g.updatedBy)))} · ${when(ms(g.updatedAt))} 고침</div>` : ''}
        ${!groups.length ? `<div class="card" style="font-size:var(--f14);line-height:1.6;color:var(--g500);white-space:pre-line">${canEdit ? '아직 작성된 복약 가이드가 없어요.\n아래 [블록 추가하기]로 글을 쓰고 사진 · PDF를 붙여 주세요.' : '아직 작성된 복약 가이드가 없어요.\n간호 선생님이 쓰면 여기에 보여요.'}</div>` : ''}
        ${groups.map((parts) => `<div class="card mg-block" style="margin-bottom:12px" data-block="${esc(parts[0].id)}">
          <div class="h">${icon(ico(parts), 16)}<span class="grow ell">${esc(label(parts))}</span>
            ${canEdit ? `<button class="ed" data-act="mg-menu" data-id="${esc(parts[0].id)}" aria-label="편집">${icon('edit_outlined', 15)}편집</button>` : ''}</div>
          <div class="c">${parts.map(mgPart).join('')}</div></div>`).join('')}
        ${canEdit ? `<button class="btn tonal h52 full press" style="margin-top:4px" data-act="mg-add">${icon('add_rounded', 18)}<span>블록 추가하기</span></button>`
          : '<div style="margin-top:8px;text-align:center;font-size:var(--f12);color:var(--g500)">복약 가이드는 간호 선생님과 관리자만 고칠 수 있어요.</div>'}`;
      for (const box of pg.content.querySelectorAll('.pdf[data-url]')) renderPdf(box, box.dataset.url);
    },
  });
  const save = (groups, msg) => { mutate((r) => r.saveMedGuideBlocks(groups.flat(), r.me)); toast(msg); };
  Object.assign(app.acts, {
    // [블록 추가하기]: 바로 글 쓰는 창이 열린다. 사진 · PDF는 그 안에서 붙인다.
    'mg-add': async () => {
      const parts = await mgEdit([]);
      if (!parts) return;
      save([...mgGroups(app.repo.medGuide?.blocks ?? []), parts], '블록을 추가했어요');
    },
    'mg-menu': async (el) => {
      const action = await popMenu(el, [
        { label: '수정', value: 'edit' }, { label: '위로', value: 'up' }, { label: '아래로', value: 'down' }, { label: '삭제', value: 'delete', danger: true },
      ]);
      if (!action) return;
      const id = el.dataset.id;
      const find = () => { const groups = mgGroups(app.repo.medGuide?.blocks ?? []); return [groups, groups.findIndex((x) => x[0].id === id)]; };
      let [groups, i] = find();
      if (i < 0) return;
      if (action === 'edit') {
        const parts = await mgEdit(groups[i]);
        if (!parts) return;
        [groups, i] = find();
        if (i < 0) return;
        groups[i] = parts;
        save(groups, '블록을 고쳤어요');
      } else if (action === 'up' && i > 0) {
        groups.splice(i - 1, 0, groups.splice(i, 1)[0]); save(groups, '위로 옮겼어요');
      } else if (action === 'down' && i < groups.length - 1) {
        groups.splice(i + 1, 0, groups.splice(i, 1)[0]); save(groups, '아래로 옮겼어요');
      } else if (action === 'delete') {
        const ok = await dialog({ title: '이 블록을 지울까요?', actions: [{ label: '취소', value: false }, { label: '지우기', value: true, primary: true, danger: true }] });
        if (!ok) return;
        [groups, i] = find();
        if (i < 0) return;
        groups.splice(i, 1);
        save(groups, '블록을 지웠어요');
      }
    },
  });
}

/// PDF를 페이지마다 그림으로 (pdf.js, 이 서버의 /pdfjs).
const pdfCache = new Map();
async function renderPdf(box, url) {
  if (!url) { box.innerHTML = ''; return; }
  const width = box.clientWidth || 300;
  try {
    let r = pdfCache.get(url);
    if (!r) {
      const lib = await import(new URL('../pdfjs/pdf.min.mjs', document.baseURI).href);
      lib.GlobalWorkerOptions.workerSrc = new URL('../pdfjs/pdf.worker.min.mjs', document.baseURI).href;
      const doc = await lib.getDocument({ url: photoUrl(url), withCredentials: true }).promise;
      const pages = [];
      const max = Math.min(doc.numPages, 40);
      const ratio = Math.min(2, devicePixelRatio || 1);
      for (let i = 1; i <= max; i++) {
        const pg = await doc.getPage(i);
        const base = pg.getViewport({ scale: 1 });
        const viewport = pg.getViewport({ scale: Math.min(3, (width * ratio) / base.width) });
        const canvas = document.createElement('canvas');
        canvas.width = Math.ceil(viewport.width);
        canvas.height = Math.ceil(viewport.height);
        const ctx = canvas.getContext('2d');
        ctx.fillStyle = '#fff';
        ctx.fillRect(0, 0, canvas.width, canvas.height);
        await pg.render({ canvasContext: ctx, viewport }).promise;
        pages.push(canvas.toDataURL('image/jpeg', 0.85));
        pg.cleanup();
      }
      r = { pages, total: doc.numPages };
      doc.destroy();
      pdfCache.set(url, r);
    }
    box.innerHTML = r.pages.map((p) => `<img class="pdfp" src="${p}" alt="">`).join('') +
      (r.total > r.pages.length ? `<div style="margin-top:8px;font-size:var(--f12);color:var(--g500)">앞 ${r.pages.length}쪽만 보여요 (전체 ${r.total}쪽)</div>` : '');
  } catch {
    box.innerHTML = '<div style="font-size:var(--f12);color:var(--red)">PDF를 열지 못했어요.</div>';
  }
}

function pickFile(accept) {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = accept;
    input.style.display = 'none';
    document.body.append(input);
    input.addEventListener('change', () => { resolve(input.files?.[0] ?? null); input.remove(); });
    input.addEventListener('cancel', () => { resolve(null); input.remove(); });
    input.click();
  });
}

/// 사진은 긴 쪽 1280px JPEG로 줄여 올린다 (Flutter photos.js와 같음).
function shrinkImage(file) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      const scale = Math.min(1, 1280 / Math.max(img.naturalWidth, img.naturalHeight));
      const canvas = document.createElement('canvas');
      canvas.width = Math.round(img.naturalWidth * scale);
      canvas.height = Math.round(img.naturalHeight * scale);
      canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height);
      URL.revokeObjectURL(url);
      canvas.toBlob((b) => b ? resolve(b) : reject(new Error('사진')), 'image/jpeg', 0.85);
    };
    img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('이미지를 읽지 못했어요.')); };
    img.src = url;
  });
}

// ── 알림 (🔔): 내가 [확인했어요]를 눌러야 하는 "확인해 주세요" 글만. 버튼만 누를 수 있다.
export function showNoticeCenter() {
  const draw = () => {
    const repo = app.repo, me = app.me;
    const confirms = repo.pendingConfirmsFor(me);
    return `<div style="padding:0 20px 24px">
      <div style="font-size:var(--f24);font-weight:800">알림</div>
      ${confirms.length ? `<div style="padding:24px 0 12px;font-size:var(--f20);font-weight:800">확인해 주세요<span style="color:var(--g600)">  ${confirms.length}</span></div>
        ${confirms.map((e) => {
          const r = e.residentId ? repo.resident(e.residentId) : null;
          const cls = e.classId ? repo.classOf(e.classId) : null;
          return `<div style="margin-bottom:8px;background:#fff;border:1px solid var(--g200);border-radius:24px;padding:12px 12px 12px 16px;display:flex;align-items:center;gap:8px">
            <div class="grow"><div style="font-size:var(--f14);font-weight:800">${esc([cls?.name, r ? `${r.name} 별님` : null].filter(Boolean).join(' · '))}</div>
              <div style="font-size:var(--f14);display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden">${esc(e.body ?? '')}</div>
              <div style="font-size:var(--f12);color:var(--g600)">${esc(displayName(repo.staff(e.authorId)))} · ${hhmm(ms(e.createdAt))}</div></div>
            <span class="mark-wrap"><button class="fbtn" style="height:44px;padding:0 16px;border-radius:12px" data-act="notice-confirm" data-id="${esc(e.id)}">확인했어요</button><span class="mark">!</span></span></div>`;
        }).join('')}` : '<div style="padding:24px 0;text-align:center;font-size:var(--f14);color:var(--g600)">받은 알림이 없어요</div>'}</div>`;
  };
  const s = sheet(draw(), { tall: true, onClose: () => app.renderers.delete(redraw) });
  s.el.style.background = 'var(--bg)';
  const redraw = () => s.set(draw());
  app.renderers.add(redraw);
}

// ── 프로필
export function showProfile() {
  const repo = app.repo, me = app.me;
  const s = repo.staff(me);
  sheet(`<div style="padding:0 20px 20px">
    <div class="row"><span class="circle" style="width:44px;height:44px;background:var(--g900);color:#fff;font-size:var(--f14);font-weight:700">${esc([...s.name][0] ?? '')}</span>
      <div style="margin-left:12px"><div style="font-size:var(--f18);font-weight:700">${esc(displayName(s))}</div><div style="font-size:var(--f12);color:var(--g500)">${repo.memberAdmin ? '관리자 · 운영 DB' : '운영 DB'} · 버전 ${APP_VERSION}</div></div></div>
    ${app.store.member ? `<button class="btn outline h44 full press" style="margin-top:24px" data-p="password">${icon('lock_outline_rounded', 18)}<span>비밀번호 바꾸기</span></button>` : ''}
    <button class="btn outline h44 full press" style="margin-top:${app.store.member ? 10 : 24}px" data-act="logout">${icon('logout_rounded', 18)}<span>로그아웃</span></button></div>`, {
    bind: (sh) => sh.el.addEventListener('click', (e) => {
      if (e.target.closest('[data-act="logout"]')) sh.close();
      if (e.target.closest('[data-p="password"]')) { sh.close(); showPasswordChange(); }
    }, true),
  });
}

/// 내 비밀번호 바꾸기: 지금 비밀번호 · 새 비밀번호 · 한 번 더. 바꾸면 다른 기기의 로그인은 끊긴다.
export function showPasswordChange() {
  const field = (name, label, auto) => `<label class="field" style="margin-top:10px">${icon('lock_outline_rounded', 20)}<input name="${name}" type="password" autocomplete="${auto}" placeholder="${label}" aria-label="${label}"></label>`;
  return customDialog(`
    <div style="font-size:var(--f18);line-height:1.4;font-weight:700">비밀번호 바꾸기</div>
    <div style="margin-top:4px;font-size:var(--f13);line-height:1.5;color:var(--g600)">바꾸면 다른 기기에서는 다시 로그인해야 해요.</div>
    <form style="margin-top:10px" novalidate>
      ${field('current', '지금 비밀번호', 'current-password')}
      ${field('next', '새 비밀번호 (8자 이상)', 'new-password')}
      ${field('next2', '새 비밀번호 한 번 더', 'new-password')}
      <div class="pwerr" role="alert" style="min-height:20px;margin-top:8px;color:var(--red);font-size:var(--f13);font-weight:600"></div>
      <div class="row" style="margin-top:8px;gap:10px"><button type="button" class="btn gray h52 press" style="flex:1" data-x>취소</button><button type="submit" class="btn violet h52 press" style="flex:2">바꾸기</button></div>
    </form>`,
  (el, close) => {
    const form = el.querySelector('form'), err = el.querySelector('.pwerr'), submit = form.querySelector('[type=submit]');
    el.querySelector('[data-x]').addEventListener('click', () => close(false));
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const current = form.current.value, next = form.next.value, next2 = form.next2.value;
      const fail = (t) => { err.textContent = t; };
      if (!current) return fail('지금 비밀번호를 적어 주세요.');
      if (next.length < 8) return fail('새 비밀번호는 8자 이상으로 적어 주세요.');
      if (next !== next2) return fail('새 비밀번호 두 칸이 서로 달라요.');
      submit.disabled = true;
      try {
        await request('me/password', 'POST', { current, password: next });
        close(true);
        toast('비밀번호를 바꿨어요');
      } catch (x) {
        fail(x.message ?? '바꾸지 못했어요. 다시 해 주세요.');
        submit.disabled = false;
      }
    });
  });
}

// ── 인수인계 [기록하기]: 관찰 기록 · 확인해 주세요 → 어느 반 → 어떤 별님 → 내용
const KINDS = ['관찰 기록', '확인해 주세요'];
export function showWriteSheet({ classId = null, residentId = null } = {}) {
  if (blockedWithoutClass()) return;
  const repo = app.repo, me = app.me;
  const visible = repo.myClasses(me);
  const initial = [classId, residentId ? repo.resident(residentId)?.classId : null, repo.homeClassOf(me)].find((c) => c && visible.has(c))
    ?? repo.classes.find((c) => visible.has(c.id))?.id ?? repo.classes[0]?.id;
  const st = { kind: KINDS[0], classId: initial, residentId, error: null };
  const draw = () => {
    const r = app.repo;
    const classes = r.classes.filter((c) => r.myClasses(me).has(c.id));
    const residents = r.residentsOf(st.classId);
    return `<div class="row" style="padding:0 8px 4px 20px"><div class="grow" style="font-size:var(--f20);line-height:1.4;font-weight:700;letter-spacing:-0.5px">기록하기</div>
        <button class="iconbtn" data-w="close" aria-label="닫기" style="width:48px;height:48px">${icon('close_rounded', 24)}</button></div>
      <div style="padding:8px 20px 16px">
        <div class="chips">${KINDS.map((k) => `<button class="chip ${st.kind === k ? 'on' : ''}" data-w="kind" data-v="${esc(k)}">${esc(k)}</button>`).join('')}</div>
        <div class="lbl" style="margin-top:20px">어느 반인가요?</div>
        <div style="display:flex;gap:8px;overflow-x:auto;scrollbar-width:none">${classes.map((c) => `<button class="chip ${c.id === st.classId ? 'on' : ''}" data-w="class" data-v="${esc(c.id)}">${esc(c.name)}</button>`).join('')}</div>
        <div class="lbl" style="margin-top:20px">어떤 별님인가요?</div>
        <div class="chips">${residents.map((x) => `<button class="chip ${x.id === st.residentId ? 'on' : ''}" data-w="res" data-v="${esc(x.id)}">${esc(x.name)}</button>`).join('')}</div>
        <div class="lbl" style="margin-top:20px">내용</div>
        <textarea class="input" rows="3" data-w="body" style="line-height:1.5;min-height:84px"></textarea>
        ${st.kind === '확인해 주세요' ? '<div style="margin-top:10px;font-size:var(--f12);line-height:1.4;color:var(--g500)">같은 반 담당 선생님 알림에 떠요. 글에 [확인했어요]가 생겨요.</div>' : ''}
        ${st.error ? `<div class="row" style="margin-top:8px;gap:4px;color:var(--red);font-size:var(--f13);font-weight:600">${icon('error_outline_rounded', 16)}${esc(st.error)}</div>` : ''}
      </div>
      <div style="border-top:1px solid var(--g100);padding:12px 20px"><button class="btn violet h52 full press" data-w="save">저장하기</button></div>`;
  };
  sheet(draw(), {
    bind: (s) => {
      let text = '';
      const redraw = () => { s.set(draw()); const ta = s.el.querySelector('[data-w="body"]'); ta.value = text; };
      s.el.addEventListener('input', (e) => { if (e.target.dataset.w === 'body') { text = e.target.value; if (st.error) { st.error = null; redraw(); s.el.querySelector('[data-w="body"]').focus(); } } });
      s.el.addEventListener('click', (e) => {
        const b = e.target.closest('[data-w]');
        if (!b) return;
        const w = b.dataset.w;
        if (w === 'close') return s.close();
        if (w === 'kind') { st.kind = b.dataset.v; redraw(); }
        if (w === 'class') { if (st.classId !== b.dataset.v) st.residentId = null; st.classId = b.dataset.v; st.error = null; redraw(); }
        if (w === 'res') { st.residentId = b.dataset.v; st.error = null; redraw(); }
        if (w === 'save') {
          if (!st.residentId) { st.error = '어떤 별님의 기록인지 골라 주세요'; return redraw(); }
          const body = text.trim();
          if (!body) { st.error = '내용을 한 줄이라도 적어 주세요'; return redraw(); }
          const confirm = st.kind === '확인해 주세요';
          const kind = st.kind, cls = st.classId, rid = st.residentId, at = Date.now();
          mutate((r) => r.addEntry({ scope: 'resident', authorId: r.me, kindLabel: kind, createdAt: isoNow(at), classId: cls, residentId: rid, body, needsConfirm: confirm }));
          const name = app.repo.resident(rid).name;
          s.close();
          toast(confirm ? `${name} 별님 확인 요청을 올렸어요 · 같은 반 선생님 알림에 떠요` : `${name} 별님 기록을 남겼어요`);
        }
      });
    },
  });
}

/// 별님카드 [기록 남기기].
export function showResidentWrite(residentId) {
  const repo = app.repo;
  const r = repo.resident(residentId);
  const cls = repo.classOf(r.classId);
  let kind = KINDS[0];
  const hint = () => kind === '확인해 주세요' ? '같은 반 선생님이 꼭 봐야 할 내용을 적어 주세요 (확인했어요를 눌러요)' : '식사, 잠, 기분, 행동에서 본 것을 적어 주세요';
  sheet(`<div style="padding:0 20px 20px">
    <div class="sheet-title">${esc(r.name)} 기록 남기기</div><div class="sheet-sub" style="margin-top:2px">${esc(cls.name)} · 내 이름으로 남겨요</div>
    <div class="chips" style="margin-top:16px">${KINDS.map((k) => `<button class="chip ${k === kind ? 'on' : ''}" data-k="${esc(k)}">${esc(k)}</button>`).join('')}</div>
    <textarea class="input" style="margin-top:12px;line-height:1.6" rows="4" maxlength="500" placeholder="${esc(hint())}"></textarea>
    <div style="text-align:right;font-size:var(--f12);color:var(--g500);margin-top:4px" class="cnt num">0/500</div>
    <button class="btn violet h52 full press" style="margin-top:8px" disabled>${icon('edit_rounded', 18)}<span>기록 남기기</span></button></div>`, {
    bind: (s) => {
      const ta = s.el.querySelector('textarea'), btn = s.el.querySelector('.btn'), cnt = s.el.querySelector('.cnt');
      setTimeout(() => ta.focus(), 300);
      ta.addEventListener('input', () => { btn.disabled = !ta.value.trim(); cnt.textContent = `${ta.value.length}/500`; });
      s.el.addEventListener('click', (e) => {
        const c = e.target.closest('[data-k]');
        if (c) {
          kind = c.dataset.k;
          s.el.querySelectorAll('[data-k]').forEach((x) => x.classList.toggle('on', x.dataset.k === kind));
          ta.placeholder = hint();
        }
      });
      btn.addEventListener('click', () => {
        const body = ta.value.trim();
        if (!body) return;
        const k = kind, at = Date.now();
        mutate((rp) => rp.addEntry({ scope: 'resident', authorId: rp.me, kindLabel: k, needsConfirm: k === '확인해 주세요', createdAt: isoNow(at), classId: r.classId, residentId: r.id, body }));
        s.close();
        toast(k === '확인해 주세요' ? '확인 요청을 올렸어요 · 같은 반 선생님 알림에 떠요' : '기록을 남겼어요');
      });
    },
  });
}

/// 기록 거르기 (종류 · 기간).
const KIND_F = [['all', '전체'], ['temp', '체온'], ['observation', '관찰 기록'], ['sensory', '감각 메모']];
const PERIOD_F = [['all', '전체 기간'], ['today', '오늘'], ['week', '최근 7일'], ['month', '최근 30일']];
export function showFilterSheet(kind, period, onChange) {
  let k = kind, p = period;
  const draw = () => `<div style="padding:0 20px 20px">
    <div class="sheet-title">기록 거르기</div>
    <div style="margin-top:16px;font-size:var(--f13);line-height:1.5;font-weight:700;color:var(--g600)">종류</div>
    <div class="chips" style="margin-top:8px">${KIND_F.map(([v, l]) => `<button class="chip ${k === v ? 'on' : ''}" data-k="${v}">${l}</button>`).join('')}</div>
    <div style="margin-top:16px;font-size:var(--f13);line-height:1.5;font-weight:700;color:var(--g600)">기간</div>
    <div class="chips" style="margin-top:8px">${PERIOD_F.map(([v, l]) => `<button class="chip ${p === v ? 'on' : ''}" data-p="${v}">${l}</button>`).join('')}</div>
    <div class="row" style="margin-top:20px;gap:8px"><button class="btn outline h48 press" style="flex:1" data-r ${k === 'all' && p === 'all' ? 'disabled' : ''}>처음으로</button><button class="btn dark h48 press" style="flex:1" data-c>닫기</button></div></div>`;
  sheet(draw(), {
    bind: (s) => s.el.addEventListener('click', (e) => {
      const t = e.target.closest('[data-k],[data-p],[data-r],[data-c]');
      if (!t) return;
      if (t.dataset.c !== undefined) return s.close();
      if (t.dataset.k) k = t.dataset.k;
      if (t.dataset.p) p = t.dataset.p;
      if (t.dataset.r !== undefined) { k = 'all'; p = 'all'; }
      onChange(k, p);
      s.set(draw());
    }),
  });
}

// ── 간호쌤 호출: 가운데 동의 창 (호출 취소 창과 같은 모양)
const REASONS = ['열이 나요', '기침·콧물', '구토·설사', '아파해요', '다쳤어요', '식사를 못 해요', '기타'];
export function nurseCallDialog(residentId) {
  const repo = app.repo;
  const r = repo.resident(residentId);
  const latest = repo.latestOf(residentId);
  const picked = new Set();
  return customDialog(`
    <div style="font-size:var(--f18);line-height:1.4;font-weight:700">간호 선생님을 호출할까요?</div>
    <div style="margin-top:4px;font-size:var(--f13);line-height:1.5;color:var(--g600)">${esc(repo.classOf(r.classId).name)} ${esc(r.name)} 별님${latest ? ` · 최근 체온 ${fmtTemp(latest.value)}° (${hhmm(ms(latest.measuredAt))})` : ''}</div>
    <div style="margin-top:20px;font-size:var(--f14);line-height:1.5;font-weight:700">무슨 일인가요? (선택)</div>
    <div class="chips" style="margin-top:10px">${REASONS.map((x) => `<button class="chip" data-r="${esc(x)}">${esc(x)}</button>`).join('')}</div>
    <textarea class="input" style="margin-top:16px" rows="2" placeholder="자세한 내용 (선택)"></textarea>
    <div class="row" style="margin-top:12px;align-items:flex-start;gap:6px;font-size:var(--f12);line-height:1.5;color:var(--g500)">${icon('info_outline_rounded', 16)}<span>[호출하기]를 누르면 의료 호출함(간호사)에 바로 알림이 가고, 별님카드에 호출 기록이 남아요. 잘못 눌렀으면 버튼을 다시 눌러 취소할 수 있어요.</span></div>
    <div class="row" style="margin-top:20px;gap:10px"><button class="btn gray h52 press" style="flex:1" data-x>취소</button><button class="btn danger h52 press" style="flex:2" data-send>${icon('notifications_active_rounded', 18)}<span>호출하기</span></button></div>`,
  (el, close) => {
    el.addEventListener('click', (e) => {
      const c = e.target.closest('[data-r]');
      if (c) { picked.has(c.dataset.r) ? picked.delete(c.dataset.r) : picked.add(c.dataset.r); c.classList.toggle('on'); return; }
      if (e.target.closest('[data-x]')) return close(false);
      if (e.target.closest('[data-send]')) {
        const chips = REASONS.filter((x) => picked.has(x));
        const memo = el.querySelector('textarea').value.trim();
        const text = [chips.length ? chips.join(', ') : null, memo || null].filter(Boolean).join('. ') || '간호 선생님 확인 요청';
        mutate((rp) => rp.callNurse(residentId, rp.me, text));
        haptic(30);
        close(true);
      }
    });
  });
}

export async function cancelNurseCallDialog(call) {
  const ok = await dialog({
    title: '간호 선생님 호출을 취소할까요?',
    body: `${hhmm(ms(call.createdAt))}에 보낸 호출이 "취소됨"으로 바뀌어요.${call.doctorId ? '\n의료진에게 이미 전달된 호출이라 의료진 채팅에도 취소가 남아요.' : ''}`,
    actions: [{ label: '아니요', value: false }, { label: '호출 취소', value: true, primary: true, danger: true }],
  });
  if (!ok) return false;
  mutate((r) => r.cancelCall(call.id, r.me));
  haptic(15);
  return true;
}

// ── 프로필 사진 기록 (검은 화면, 옆으로 넘기기)
export function openPhotoViewer(residentId) {
  const el = document.createElement('div');
  el.className = 'viewer';
  document.body.append(el);
  let index = 0, uploading = false;
  const draw = () => {
    const repo = app.repo, me = app.me;
    const r = repo.resident(residentId);
    if (!r) return close();
    const photos = repo.photosOf(r.id);
    const cur = photos[index] ?? null;
    const canUpload = repo.canUploadPhoto(me, r.id);
    el.innerHTML = `
      ${photos.length ? `<div class="pages">${photos.map((p) => `<div class="pg"><img src="${esc(photoUrl(p.url))}" alt=""></div>`).join('')}</div>`
        : `<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center"><div style="width:120px;height:120px;border-radius:40px;background:rgba(255,255,255,0.1);display:flex;align-items:center;justify-content:center;font-size:var(--f32);font-weight:700;color:#fff">${esc(r.name.length >= 3 ? r.name.slice(-2) : r.name)}</div><div style="margin-top:16px;font-size:var(--f14);font-weight:600;color:rgba(255,255,255,0.7)">아직 올린 프로필 사진이 없어요</div></div>`}
      <div class="shade top"><button class="iconbtn" style="color:#fff;width:48px;height:48px" data-v="close" aria-label="닫기">${icon('close_rounded', 26)}</button>
        <div class="grow ell" style="font-size:var(--f16);font-weight:700">${esc(r.name)} 프로필</div>${photos.length > 1 ? `<span class="num" style="font-size:var(--f13);font-weight:600;color:rgba(255,255,255,0.7)">${index + 1} / ${photos.length}</span>` : ''}</div>
      <div class="shade bot">
        ${cur ? `<div class="row" style="gap:8px">${index === 0 ? '<span style="padding:2px 8px;border-radius:9999px;background:var(--violet);font-size:var(--f11);font-weight:700">지금 프로필</span>' : ''}<span class="num" style="font-size:var(--f14);font-weight:700">${dateDots(ms(cur.uploadedAt))}</span></div>
          <div style="margin-top:2px;font-size:var(--f13);color:rgba(255,255,255,0.7)">${esc(displayName(repo.staff(cur.uploadedBy)))}이 올렸어요</div>` : ''}
        <div style="height:16px"></div>
        ${canUpload ? `<button class="btn full h52" style="background:#fff;color:var(--g900);font-weight:700" data-v="upload" ${uploading ? 'disabled' : ''}>${icon('photo_camera_outlined', 20)}<span>${uploading ? '올리는 중…' : '사진 올리기'}</span></button>`
          : `<div class="row" style="gap:6px;font-size:var(--f12);color:rgba(255,255,255,0.54)">${icon('lock_outline_rounded', 16)}<span>프로필 사진은 ${esc(repo.classOf(r.classId).name)} 담당 선생님만 올릴 수 있어요</span></div>`}
      </div>`;
    const pagesEl = el.querySelector('.pages');
    if (pagesEl) {
      pagesEl.scrollLeft = index * pagesEl.clientWidth;
      pagesEl.addEventListener('scroll', () => {
        const i = Math.round(pagesEl.scrollLeft / pagesEl.clientWidth);
        if (i !== index) { index = i; const n = el.querySelector('.shade.top .num'); if (n) n.textContent = `${index + 1} / ${photos.length}`; drawBottom(); }
      }, { passive: true });
    }
  };
  const drawBottom = () => { const sc = el.querySelector('.pages')?.scrollLeft; draw(); const p = el.querySelector('.pages'); if (p && sc != null) p.scrollLeft = sc; };
  let closed = false;
  const remove = () => {
    if (closed) return;
    closed = true;
    el.classList.remove('in');
    app.renderers.delete(draw);
    setTimeout(() => el.remove(), 260);
  };
  const back = pushLayer(remove);
  const close = () => { back(); remove(); };
  el.addEventListener('click', async (e) => {
    const b = e.target.closest('[data-v]');
    if (!b) return;
    if (b.dataset.v === 'close') return close();
    if (b.dataset.v === 'upload') {
      const file = await pickFile('image/*');
      if (!file) return;
      uploading = true; draw();
      try {
        const url = await uploadFile(await shrinkImage(file));
        mutate((r) => r.addPhoto(residentId, url, r.me));
        index = 0;
        toast('프로필 사진을 바꿨어요');
      } catch {
        toast('사진을 올리지 못했어요. 다시 시도해 주세요.', { error: true });
      } finally { uploading = false; draw(); }
    }
  });
  app.renderers.add(draw);
  draw();
  requestAnimationFrame(() => el.classList.add('in'));
}
const dateDots = (t) => { const d = new Date(t); return `${d.getFullYear()}. ${String(d.getMonth() + 1).padStart(2, '0')}. ${String(d.getDate()).padStart(2, '0')}.`; };

function isoNow(at) {
  const d = new Date(at), p = (n, w = 2) => String(n).padStart(w, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}.${p(d.getMilliseconds(), 3)}`;
}

// ── 누름 (상세 화면 · 시트 안)
Object.assign(app.acts, {
  'detail-edit': (el) => editPost(el.dataset.id),
  'detail-delete': async (el) => {
    if (await deletePost(el.dataset.id)) history.back();
  },
  'post-edit': (el) => setTimeout(() => editPost(el.dataset.id), 300),
  'post-delete': (el) => setTimeout(() => deletePost(el.dataset.id), 300),
  'detail-remeasure': (el) => { history.back(); setTimeout(() => openQuick(el.dataset.rid), 350); },
  'detail-void': async (el) => {
    const m = app.repo.measurement(el.dataset.mid);
    if (!m) return;
    const ok = await dialog({
      title: `${fmtC(m.value)}를 잘못 잰 값으로 표시할까요?`, body: '기록은 남고 "무효"로 보여요. 다시 재려면 [다시 재기]를 눌러 주세요.',
      actions: [{ label: '취소', value: false }, { label: '무효로 표시', value: true, primary: true }],
    });
    if (!ok) return;
    mutate((r) => r.voidMeasurement(m.id, r.me));
    toast('잘못 잰 값으로 표시했어요');
  },
  'notice-confirm': (el) => { const id = el.dataset.id; haptic(); mutate((r) => r.confirm(id, r.me)); },
});

app.renderers.add(refreshPages);
export { request, relTime };
