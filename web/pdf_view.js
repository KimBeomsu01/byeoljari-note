// 복약 가이드의 PDF를 페이지마다 그림으로 그려 앱 안에 바로 보여 준다 (Mozilla pdf.js, Apache-2.0, web/pdfjs/).
// pdf.js 는 PDF가 처음 보일 때만 불러온다. 로그인 토큰은 이 탭에 저장된 것을 쓴다 (web/tab.js).
// PDF 고르기도 여기서: 고르면 data: 주소로 돌려준다 (20MB까지). 고르지 않고 닫으면 빈 문자열.
(() => {
  let lib = null;
  const load = async () => {
    if (!lib) {
      lib = await import(new URL('pdfjs/pdf.min.mjs', document.baseURI).href);
      lib.GlobalWorkerOptions.workerSrc = new URL('pdfjs/pdf.worker.min.mjs', document.baseURI).href;
    }
    return lib;
  };

  window.byeoljariPdf = {
    // url 의 PDF를 폭 width(CSS px)에 맞춰 페이지마다 JPEG data: 주소로. 결과는 JSON 글자: {pages:[...], total}
    render: async (url, width) => {
      const pdfjs = await load();
      const token = window.byeoljariTab ? window.byeoljariTab.get('byeoljari_tab_token') : '';
      const doc = await pdfjs.getDocument({
        url: new URL(url, document.baseURI).href,
        httpHeaders: token ? { Authorization: 'Bearer ' + token } : {},
        withCredentials: true,
      }).promise;
      const pages = [];
      const max = Math.min(doc.numPages, 40);
      const ratio = Math.min(2, window.devicePixelRatio || 1);
      for (let i = 1; i <= max; i++) {
        const page = await doc.getPage(i);
        const base = page.getViewport({ scale: 1 });
        const scale = Math.min(3, (width * ratio) / base.width);
        const viewport = page.getViewport({ scale });
        const canvas = document.createElement('canvas');
        canvas.width = Math.ceil(viewport.width);
        canvas.height = Math.ceil(viewport.height);
        const ctx = canvas.getContext('2d');
        ctx.fillStyle = '#fff';
        ctx.fillRect(0, 0, canvas.width, canvas.height);
        await page.render({ canvasContext: ctx, viewport }).promise;
        pages.push(canvas.toDataURL('image/jpeg', 0.85));
        page.cleanup();
      }
      const total = doc.numPages;
      doc.destroy();
      return JSON.stringify({ pages, total });
    },

    pick: () => new Promise((resolve, reject) => {
      const input = document.createElement('input');
      input.type = 'file';
      input.accept = 'application/pdf';
      input.style.display = 'none';
      document.body.appendChild(input);
      const done = () => input.remove();
      input.addEventListener('change', () => {
        const file = input.files && input.files[0];
        done();
        if (!file) { resolve(''); return; }
        if (file.size > 20 * 1024 * 1024) { reject(Error('PDF는 20MB까지 올릴 수 있어요.')); return; }
        const reader = new FileReader();
        reader.onload = () => resolve(JSON.stringify({ url: reader.result, name: file.name }));
        reader.onerror = () => reject(Error('PDF를 읽지 못했어요.'));
        reader.readAsDataURL(file);
      });
      input.addEventListener('cancel', () => { done(); resolve(''); });
      input.click();
    }),
  };
})();
